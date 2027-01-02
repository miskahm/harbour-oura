//! Local activity load. Calendar boundaries follow the rest of the dashboard.
//! Only dated ring minutes count. Workout samples would double-count activity.
use super::{offset_seconds, ymd_label};
use serde_json::{json, Value};

const MINUTES: usize = 1440;
const WEEKS: usize = 4;
const DAYS: usize = WEEKS * 7;

pub(super) struct Training {
    offset: i64,
    end: i64,
    last: i64,
    // At most 42 KiB. 0 missing, 1 light, 2 moderate, 3 vigorous.
    minutes: Vec<[u8; MINUTES]>,
}

impl Training {
    pub fn new(latest: i64, tz: f64) -> Self {
        let offset = offset_seconds(tz);
        Self {
            offset,
            end: latest,
            last: (latest + offset).div_euclid(86400),
            minutes: vec![[0; MINUTES]; DAYS + 1],
        }
    }

    pub fn record(&mut self, unix: f64, met: f64) {
        if unix > self.end as f64 || !(0.5..=38.2).contains(&met) {
            return;
        }
        let minute = (unix.floor() as i64 + self.offset).div_euclid(60);
        let age = self.last - minute.div_euclid(MINUTES as i64);
        if let Some(day) = self.minutes.get_mut(age as usize) {
            let slot = &mut day[minute.rem_euclid(MINUTES as i64) as usize];
            // Repeated packets and overlapping recordings cannot add minutes.
            let band = if met >= 6. {
                3
            } else if met >= 3. {
                2
            } else {
                1
            };
            *slot = (*slot).max(band);
        }
    }

    pub fn report(self, single_ring: bool) -> Value {
        if !single_ring || self.end <= 0 {
            return Value::Null;
        }
        let date = |age: usize| ymd_label(((self.last - age as i64) * 86400) as f64, 0.);
        let count = |d: &[u8; MINUTES], band| d.iter().filter(|&&m| m == band).count();
        let today = &self.minutes[0];
        let covered = MINUTES - count(today, 0);
        let moderate = count(today, 2);
        let vigorous = count(today, 3);
        let mut history_days = 0;
        let mut history_sum = 0;
        let mut weeks = Vec::new();
        // Keep the latest, potentially incomplete, date separate. Require
        // coverage across the day to avoid treating a short sync as a rest day.
        for (i, week) in self.minutes[1..].chunks_exact(7).enumerate() {
            let mut days = 0;
            let mut total = 0;
            for d in week {
                if MINUTES - count(d, 0) < 600 {
                    continue;
                }
                days += 1;
                total += count(d, 2) + 2 * count(d, 3);
            }
            if i > 0 {
                history_days += days;
                history_sum += total;
            }
            weeks.push(json!({"from":date((i+1)*7),"to":date(i*7+1),"days":days,
                              "points":(days==7).then_some(total)}));
        }
        let usual =
            (history_days >= 14).then(|| (history_sum * 7 + history_days / 2) / history_days);
        json!({"date":date(0),"minutes":covered,"moderate":moderate,"vigorous":vigorous,
            "points":(covered>0).then_some(moderate+2*vigorous),
            "weeks":weeks,"history_days":history_days,"usual":usual})
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const LAST: i64 = 40 * 86400;

    #[test]
    fn coverage_and_intensity_use_distinct_minutes() {
        let mut t = Training::new(LAST + 3600, 0.);
        for (i, met) in [0., 0.1, 1., 2.99, 3., 5.99, 6., f64::NAN, 39.]
            .into_iter()
            .enumerate()
        {
            t.record((LAST + i as i64 * 60) as f64, met);
        }
        t.record((LAST + 360) as f64, 3.);
        t.record((LAST + 4000) as f64, 6.);
        let r = t.report(true);
        assert_eq!(r["minutes"], 5);
        assert_eq!(r["moderate"], 2);
        assert_eq!(r["vigorous"], 1);
        assert_eq!(r["points"], 4);
        assert!(r["usual"].is_null());
        assert!(r["weeks"][0]["points"].is_null());
    }

    #[test]
    fn weekly_baseline_never_borrows_the_recent_week_or_today() {
        for days in [20, 21, 28] {
            let mut t = Training::new(LAST, 0.);
            for age in 1..=days {
                for minute in 0..600 {
                    t.record(
                        (LAST - age * 86400 + minute * 60) as f64,
                        if age <= 7 { 6. } else { 3. },
                    );
                }
            }
            let r = t.report(true);
            assert_eq!(r["history_days"], days - 7);
            assert_eq!(r["weeks"][0]["points"], 8400);
            assert_eq!(r["usual"].as_i64(), (days >= 21).then_some(4200));
            assert!(r["points"].is_null());
        }
    }

    #[test]
    fn mixed_sources_and_gaps_are_not_rest() {
        assert!(Training::new(LAST, 0.).report(false).is_null());
        assert!(Training::new(0, 0.).report(true).is_null());
        let mut t = Training::new(LAST, 2.);
        t.record((LAST - 7201) as f64, 6.);
        t.record((LAST - 7200) as f64, 1.);
        let r = t.report(true);
        assert_eq!(r["minutes"], 1);
        assert_eq!(r["points"], 0);
        assert_eq!(r["weeks"][0]["days"], 0);
    }
}
