//! Local weekly estimate. Keep scores anchored to completed day/sleep pairs
//! and use the same dated, personal component scores as Readiness.
use super::{ymd_label, DAY};
use serde_json::{json, Value};
use std::collections::BTreeMap;

const REQUIRED: usize = 21;

struct Pair {
    load: f64,
    heart: f64,
    sleep: f64,
    temperature: Option<f64>,
}

// Key by wake date so a second sleep cannot add another vote for that day.
#[derive(Default)]
pub(super) struct Weekly(BTreeMap<i64, Pair>);

impl Weekly {
    pub(super) fn record(&mut self, wake: i64, load: f64, parts: &Value) {
        let get = |key: &str| parts[key].as_f64().filter(|x| (0.0..=100.0).contains(x));
        let (Some(rhr), Some(hrv), Some(awake), Some(frag)) =
            (get("rhr"), get("hrv"), get("awake"), get("fragmentation"))
        else {
            return;
        };
        self.0.insert(
            wake,
            Pair {
                load,
                heart: 100. - (rhr + hrv) / 2.,
                sleep: 100. - (awake + frag) / 2.,
                temperature: get("temperature").map(|v| 100. - v),
            },
        );
    }

    pub(super) fn report(&self, as_of: i64) -> Value {
        // Epoch day zero was Thursday. Include the sleep ending on Sunday.
        let sunday = as_of - (as_of + 4).rem_euclid(7);
        let mut values = [0.; 4];
        let mut pairs = 0;
        let mut temperatures = 0;
        for (_, p) in self.0.range(sunday - 30..=sunday) {
            pairs += 1;
            values[0] += p.load;
            values[1] += p.heart;
            values[2] += p.sleep;
            if let Some(t) = p.temperature {
                values[3] += t;
                temperatures += 1;
            }
        }
        let mut out = json!({
            "through":ymd_label((sunday * DAY) as f64, 0.),
            "pairs":pairs,
            "temperature_pairs":temperatures
        });
        if pairs < REQUIRED {
            return out;
        }
        let mut total = 0.;
        let mut count = 0;
        for (i, key) in ["load", "heart", "sleep", "temperature"].iter().enumerate() {
            if i == 3 && temperatures < REQUIRED {
                continue;
            }
            let n = if i == 3 { temperatures } else { pairs };
            let mean = values[i] / n as f64;
            out[*key] = json!(mean.round());
            total += mean;
            count += 1;
        }
        let score = (total / count as f64).round();
        out["score"] = json!(score);
        out["level"] = json!(if score >= 50. {
            2
        } else if score >= 25. {
            1
        } else {
            0
        });
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn parts() -> Value {
        json!({"rhr":60,"hrv":80,"awake":90,"fragmentation":70,"temperature":80})
    }
    #[test]
    fn exact_boundary_sunday_cadence_and_expiration() {
        let mut w = Weekly::default();
        // 1970-02-01 is Sunday, and day zero is just outside its window.
        for day in 0..=20 {
            w.record(day, 50., &parts());
        }
        let short = w.report(31);
        assert_eq!(short["through"], "1970-02-01");
        assert_eq!(short["pairs"], 20);
        assert!(short["level"].is_null());
        w.record(31, 50., &parts());
        let week = w.report(31);
        assert_eq!(week["pairs"], 21);
        assert_eq!(week["temperature_pairs"], 21);
        assert_eq!(week["score"], 30.);
        assert_eq!(week["level"], 1);
        assert_eq!(week["heart"], 30.);
        assert_eq!(week["sleep"], 20.);
        w.record(32, 0., &parts());
        assert_eq!(w.report(37), week);
        assert!(w.report(38)["level"].is_null());
    }
    #[test]
    fn incomplete_duplicate_and_unavailable_temperature() {
        let mut w = Weekly::default();
        for day in 1..=20 {
            w.record(day, 50., &parts());
        }
        w.record(20, 50., &parts());
        for key in ["rhr", "hrv", "fragmentation", "awake"] {
            let mut p = parts();
            p[key] = Value::Null;
            w.record(21, 100., &p);
            assert_eq!(w.report(31)["pairs"], 20);
        }
        let mut p = parts();
        p["temperature"] = Value::Null;
        w.record(21, 50., &p);
        let week = w.report(31);
        assert_eq!(week["temperature_pairs"], 20);
        assert!(week["temperature"].is_null());
        assert_eq!(week["score"], 33.);
    }
}
