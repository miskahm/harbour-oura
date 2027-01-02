//! Low and high sampled rates in waking, low-motion quarter-hours.
//! Input stamps are local deciseconds from dated green LED events.
use serde_json::{json, Value};

#[derive(Default)]
struct Sample {
    valid: u32,
    total: u32,
    ms: f64,
    first: Option<i64>,
    last: i64,
}

impl Sample {
    fn rate(&self) -> Option<f64> {
        (self.ms >= 20_000.0
            && self.ms <= 120_000.0
            && self.valid * 5 >= self.total * 4
            && self.last - self.first? >= 150)
            .then(|| 60_000. * self.valid as f64 / self.ms)
    }
}

#[derive(Default)]
pub(super) struct Quarter {
    samples: [Sample; 3],
    excluded: bool,
}

impl Quarter {
    pub fn packet(&mut self, stamp: i64, pairs: impl Iterator<Item = Option<f64>>) {
        let sample = &mut self.samples[stamp.rem_euclid(9000) as usize / 3000];
        for pair in pairs {
            sample.total += 1;
            if let Some(ms) = pair {
                sample.valid += 1;
                sample.ms += ms;
                sample.first = Some(sample.first.map_or(stamp, |t| t.min(stamp)));
                sample.last = sample.last.max(stamp);
            }
        }
    }

    pub fn movement(&mut self, met: f64) {
        self.excluded |= !(0.5..=1.5).contains(&met);
    }

    pub fn rate(&self, minutes: u16) -> Option<u32> {
        if self.excluded || minutes.count_ones() != 15 {
            return None;
        }
        let mut rates = Vec::new();
        let mut first = None;
        let mut last = 0;
        for sample in &self.samples {
            if let Some(rate) = sample.rate() {
                first = first.or(sample.first);
                last = sample.last;
                rates.push(rate);
            }
        }
        if rates.len() < 2 || last - first? < 2400 {
            return None;
        }
        Some((rates.iter().sum::<f64>() / rates.len() as f64).round() as u32)
    }
}

pub(super) fn range(values: &[(i64, u32)], baseline: Option<f64>) -> Value {
    if values.len() < 2 {
        return Value::Null;
    }
    let observation = |&(slot, bpm): &(i64, u32)| {
        let minute = slot.rem_euclid(96) * 15;
        json!({"start":format!("{:02}:{:02}",minute/60,minute%60), "bpm":bpm})
    };
    json!({
        "count":values.len(),
        "low":observation(values.iter().min_by_key(|s| s.1).unwrap()),
        "high":observation(values.iter().max_by_key(|s| s.1).unwrap()),
        "baseline":baseline.map(f64::round),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn separate_bursts_need_quality_duration_and_quiet_minutes() {
        let mut q = Quarter::default();
        let full = 0x7fff;
        for t in [0, 70, 140, 210] {
            q.packet(t, [Some(1000.); 7].into_iter());
        }
        assert_eq!(q.rate(full), None);
        for t in [3000, 3070, 3140, 3210] {
            q.packet(t, [Some(1000.); 7].into_iter());
        }
        assert_eq!(q.rate(full), Some(60));
        assert_eq!(q.rate(full - 1), None);
        q.packet(3280, [None; 8].into_iter());
        assert_eq!(q.rate(full), None);
        for t in [6000, 6070, 6140, 6210] {
            q.packet(t, [Some(1000.); 7].into_iter());
        }
        assert_eq!(q.rate(full), Some(60));
        q.movement(0.1);
        assert_eq!(q.rate(full), None);
    }
}
