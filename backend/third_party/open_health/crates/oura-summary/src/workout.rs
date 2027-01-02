//! Compact recording summaries for Routes live HR. Zone thresholds are applied
//! by the UI so changing the maximum never requires another history scan.
use serde_json::{json, Value};
use std::collections::{BTreeMap, VecDeque};

#[derive(Default)]
struct Recording {
    first: i64,
    last: i64,
    previous: u16,
    peak: u16,
    sum: u64,
    samples: u64,
    seconds: BTreeMap<u16, i64>,
}

#[derive(Default)]
pub(super) struct Recordings {
    current: Option<Recording>,
    recent: VecDeque<Recording>,
}

impl Recordings {
    pub fn split(&mut self) {
        if let Some(recording) = self.current.take() {
            self.recent.push_front(recording);
            self.recent.truncate(12);
        }
    }

    pub fn push(&mut self, time: i64, bpm: u16) {
        // Legacy histories lack explicit boundaries. Split on a clock reset
        // or a gap longer than one minute. Never bridge a stale live reading.
        if self
            .current
            .as_ref()
            .is_some_and(|r| !(0..=60).contains(&time.saturating_sub(r.last)))
        {
            self.split();
        }
        let r = self.current.get_or_insert_with(|| Recording {
            first: time,
            last: time,
            ..Default::default()
        });
        let elapsed = time - r.last;
        if (1..=10).contains(&elapsed) {
            *r.seconds.entry(r.previous).or_default() += elapsed;
        }
        r.last = time;
        r.previous = bpm;
        r.peak = r.peak.max(bpm);
        r.sum += u64::from(bpm);
        r.samples += 1;
    }

    pub fn finish(mut self, tz: f64, cutoff: Option<i64>) -> Vec<Value> {
        self.split();
        self.recent
            .into_iter()
            .filter(|r| cutoff.is_none_or(|cut| r.last >= cut))
            .map(|r| {
                json!({
                    "start_unix":r.first,
                    "day":super::ymd_label(r.first as f64,tz),
                    "start":super::hm(r.first as f64,tz),
                    "samples":r.samples,"avg":(r.sum as f64/r.samples as f64).round(),
                    "peak":r.peak,"elapsed_s":r.last-r.first,
                    "covered_s":r.seconds.values().sum::<i64>(),
                    "seconds_by_bpm":r.seconds
                })
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn coverage_excludes_gaps_and_duplicate_seconds() {
        let mut r = Recordings::default();
        for (t, bpm) in [(0, 80), (5, 100), (5, 120), (15, 130), (26, 150)] {
            r.push(t, bpm);
        }
        let out = r.finish(2., None);
        assert_eq!(out.len(), 1);
        assert_eq!(out[0]["start"], "02:00");
        assert_eq!(out[0]["avg"], 116.);
        assert_eq!(out[0]["peak"], 150);
        assert_eq!(out[0]["covered_s"], 15);
        assert_eq!(out[0]["elapsed_s"], 26);
        assert_eq!(out[0]["seconds_by_bpm"], json!({"80":5,"120":10}));
    }

    #[test]
    fn split_on_pause_clock_reset_or_long_gap_and_bound_history() {
        let mut r = Recordings::default();
        r.push(100, 70);
        r.split();
        r.push(101, 90);
        r.push(162, 100);
        r.push(120, 130);
        let out = r.finish(0., Some(101));
        assert_eq!(out.len(), 3);
        assert_eq!(out[0]["peak"], 130);
        let mut r = Recordings::default();
        for i in 0..20 {
            r.push(i * 100, 100);
        }
        assert_eq!(r.finish(0., None).len(), 12);
    }
}
