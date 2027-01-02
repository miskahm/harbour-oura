//! Sailfish Readiness v1. Local heuristics, independent of Oura's private scoring model.
use super::{median_of, offset_seconds};
use serde_json::{json, Value};
use std::collections::BTreeMap;

#[derive(Default)]
struct Measures {
    rhr: Option<f64>,
    hrv: Option<f64>,
    sleep: Option<f64>,
    fragmentation: Option<f64>,
    temp: Option<f64>,
    breath: Option<f64>,
}

fn measures(n: &Value) -> Measures {
    let sleep = n["metrics"]["asleep_min"]
        .as_f64()
        .filter(|m| *m > 0. && n["staging_complete"] == true);
    let fragmentation = sleep.and_then(|m| {
        let stages = n["stages_full"].as_array()?;
        let shifts = stages
            .windows(2)
            .filter(|p| {
                matches!(
                    (p[0].as_i64(), p[1].as_i64()),
                    (Some(1..=3), Some(4)) | (Some(1 | 3), Some(2))
                )
            })
            .count();
        Some(shifts as f64 * 60. / m)
    });
    Measures {
        rhr: n["rhr"].as_f64().filter(|v| (30.0..=200.0).contains(v)),
        hrv: n["hrv_ms"].as_f64().filter(|v| *v > 0.),
        sleep,
        fragmentation,
        temp: n["skin_temp"]
            .as_f64()
            .filter(|_| n["skin_temp_source"] == "window"),
        breath: n["breath_rate"]
            .as_f64()
            .filter(|v| (4.0..=40.0).contains(v)),
    }
}

fn component(n: &Value, key: &str) -> Option<f64> {
    n["sleep_score"]["components"]
        .as_array()?
        .iter()
        .find(|c| c["key"] == key)?["score"]
        .as_f64()
}

fn score(n: &Value, day: i64, now: &Measures, history: &BTreeMap<i64, Measures>) -> Value {
    // All ranges are calendar days, never the last N rows.
    let baseline = |field: fn(&Measures) -> Option<f64>, required: usize| {
        let values: Vec<_> = history
            .range(day - 90..day)
            .filter_map(|(_, m)| field(m))
            .collect();
        if values.len() < required {
            None
        } else {
            median_of(&values)
        }
    };
    let mut parts = json!({});
    let mut groups = json!({});
    let mut total = 0.;
    let mut weight = 0.;
    let mut count = 0;
    let mut add = |name: &str, w: f64, items: &[(&str, Option<f64>)]| {
        let mut sum = 0.;
        let mut available = 0;
        for &(key, value) in items {
            if let Some(v) = value {
                let score = v.clamp(0., 100.);
                parts[key] = json!(score.round());
                sum += score;
                available += 1;
            }
        }
        if available > 0 {
            let mean = sum / available as f64;
            groups[name] = json!(mean.round());
            total += w * mean;
            weight += w;
            count += available;
        }
    };
    let rhr = now
        .rhr
        .zip(baseline(|m| m.rhr, 7))
        .map(|(x, b)| 100. - 5. * (x - b - 2.).max(0.) - 4. * (b - x - 8.).max(0.));
    let balance = now.hrv.zip(baseline(|m| m.hrv, 14)).and_then(|(x, b)| {
        let (mut sum, mut weights, mut days) = (x, 1., 1);
        for (&d, m) in history.range(day - 13..day) {
            if let Some(y) = m.hrv {
                let w = 1. - (day - d) as f64 / 14.;
                sum += w * y;
                weights += w;
                days += 1;
            }
        }
        (days >= 7).then_some(100. - 200. * (1. - sum / weights / b).max(0.))
    });
    let recovery = now.sleep.and_then(|_| {
        let minutes = n["hr_low_before_wake_min"].as_f64()?;
        let stages = n["stages_full"].as_array()?;
        let span = (n["end_unix"].as_i64()? - n["start_unix"].as_i64()?) as f64 / 60.;
        if stages.is_empty() || minutes > span || minutes < 0. {
            return None;
        }
        let epoch = span / stages.len() as f64;
        let asleep = stages
            .iter()
            .rev()
            .take((minutes / epoch).round() as usize)
            .filter(|s| matches!(s.as_i64(), Some(1..=3)))
            .count() as f64
            * epoch;
        Some(100. * asleep / 360.)
    });
    add(
        "recovery",
        40.,
        &[("rhr", rhr), ("hrv", balance), ("after_low", recovery)],
    );
    let duration = now.sleep.and_then(|x| {
        let norm = component(n, "duration")?;
        Some(match baseline(|m| m.sleep, 7) {
            Some(b) => 0.5 * norm + 50. * (x / b).min(1.),
            None => norm,
        })
    });
    let frag = now
        .fragmentation
        .zip(baseline(|m| m.fragmentation, 14))
        .map(|(x, b)| 100. - 15. * (x - b).max(0.));
    add(
        "sleep",
        40.,
        &[
            ("duration", duration),
            (
                "stages",
                now.sleep.and_then(|_| component(n, "architecture")),
            ),
            ("awake", now.sleep.and_then(|_| component(n, "waso"))),
            ("fragmentation", frag),
        ],
    );
    let temp = now
        .temp
        .zip(baseline(|m| m.temp, 7))
        .map(|(x, b)| 100. - 60. * ((x - b).abs() - 0.2).max(0.));
    let breath = now
        .breath
        .zip(baseline(|m| m.breath, 14))
        .map(|(x, b)| 100. - 20. * ((x - b).abs() - 0.5).max(0.));
    add("body", 20., &[("temperature", temp), ("breath", breath)]);
    let group_count = groups.as_object().unwrap().len();
    if count < 2 || (groups["sleep"].is_null() && groups["recovery"].is_null()) {
        return Value::Null;
    }
    json!({"score":(total/weight).round(),"groups":groups,"parts":parts,
        "count":count,"preliminary":group_count<3 || count<7,"version":1})
}

