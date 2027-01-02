//! Experimental summaries from dated, low-motion green LED pulse intervals.
//! Keep raw intervals private and never take a difference across packet boundaries.
mod cumulative;

use super::{median_of, offset_seconds, ymd_label};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

const DAY: i64 = 86400;
const SLOT: i64 = 900;
const SLOTS: i64 = DAY / SLOT;
// Oldest displayed day + previous Sunday + monthly window + baseline.
const LOOKBACK: i64 = 14 + 6 + 31 + 21;

#[derive(Default)]
struct Window {
    stamps: BTreeSet<i64>,
    pulse_range: super::quiet::Quarter,
    pairs: usize,
    squares: f64,
    intervals: f64,
    minutes: u16,
    active: bool,
}

impl Window {
    fn pulse(&mut self, stamp: i64, v: &Value) {
        let (Some(ibi), Some(quality)) = (v["ibi_ms"].as_array(), v["quality"].as_array()) else {
            return;
        };
        if ibi.len() != quality.len() || !self.stamps.insert(stamp) {
            return;
        }
        let mut previous: Option<f64> = None;
        let samples = ibi.iter().zip(quality).map(|(ms, q)| {
            ms
                .as_f64()
                .filter(|x| q == 1 && (300.0..=2000.0).contains(x))
        });
        self.pulse_range.packet(stamp, samples.clone());
        for current in samples {
            if let (Some(a), Some(b)) = (previous, current) {
                self.squares += (a - b).powi(2);
                self.intervals += (a + b) / 2.;
                self.pairs += 1;
            }
            previous = current;
        }
    }

    fn signals(&self) -> Option<(f64, f64)> {
        if self.active || self.minutes.count_ones() < 10 || self.pairs < 20 {
            return None;
        }
        let variability = (self.squares / self.pairs as f64).sqrt();
        // Constant intervals cannot support a relative HRV comparison.
        (variability > 0.).then(|| (60000. * self.pairs as f64 / self.intervals, variability))
    }
}

pub(super) struct History {
    offset: i64,
    end: i64,
    windows: BTreeMap<i64, Window>,
}

impl History {
    pub fn new(latest: i64, tz: f64) -> Self {
        Self {
            offset: offset_seconds(tz),
            end: latest,
            windows: BTreeMap::new(),
        }
    }
    pub fn cutoff(&self) -> i64 {
        self.end - LOOKBACK * DAY
    }
    pub fn pulse(&mut self, unix: f64, v: &Value) {
        let t = unix.floor() as i64;
        if t >= self.cutoff() && t <= self.end {
            self.windows
                .entry((t + self.offset).div_euclid(SLOT))
                .or_default()
                .pulse(((unix + self.offset as f64) * 10.).floor() as i64, v);
        }
    }
    pub fn movement(&mut self, unix: f64, met: f64) {
        let local = unix.floor() as i64 + self.offset;
        // The pulse pass finishes before the MET pass. No need to store quiet
        // minutes for windows without optical measurements.
        if let Some(w) = self.windows.get_mut(&local.div_euclid(SLOT)) {
            w.pulse_range.movement(met);
            if met > 1.8 {
                w.active = true;
            }
            if met > 0. {
                w.minutes |= 1 << (local.rem_euclid(SLOT) / 60);
            }
        }
    }

