//! Candidate movement bouts from the existing one-minute activity stream.
//! Phone workout samples suppress duplicates. Never add steps, calories or HR.
use super::{hm, ymd_label};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Default)]
pub(super) struct Movement(BTreeMap<i64, f64>);
impl Movement {
    pub fn has_candidates(&self) -> bool {
        self.0.len() >= 10
    }

    pub fn record(&mut self, unix: f64, met: f64) {
        if (3.0..=38.2).contains(&met) {
            let minute = (unix / 60.).floor() as i64;
            // Keep a single bin on replay. No summing sub-threshold readings.
            self.0
                .entry(minute)
                .and_modify(|x| *x = x.max(met))
                .or_insert(met);
        }
    }

    pub fn suggestions(&self, tz: f64, nights: &[Value], workouts: &BTreeSet<i64>) -> Vec<Value> {
        let mut results = Vec::new();
        let mut run: Vec<(i64, f64)> = Vec::new();
        let finish = |run: &mut Vec<(i64, f64)>, results: &mut Vec<Value>| {
            if run.len() >= 10 {
                let start = run[0].0;
                let end = start + run.len() as i64;
                let asleep = nights.iter().any(|n| {
                    matches!((n["start_unix"].as_i64(),n["end_unix"].as_i64()),
                    (Some(a),Some(b)) if a<end*60 && b>start*60)
                });
                if !asleep && workouts.range(start..end).next().is_none() {
                    let avg = run.iter().map(|p| p.1).sum::<f64>() / run.len() as f64;
                    results.push(json!({"id":(start*60).to_string(),"day":ymd_label((start*60) as f64,tz),
                        "start":hm((start*60) as f64,tz),"duration_min":run.len(),"vigorous":avg>=6.}));
                }
            }
            run.clear();
        };
        for (&m, &value) in &self.0 {
            if run.last().is_some_and(|p| m != p.0 + 1) {
                finish(&mut run, &mut results);
            }
            run.push((m, value));
        }
        finish(&mut run, &mut results);
        results.reverse();
        results
    }
}
#[cfg(test)]
mod tests {
    use super::*;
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
        assert!(m.suggestions(0., &[], &workouts).is_empty());
        m.record(1444. * 60., 6.);
        let r = m.suggestions(0., &[], &workouts);
        assert_eq!(r.len(), 1);
        assert_eq!(r[0]["duration_min"], 11);
        assert_eq!(r[0]["start"], "23:55");
        assert_eq!(r[0]["id"], m.suggestions(2., &[], &workouts)[0]["id"]);
        assert!(m
            .suggestions(
                0.,
                &[json!({"start_unix":86400,"end_unix":90000})],
                &workouts
            )
            .is_empty());
        workouts.insert(1440);
        assert!(m.suggestions(0., &[], &workouts).is_empty());
    }
}