pub(super) fn attach(nights: &mut [Value], tz: f64) {
    // One main window per local wake date. Score before inserting into history.
    let mut main = BTreeMap::new();
    for (i, n) in nights.iter().enumerate() {
        let (Some(a), Some(b)) = (n["start_unix"].as_i64(), n["end_unix"].as_i64()) else {
            continue;
        };
        if b - a < 10800 {
            continue;
        }
        let day = (b + offset_seconds(tz)).div_euclid(86400);
        let best = main.entry(day).or_insert((0, i));
        if b - a > best.0 {
            *best = (b - a, i);
        }
    }
    let mut history = BTreeMap::new();
    for (day, (_, i)) in main {
        history = history.split_off(&(day - 90));
        let m = measures(&nights[i]);
        nights[i]["readiness"] = score(&nights[i], day, &m, &history);
        history.insert(day, m);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn night(day: i64) -> Value {
        json!({"start_unix":day*86400,"end_unix":day*86400+28800,
            "rhr":55,"hrv_ms":50,"skin_temp":33,"skin_temp_source":"window","breath_rate":14,
            "hr_low_before_wake_min":360,"staging_complete":true,"stages_full":[2,1,3,2,2,2,2,4],
            "metrics":{"asleep_min":420},"sleep_score":{"components":[
                {"key":"duration","score":90},{"key":"architecture","score":80},{"key":"waso","score":70}]}})
    }
    #[test]
    fn causal_and_calendar_gated() {
        let mut n: Vec<_> = (0..=14).map(night).collect();
        n.push(night(110));
        attach(&mut n, 0.);
        assert_eq!(n[0]["readiness"]["parts"]["after_low"], 83.);
        assert_eq!(n[0]["readiness"]["preliminary"], true);
        assert!(n[13]["readiness"]["parts"]["breath"].is_null());
        assert_eq!(n[14]["readiness"]["count"], 9);
        assert_eq!(n[14]["readiness"]["preliminary"], false);
        assert!(n[15]["readiness"]["parts"]["fragmentation"].is_null());
        let before = n[13]["readiness"].clone();
        let healthy = n[14]["readiness"]["score"].as_f64().unwrap();
        n[14]["rhr"] = json!(75);
        n[14]["skin_temp_source"] = json!("mean");
        attach(&mut n, 0.);
        assert_eq!(before, n[13]["readiness"]);
        assert!(n[14]["readiness"]["score"].as_f64().unwrap() < healthy);
        assert!(n[14]["readiness"]["parts"]["temperature"].is_null());
    }
    #[test]
    fn missing_groups_renormalize_without_zeroes() {
        let mut n = [night(0)];
        n[0]["hr_low_before_wake_min"] = Value::Null;
        attach(&mut n, 0.);
        let r = &n[0]["readiness"];
        assert_eq!(r["count"], 3);
        assert_eq!(r["score"], 80.);
        assert!(r["groups"]["recovery"].is_null());
        assert!(r["groups"]["body"].is_null());
    }

    #[test]
    fn hrv_needs_recent_days_and_weights_newer_readings_more() {
        let mut nights: Vec<_> = (0..=14).map(night).collect();
        nights.push(night(40));
        nights[14]["hrv_ms"] = json!(25);
        attach(&mut nights, 0.);
        let latest = nights[14]["readiness"]["parts"]["hrv"].as_f64().unwrap();
        assert!(nights[15]["readiness"]["parts"]["hrv"].is_null());
        nights[14]["hrv_ms"] = json!(50);
        nights[1]["hrv_ms"] = json!(25);
        nights.reverse();
        attach(&mut nights, 0.);
        assert!(nights[1]["readiness"]["parts"]["hrv"].as_f64().unwrap() > latest);
    }

    #[test]
    fn incomplete_sleep_and_duplicate_wake_days() {
        let mut n = vec![night(1), night(1), night(2)];
        n[0]["end_unix"] = json!(86400 + 12000);
        n[2]["staging_complete"] = json!(false);
        attach(&mut n, 0.);
        assert!(n[0]["readiness"].is_null());
        assert!(n[1]["readiness"]["score"].is_number());
        assert!(n[2]["readiness"].is_null());
    }
}
