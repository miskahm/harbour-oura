//! Source selection and descriptive timing for one dated sleep window.
use super::{sleep_score, spo2_pct, Night};
use serde_json::Value;

impl Night {
    pub(super) fn oxygen(&mut self, ds: i64, values: &[Value], direct: bool) {
        if self.direct_oxygen && !direct {
            return;
        }
        for x in values.iter().filter_map(Value::as_f64) {
            let pct = if direct {
                if !(70.0..=100.0).contains(&x) {
                    continue;
                }
                // Only a valid percentage supersedes earlier estimates.
                if !self.direct_oxygen {
                    self.spo2.clear();
                    self.spo2_t.clear();
                    self.direct_oxygen = true;
                }
                x
            } else if x > 0. {
                spo2_pct(x)
            } else {
                continue;
            };
            self.spo2.push(pct);
            self.spo2_t.push((ds, pct));
        }
    }

    pub(super) fn oxygen_source(&self) -> Option<&'static str> {
        (!self.spo2.is_empty()).then_some(if self.direct_oxygen {
            "firmware"
        } else {
            "estimated"
        })
    }

    // Local display heuristic for five-minute overnight averages. Require 75%
    // coverage and no half-hour gaps, including the edges. Skip flat traces.
    pub(super) fn low_before_wake(&self) -> Option<i64> {
        const STEP: i64 = 3000;
        let span = self.end_ds - self.start_ds;
        if span < sleep_score::MIN_BASELINE_SLEEP_DS {
            return None;
        }
        let mut points: Vec<_> = self
            .hr_t
            .iter()
            .copied()
            .filter(|&(t, v)| {
                (self.start_ds..=self.end_ds).contains(&t) && (30.0..=200.0).contains(&v)
            })
            .collect();
        points.sort_by_key(|p| p.0);
        points.dedup_by_key(|p| p.0);
        if points.len() as i64 * STEP * 4 < span * 3
            || points.first()?.0 - self.start_ds >= 6 * STEP
            || self.end_ds - points.last()?.0 >= 6 * STEP
            || points.windows(2).any(|p| p[1].0 - p[0].0 >= 6 * STEP)
        {
            return None;
        }
        let mut low = f64::INFINITY;
        let mut high = 0.0_f64;
        let mut when = 0;
        for w in points.windows(3) {
            if !w
                .windows(2)
                .all(|p| (STEP - 300..=STEP + 300).contains(&(p[1].0 - p[0].0)))
            {
                continue;
            }
            let mut bpm = [w[0].1, w[1].1, w[2].1];
            bpm.sort_by(f64::total_cmp);
            high = high.max(bpm[1]);
            if bpm[1] < low {
                low = bpm[1];
                when = w[1].0;
            }
        }
        (high > low).then_some((self.end_ds - when + 300) / 600)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn oxygen_priority_is_nightly_and_order_independent() {
        let mut a = Night::default();
        let mut b = Night::default();
        a.oxygen(1, &[json!(0), json!(101)], true);
        assert_eq!(a.oxygen_source(), None);
        for n in [&mut a, &mut b] {
            n.oxygen(2, &[json!(0.6)], false);
            n.oxygen(3, &[json!(0)], true);
            assert_eq!(n.oxygen_source(), Some("estimated"));
        }
        a.oxygen(4, &[json!(97)], true);
        a.oxygen(5, &[json!(0.8)], false);
        a.oxygen(6, &[json!(95)], true);
        assert_eq!(a.oxygen_source(), Some("firmware"));
        assert_eq!(a.spo2, vec![97., 95.]);
        assert_eq!(a.spo2_t, vec![(4, 97.), (6, 95.)]);
        assert_eq!(b.oxygen_source(), Some("estimated"));
    }

    #[test]
    fn sparse_temperature_is_identifiable() {
        assert_eq!(super::super::nightly_skin_temp(&[]), (None, None));
        assert_eq!(
            super::super::nightly_skin_temp(&[32., 34.]),
            (Some(33.), Some("mean"))
        );
        assert_eq!(
            super::super::nightly_skin_temp(&[33.; 180]).1,
            Some("window")
        );
    }

    #[test]
    fn low_requires_coverage_and_uses_first_smoothed_tie() {
        let mut n = Night {
            end_ds: 48 * 3000,
            ..Default::default()
        };
        n.hr_t = (1..=48).map(|i| (i * 3000, 60.)).collect();
        n.hr_t[2].1 = 32.;
        assert_eq!(n.low_before_wake(), None);
        for i in [11, 12, 24, 25] {
            n.hr_t[i].1 = 50.;
        }
        n.hr_t.reverse();
        assert_eq!(n.low_before_wake(), Some(180));
        n.hr_t.drain(10..16);
        assert_eq!(n.low_before_wake(), None);
        n.hr_t.truncate(10);
        assert_eq!(n.low_before_wake(), None);
    }
}
