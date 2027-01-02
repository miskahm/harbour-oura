//! One contribution per UTC minute. Session summaries label portions of the
//! daily active energy, never add exercise a second time.
use super::{hm, ymd_label};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

pub(super) fn step_estimate(met: f64) -> u32 {
    if (7.0..=38.2).contains(&met) {
        150
    } else if (2.5..7.0).contains(&met) {
        105
    } else {
        0
    }
}

#[derive(Default)]
pub(super) struct Movement {
    pub(super) met: BTreeMap<i64, f64>,
    pub(super) gait: BTreeMap<i64, u32>,
}
impl Movement {
    pub fn steps(&self, minute: i64, met: f64) -> u32 {
        self.gait.get(&minute).copied().unwrap_or_else(|| step_estimate(met))
    }

    pub fn record(&mut self, unix: f64, met: f64) {
        if unix.is_finite() && (0.0..=38.2).contains(&met) {
            let minute = (unix / 60.).floor() as i64;
            self.met
                .entry(minute)
                .and_modify(|x| *x = x.max(met))
                .or_insert(met);
        }
    }

    // Only observed lighter motion can join short bouts. Preserve the UTC
    // starts of existing ten-minute candidates so old reviews still apply.
    fn bouts(&self) -> Vec<(i64, i64, i64)> {
        let mut runs: Vec<(i64, i64)> = Vec::new();
        for (&minute, &met) in &self.met {
            if met < 3. {
                continue;
            }
            if let Some((_, end)) = runs.last_mut().filter(|(_, end)| *end == minute) {
                *end += 1;
            } else {
                runs.push((minute, minute + 1));
            }
        }
        let mut bouts = Vec::new();
        let mut runs = runs.into_iter().peekable();
        while let Some((start, end)) = runs.next() {
            if end - start >= 10 {
                bouts.push((start, end, end - start));
            } else if let Some(&(next, last)) = runs.peek() {
                if next == end + 1
                    && (3..10).contains(&(last - next))
                    && end - start >= 3
                    && last - start >= 11
                    && self.met.get(&end).is_some_and(|&m| m > 1.5)
                {
                    bouts.push((start, last, last - start - 1));
                    runs.next();
                }
            }
        }
        bouts
    }

    pub fn report(
        &self,
        tz: f64,
        nights: &[Value],
        workouts: &BTreeSet<i64>,
        cutoff: f64,
        weight: f64,
    ) -> (Vec<Value>, BTreeMap<String, BTreeMap<String, u32>>) {
        let mut results = Vec::new();
        let mut windows = BTreeMap::<String, BTreeMap<String, u32>>::new();
        for (start, end, active) in self.bouts() {
            let id = (start * 60).to_string();
            // Keep compact per-day step attribution even after the suggestion
            // ages out. A ride crossing midnight debits each day separately.
            let mut kcal = 0.;
            let mut sum = 0.;
            for (&minute, &met) in self.met.range(start..end) {
                let day = ymd_label((minute * 60) as f64, tz);
                *windows
                    .entry(day)
                    .or_default()
                    .entry(id.clone())
                    .or_default() += self.steps(minute, met);
                kcal += (met - 1.) * weight / 60.;
                sum += met;
            }
            if ((start * 60) as f64) < cutoff || workouts.range(start..end).next().is_some() {
                continue;
            }
            let asleep = nights.iter().any(|n| {
                matches!((n["start_unix"].as_i64(),n["end_unix"].as_i64()),
                (Some(a),Some(b)) if a<end*60 && b>start*60)
            });
            if !asleep {
                results.push(json!({"id":id,"day":ymd_label((start*60) as f64,tz),
                    "start":hm((start*60) as f64,tz),"duration_min":end-start,
                    "active_min":active,"active_kcal":kcal.round(),"vigorous":sum/(end-start) as f64>=6.}));
            }
        }
        results.reverse();
        (results, windows)
    }