    pub fn report(self, nights: &[Value], workouts: &BTreeSet<i64>, trusted: bool) -> Value {
        if !trusted || self.end <= 0 {
            return json!({"status":if trusted {"clock"} else {"history"}});
        }
        let last = (self.end + self.offset).div_euclid(DAY);
        let date = |day: i64| ymd_label((day * DAY) as f64, 0.);
        let mut main = BTreeMap::new();
        let mut asleep = BTreeSet::new();
        for n in nights {
            let (Some(a), Some(b)) = (n["start_unix"].as_i64(), n["end_unix"].as_i64()) else {
                continue;
            };
            if b <= self.cutoff() || a >= b {
                continue;
            }
            asleep.extend(
                (a.max(self.cutoff()) + self.offset).div_euclid(SLOT)
                    ..=(b.min(self.end) - 1 + self.offset).div_euclid(SLOT),
            );
            if b - a < 10800
                || b > self.end
                || !matches!(n["clock_source"].as_str(), Some("anchor" | "projected"))
            {
                continue;
            }
            let day = (b + self.offset).div_euclid(DAY);
            let best = main.entry(day).or_insert((0, 0, n));
            if b - a > best.1 - best.0 {
                *best = (a, b, n);
            }
        }
        let mut baseline: BTreeMap<i64, (f64, f64)> = BTreeMap::new();
        let mut days = Vec::new();
        let mut complete = Vec::new();
        let mut pairs = Vec::new();
        let mut weekly = cumulative::Weekly::default();
        for day in last - LOOKBACK + 1..=last {
            // Compute before looking at the following night. A displayed date
            // must never borrow tomorrow's recovery or future calibration days.
            let resilience = resilience(day, &complete, &pairs);
            let wake = main.get(&day).map(|p| p.1);
            let mut pulse = Vec::new();
            let mut quiet = Vec::new();
            if let Some(wake) = wake {
                for (&slot, w) in self.windows.range(day * SLOTS..(day + 1) * SLOTS) {
                    let start = slot * SLOT - self.offset;
                    if start < wake
                        || start + SLOT > self.end
                        || asleep.contains(&slot)
                        || workouts
                            .range(start.div_euclid(60)..(start + SLOT).div_euclid(60))
                            .next()
                            .is_some()
                    {
                        continue;
                    }
                    if let Some(bpm) = w.pulse_range.rate(w.minutes) {
                        pulse.push((slot, bpm));
                    }
                    if let Some((hr, hrv)) = w.signals() {
                        quiet.push((slot, hr, hrv));
                    }
                }
            }
            let prior: Vec<_> = baseline.range(day - 21..day).map(|(_, v)| *v).collect();
            let mut states = [0usize; 4];
            let mut timeline = vec![None; SLOTS as usize];
            if prior.len() >= 5 {
                let (hr, hrv) = centers(&prior);
                for &(slot, x, y) in &quiet {
                    let state = classify(x / hr, y / hrv);
                    states[state] += 1;
                    timeline[slot.rem_euclid(SLOTS) as usize] = Some(state);
                }
            }
            let eligible = quiet.len() >= 4 && quiet.last().unwrap().0 - quiet[0].0 >= 12;
            if eligible {
                baseline.insert(
                    day,
                    centers(&quiet.iter().map(|&(_, x, y)| (x, y)).collect::<Vec<_>>()),
                );
                if let Some(&(start, _, n)) = main.get(&(day + 1)) {
                    let groups = &n["readiness"]["groups"];
                    if start >= (quiet.last().unwrap().0 + 1) * SLOT - self.offset
                        && groups["sleep"].is_number()
                    {
                        complete.push(day);
                        if prior.len() >= 5 {
                            if let Some(recovery) = groups["recovery"].as_f64() {
                                let sleep = groups["sleep"].as_f64().unwrap();
                                let count = quiet.len() as f64;
                                let load = (states[3] as f64 + 0.5 * states[2] as f64) / count;
                                let rest = (states[0] as f64 + 0.5 * states[1] as f64) / count;
                                weekly.record(day + 1, load * 100., &n["readiness"]["parts"]);
                                pairs.push((
                                    day,
                                    load * 100.,
                                    rest * 100.,
                                    (recovery + sleep) / 2.,
                                ));
                            }
                        }
                    }
                }
            }
            if day > last - 14 && (day == last || !quiet.is_empty() || pulse.len() >= 2) {
                days.push(
                    json!({"resilience":resilience,"cumulative":weekly.report(day),"date":date(day),"baseline_days":prior.len(),"wake":wake.is_some(),
                    "quiet_pulse":super::quiet::range(&pulse, (prior.len() >= 5).then(|| centers(&prior).0)),
                    "windows":quiet.len(),"eligible":eligible,"states":states,"timeline":timeline}),
                );
            }
        }
        days.reverse();
        json!({"status":"ok","days":days,"as_of":date(last)})
    }
}

fn resilience(day: i64, complete: &[i64], pairs: &[(i64, f64, f64, f64)]) -> Value {
    let count = complete
        .iter()
        .filter(|&&d| d >= day - 35 && d < day)
        .count();
    let recent: Vec<_> = pairs
        .iter()
        .filter(|p| p.0 >= day - 14 && p.0 < day)
        .collect();
    let mut result = json!({"complete":count,"recent":recent.len()});
    if count >= 10 && recent.len() >= 5 {
        let n = recent.len() as f64;
        let load = recent.iter().map(|p| p.1).sum::<f64>() / n;
        let rest = recent.iter().map(|p| p.2).sum::<f64>() / n;
        let night = recent.iter().map(|p| p.3).sum::<f64>() / n;
        let score = ((100. - load + rest + 2. * night) / 4.).round();
        result["level"] = json!([45., 60., 75., 85.].iter().filter(|&&t| score >= t).count());
        result["load"] = json!(load.round());
        result["rest"] = json!(rest.round());
        result["night"] = json!(night.round());
    }
    result
}

// Callers have at least four windows or five days. Equal day weights keep
// long recordings from dominating the comparison.
fn centers(values: &[(f64, f64)]) -> (f64, f64) {
    let (a, b): (Vec<_>, Vec<_>) = values.iter().copied().unzip();
    (median_of(&a).unwrap(), median_of(&b).unwrap())
}