    // Integrate overlapping seconds only. Never extrapolate missing MET data.
    pub fn energy(&self, start: i64, elapsed: i64, weight: f64) -> Value {
        if !(60..=86400).contains(&elapsed) {
            return Value::Null;
        }
        let Some(end) = start.checked_add(elapsed) else {
            return Value::Null;
        };
        let mut seconds = 0;
        let mut kcal = 0.;
        for (&minute, &met) in self
            .met
            .range(start.div_euclid(60)..=(end - 1).div_euclid(60))
        {
            if met < 0.5 {
                continue;
            }
            let a = minute * 60;
            let overlap = (a + 60).min(end) - a.max(start);
            seconds += overlap;
            if met > 1.5 {
                kcal += (met - 1.) * weight * overlap as f64 / 3600.;
            }
        }
        json!({"covered_s":seconds,"elapsed_s":elapsed,
            "active_kcal":(seconds*5>=elapsed*4).then(||kcal.round())})
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn model_replaces_covered_minutes_including_zero_and_corrections() {
        let mut m = Movement::default();
        for i in 0..10 { m.record((i * 60) as f64, 4.); }
        m.gait.insert(1, 0);
        m.gait.insert(2, 37);
        let (_, windows) = m.report(0., &[], &BTreeSet::new(), 0., 60.);
        assert_eq!(windows["1970-01-01"]["0"], 8 * 105 + 37);
        assert_eq!(m.steps(1, 5.), 0);
        assert_eq!(m.steps(2, 5.), 37);
        assert_eq!(m.steps(3, 5.), 105);
    }

    #[test]
    fn threshold_gaps_replay_midnight_and_overlap() {
        let mut m = Movement::default();
        for i in 1435..1444 {
            m.record((i * 60) as f64, 6.);
            m.record((i * 60) as f64, 6.);
        }
        let mut workouts = BTreeSet::new();
        m.record(1444. * 60., 2.9);
        m.record(1445. * 60., 5.);
        assert!(m.report(0., &[], &workouts, 0., 60.).0.is_empty());
        m.record(1444. * 60., 6.);
        let (r, windows) = m.report(0., &[], &workouts, 0., 60.);
        assert_eq!(r.len(), 1);
        assert_eq!(r[0]["duration_min"], 11);
        assert_eq!(r[0]["start"], "23:55");
        assert_eq!(r[0]["active_kcal"], 54.);
        assert_eq!(windows["1970-01-01"]["86100"], 525);
        assert_eq!(windows["1970-01-02"]["86100"], 630);
        assert_eq!(r[0]["id"], m.report(2., &[], &workouts, 0., 60.).0[0]["id"]);
        assert!(m
            .report(
                0.,
                &[json!({"start_unix":86400,"end_unix":90000})],
                &workouts,
                0.,
                60.
            )
            .0
            .is_empty());
        workouts.insert(1440);
        assert!(m.report(0., &[], &workouts, 0., 60.).0.is_empty());
    }
    #[test]
    fn short_dip_but_not_missing_data_or_sedentary_time() {
        let mut m = Movement::default();
        for i in 0..11 {
            if i != 5 {
                m.record((i * 60) as f64, 4.);
            }
        }
        assert!(m.bouts().is_empty());
        m.record(300., 1.5);
        assert!(m.bouts().is_empty());
        m.record(300., 2.);
        assert_eq!(m.bouts(), vec![(0, 11, 10)]);
        for i in 11..16 {
            m.record((i * 60) as f64, 4.);
        }
        assert_eq!(m.bouts(), vec![(6, 16, 10)]);
    }
    #[test]
    fn partial_minutes_replays_and_missing_coverage() {
        let mut m = Movement::default();
        for i in 0..5 {
            m.record((i * 60) as f64, 5.);
            m.record((i * 60) as f64, 2.);
        }
        m.record(300., 0.1);
        assert_eq!(
            m.energy(30, 300, 60.),
            json!({"active_kcal":18.,"covered_s":270,"elapsed_s":300})
        );
        assert_eq!(m.energy(60, 300, 60.)["active_kcal"], 16.);
        assert!(m.energy(61, 300, 60.)["active_kcal"].is_null());
        assert!(m.energy(0, 0, 60.).is_null());
    }
}