fn classify(hr_ratio: f64, hrv_ratio: f64) -> usize {
    let relative = 0.5 * ((hr_ratio - 1.) / 0.10 + (1. - hrv_ratio) / 0.25);
    if relative >= 1. {
        3
    } else if relative >= 0.25 {
        2
    } else if relative <= -0.65 {
        0
    } else {
        1
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn packet() -> Value {
        json!({"ibi_ms":[880,920,880,920,880,920,880],"quality":[1,1,1,1,1,1,1]})
    }
    fn fixture(last: i64) -> (History, Vec<Value>) {
        let mut h = History::new(last * DAY + 23 * 3600, 0.);
        let mut nights = Vec::new();
        for d in 1..=last {
            nights.push(json!({"start_unix":d*DAY-3600,"end_unix":d*DAY+7*3600,
                "clock_source":"anchor","readiness":{"groups":{"sleep":80,"recovery":90}}}));
            for hour in [8, 9, 10, 11] {
                let t = d * DAY + hour * 3600;
                for i in 0..4 {
                    h.pulse((t + 7 * i) as f64, &packet());
                }
                for i in 0..10 {
                    h.movement((t + 60 * i) as f64, 1.);
                }
            }
        }
        (h, nights)
    }

    #[test]
    fn only_adjacent_good_pairs_within_one_packet() {
        let mut w = Window::default();
        for t in 0..4 {
            w.pulse(
                t,
                &json!({"ibi_ms":[800,850,870,880,900],"quality":[1,1,0,1,1]}),
            );
            w.pulse(t, &packet());
        }
        assert_eq!(w.pairs, 8);
        w.pulse(5, &json!({"ibi_ms":[810,815],"quality":[1]}));
        assert_eq!(w.pairs, 8);
        assert!(w.signals().is_none());
    }

    #[test]
    fn calibration_and_recovery_are_causal() {
        let (h, n) = fixture(11);
        let report = h.report(&n, &BTreeSet::new(), true);
        let days = &report["days"];
        assert_eq!(days[6]["baseline_days"], 4);
        assert_eq!(days[6]["states"], json!([0, 0, 0, 0]));
        assert_eq!(days[5]["states"], json!([0, 4, 0, 0]));
        assert!(days[1]["resilience"]["level"].is_null());
        assert_eq!(days[0]["resilience"]["complete"], 10);
        assert_eq!(days[0]["resilience"]["recent"], 5);
        assert_eq!(days[0]["resilience"]["level"], 3);
        let (h, mut n) = fixture(11);
        n[10]["readiness"]["groups"]["sleep"] = Value::Null;
        let updated = h.report(&n, &BTreeSet::new(), true);
        assert_eq!(updated["days"][1], days[1]);
        assert!(updated["days"][0]["resilience"]["level"].is_null());
    }

    #[test]
    fn exclude_motion_workouts_naps_and_missing_met() {
        let (mut h, mut n) = fixture(6);
        let day = 6 * DAY;
        h.movement((day + 8 * 3600) as f64, 2.);
        let workout = BTreeSet::from([day / 60 + 9 * 60]);
        n.push(json!({"start_unix":day+10*3600,"end_unix":day+10*3600+60}));
        for i in 0..5 {
            h.pulse((day + 13 * 3600 + i * 7) as f64, &packet());
        }
        let r = h.report(&n, &workout, true);
        assert_eq!(r["days"][0]["windows"], 1);
        assert_eq!(r["days"][0]["eligible"], false);
        assert_eq!(r["days"][0]["timeline"][44], 1);
        assert!(r["days"][0]["timeline"][32].is_null());
    }

    #[test]
    fn weekly_estimates_require_classified_days_and_following_nights() {
        let (h, mut n) = fixture(31);
        for night in &mut n {
            night["readiness"]["parts"] = json!({"rhr":80,"hrv":90,"awake":70,"fragmentation":80});
        }
        let r = h.report(&n, &BTreeSet::new(), true);
        let current = &r["days"][0]["cumulative"];
        // Five calibration days, then 25 classified days and their nights.
        assert_eq!(current["pairs"], 25);
        assert_eq!(current["level"], 0);
        let previous = &r["days"][1]["cumulative"];
        assert_eq!(previous["pairs"], 18);
        assert!(previous["level"].is_null());
        let (h, _) = fixture(31);
        for night in &mut n[26..] {
            night["readiness"]["parts"]["hrv"] = Value::Null;
        }
        let partial = h.report(&n, &BTreeSet::new(), true);
        assert_eq!(partial["days"][1]["cumulative"], *previous);
        assert_eq!(partial["days"][0]["cumulative"]["pairs"], 20);
        assert!(partial["days"][0]["cumulative"]["level"].is_null());
    }

    #[test]
    fn expiry_and_untrusted_inputs() {
        let (mut h, n) = fixture(11);
        h.end += 22 * DAY;
        let r = h.report(&n, &BTreeSet::new(), true);
        assert_eq!(r["days"][0]["baseline_days"], 0);
        assert_eq!(r["days"][0]["resilience"]["recent"], 0);
        assert!(r["days"][0]["resilience"]["level"].is_null());
        assert_eq!(
            History::new(0, 0.).report(&[], &BTreeSet::new(), true)["status"],
            "clock"
        );
        let (h, n) = fixture(11);
        assert_eq!(h.report(&n, &BTreeSet::new(), false)["status"], "history");
    }
}
