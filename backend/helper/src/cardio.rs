//! Experimental CVA. Only grouped baseline results reach the Qt process.
use anyhow::{ensure, Result};
use oura_summary::{ModelInputs, ModelOutputs, ModelRunner};
use rusqlite::{Connection, OpenFlags};
use serde_json::{json, Value};
use std::collections::BTreeMap;
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

const REQUIRED: usize = 14;
const WINDOW: i64 = 30;
const MODEL: &str = "/usr/share/harbour-oura/cva/cva_1_3_0.pt";
type Nights = BTreeMap<i64, Vec<(i64, Vec<i32>)>>;
type Daily = BTreeMap<i64, [f64; 2]>;

pub struct Runner(Value);

impl Runner {
    pub fn load(db: &Path) -> Self {
        Self(
            std::fs::read(db.with_file_name("settings.json"))
                .ok()
                .and_then(|b| serde_json::from_slice(&b).ok())
                .unwrap_or_default(),
        )
    }

    fn paired(&self, (serial, mac): (&str, &str)) -> Option<&Value> {
        let settings = &self.0;
        let paired = !serial.is_empty()
            && settings["ringName"]
                .as_str()
                .is_some_and(|s| s.ends_with(&format!(" {serial}")))
            || (mac.len() == 17
                && settings["ringAddress"].as_str().is_some_and(|s| {
                    s.to_lowercase()
                        .ends_with(&format!("/dev_{}", mac.to_lowercase().replace(':', "_")))
                }));
        (paired && settings["demoMode"] != true).then_some(&settings["cvaProfile"])
    }
}

impl ModelRunner for Runner {
    fn demographics(&self, device: Option<(&str, &str)>) -> Option<oura_summary::Demographics> {
        let v = self.paired(device?)?;
        let [sex, height_m, age, ring_size] = profile(v)?;
        let weight_kg = v["weightKg"].as_f64()?;
        (v["useForEstimates"] == true && weight_kg > 0. && weight_kg < 1000.).then_some(
            oura_summary::Demographics {
                sex: if sex == 1. { 'M' } else { 'F' },
                height_m,
                age,
                ring_size,
                weight_kg,
            },
        )
    }

    fn run(&self, input: ModelInputs) -> ModelOutputs {
        let user = input.device.and_then(|d| self.paired(d)).and_then(profile);
        let steps = input.device.filter(|d| self.paired(*d).is_some())
            .and_then(|(serial, _)| crate::steps::estimate(&input, serial).ok())
            .unwrap_or_default();
        let state = baseline(input, user).unwrap_or_else(|_| json!({"status":"unavailable"}));
        ModelOutputs {
            steps,
            cva: Some(state),
            ..Default::default()
        }
    }
}

fn profile(v: &Value) -> Option<[f64; 4]> {
    let sex = match v["sex"].as_str()? {
        "M" => 1.,
        "F" => 0.,
        _ => return None,
    };
    let age = v["age"].as_i64()?;
    let height = v["heightCm"].as_i64()?;
    let size = v["ringSize"].as_i64()?;
    ((15..=120).contains(&age) && (110..=250).contains(&height) && (4..=15).contains(&size))
        .then_some([sex, height as f64 / 100., age as f64, size as f64])
}

fn unpack(bytes: &[u8]) -> Option<Vec<i32>> {
    let mut samples: Vec<i32> = Vec::with_capacity(1500);
    let mut src = bytes.iter().copied();
    while let Some(b) = src.next() {
        let value = if b == 0x80 {
            i32::from_le_bytes([0, src.next()?, src.next()?, src.next()?]) >> 8
        } else {
            *samples.last()? + b as i8 as i32
        };
        if !(-8388608..=8388607).contains(&value) || samples.len() == 1500 {
            return None;
        }
        samples.push(value);
    }
    (samples.len() == 1500 && samples.iter().any(|&v| v != samples[0])).then_some(samples)
}

#[derive(Default)]
struct Capture {
    start: i64,
    last: i64,
    previous_size: usize,
    bytes: Vec<u8>,
}
fn segments(
    conn: &Connection,
    serial: &str,
    mut accept: impl FnMut(i64, i64, i64, Vec<i32>),
) -> Result<()> {
    let mut stmt = conn.prepare(
        "SELECT tag,ring_timestamp,body,captured_unix FROM events
        WHERE serial=?1 AND tag IN (65,108,129) ORDER BY id",
    )?;
    let mut rows = stmt.query([serial])?;
    let mut active: Option<Capture> = None;
    while let Some(row) = rows.next()? {
        let tag: u8 = row.get(0)?;
        let stamp: i64 = row.get(1)?;
        let body: Vec<u8> = row.get(2)?;
        match tag {
            0x41 => active = None, // reboot
            0x6c if body.first() == Some(&13) => {
                let old = active.take();
                match body.get(1) {
                    Some(0 | 1) => {
                        active = Some(Capture {
                            start: stamp,
                            last: stamp,
                            ..Default::default()
                        })
                    }
                    Some(3) => {
                        if let Some(c) = old {
                            if stamp >= c.last && (290..=350).contains(&(stamp - c.start)) {
                                if let Some(wave) = unpack(&c.bytes) {
                                    accept(c.start, stamp, row.get(3)?, wave);
                                }
                            }
                        }
                    }
                    _ => {}
                }
            }
            0x81 => {
                if let Some(c) = active.as_mut() {
                    if stamp < c.last
                        || body.is_empty()
                        || body.len() > 14
                        || c.bytes.len() + body.len() > 6000
                        || (!c.bytes.is_empty() && (stamp == c.last || c.previous_size != 14))
                    {
                        active = None;
                    } else {
                        c.last = stamp;
                        c.previous_size = body.len();
                        c.bytes.extend_from_slice(&body);
                    }
                }
            }
            _ => {}
        }
    }
    Ok(())
}

fn day(unix: f64, tz: f64) -> i64 {
    ((unix + tz * 3600.) / 86400.).floor() as i64
}

fn baseline(input: ModelInputs, user: Option<[f64; 4]>) -> Result<Value> {
    let now = SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs_f64();
    let today = day(now, input.tz);
    let Some((serial, _)) = input.device else {
        return Ok(json!({"status":"unpaired"}));
    };
    let conn = Connection::open_with_flags(input.db, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    // The summary clock combines events. Never mix devices in one sleep window.
    if conn.query_row(
        "SELECT EXISTS(SELECT 1 FROM events WHERE serial<>?1 AND tag IN (118,129))",
        [&serial],
        |r| r.get::<_, bool>(0),
    )? {
        return Ok(json!({"status":"mixed_devices"}));
    }
    let mut windows = Vec::new();
    for &[start, end, cap] in input.sleep_ranges {
        if end - start < oura_summary::sleep_score::MIN_BASELINE_SLEEP_DS {
            continue;
        }
        if let Some(wake) = input.clock.dated_unix(end, cap) {
            let d = day(wake, input.tz);
            if wake <= now && (today - WINDOW + 1..=today).contains(&d) {
                windows.push((start, end, wake, d));
            }
        }
    }
    let mut nights = Nights::new();
    if !windows.is_empty() {
        segments(&conn, serial, |start, end, cap, wave| {
            let Some(t) = input.clock.dated_unix(start, cap) else {
                return;
            };
            if let Some(&(_, _, _, d)) = windows.iter().find(|&&(a, b, w, _)| {
                start >= a && end <= b && t >= w - (b - a) as f64 / 10. && t <= w
            }) {
                nights
                    .entry(d)
                    .or_default()
                    .push(((t * 1000.).round() as i64, wave));
            }
        })?;
    }
    for values in nights.values_mut() {
        values.sort_by_key(|v| v.0);
        values.dedup_by_key(|v| v.0);
    }
    Ok(evaluate(
        nights,
        today,
        user,
        Path::new(MODEL).is_file(),
        infer,
    ))
}

fn infer(nights: &Nights, user: [f64; 4]) -> Result<Daily> {
    let output = run_worker("--oura-cva-worker", &json!({"nights":nights,"profile":user}))?;
    Ok(serde_json::from_slice(&output)?)
}

pub(crate) fn run_worker(command: &str, request: &Value) -> Result<Vec<u8>> {
    let mut worker = Command::new(std::env::current_exe()?)
        .arg(command)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let sent = serde_json::to_writer(worker.stdin.take().unwrap(), request);
    let out = worker.wait_with_output()?;
    sent?;
    ensure!(out.status.success());
    Ok(out.stdout)
}

fn evaluate(
    mut nights: Nights,
    today: i64,
    user: Option<[f64; 4]>,
    runtime: bool,
    model: impl FnOnce(&Nights, [f64; 4]) -> Result<Daily>,
) -> Value {
    nights.retain(|d, v| (today - WINDOW + 1..=today).contains(d) && !v.is_empty());
    let mut result = json!({"status":"collecting","nights":nights.len(),"required":REQUIRED,
        "as_of_day":today,"runtime":runtime,"profile":user.is_some()});
    if nights.len() < REQUIRED {
        return result;
    }
    let Some(user) = user else {
        result["status"] = json!("profile");
        return result;
    };
    if !runtime {
        result["status"] = json!("runtime");
        return result;
    }
    let Ok(mut daily) = model(&nights, user) else {
        result["status"] = json!("model_error");
        return result;
    };
    daily.retain(|d, p| nights.contains_key(d) && p.iter().all(|v| v.is_finite() && *v > 0.));
    result["accepted"] = json!(daily.len());
    if daily.len() < REQUIRED {
        result["status"] = json!("quality");
        return result;
    }
    // One vote per wake date. This is a local estimator, not Oura calibration.
    let median = |idx: usize| {
        let mut v: Vec<_> = daily.values().map(|p| p[idx]).collect();
        v.sort_by(f64::total_cmp);
        (v[(v.len() - 1) / 2] + v[v.len() / 2]) / 2.
    };
    result["status"] = json!("ready");
    result["age"] = json!(median(0));
    result["pwv"] = json!(median(1));
    result["delta"] = json!((median(0) - user[2]).round());
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    fn nights(n: i64) -> Nights {
        (0..n).map(|d| (100 - d, vec![(0, vec![1, 2])])).collect()
    }
    const USER: [f64; 4] = [1., 1.78, 35., 9.];
    #[test]
    fn exact_window_and_duplicates() {
        let mut batch = nights(12);
        batch.insert(71, vec![(0, vec![1, 2]); 6]);
        batch.insert(70, vec![(0, vec![1, 2])]);
        batch.insert(101, vec![(0, vec![1, 2])]);
        let v = evaluate(batch, 100, Some(USER), true, |_, _| {
            panic!("premature inference")
        });
        assert_eq!(v["nights"], 13);
        assert!(v["age"].is_null() && v["pwv"].is_null());
        assert_eq!(day(86400. - 3600., 2.), 1);
        assert_eq!(day(86400. - 3600., -2.), 0);
    }
    #[test]
    fn profile_runtime_and_quality_gates() {
        let missing = evaluate(nights(14), 100, None, true, |_, _| panic!());
        assert_eq!(missing["status"], "profile");
        let unavailable = evaluate(nights(14), 100, Some(USER), false, |_, _| panic!());
        assert_eq!(unavailable["status"], "runtime");
        let v = evaluate(nights(14), 100, Some(USER), true, |n, _| {
            let mut out: Daily = n.keys().map(|d| (*d, [35., 7.])).collect();
            out.insert(99, [f64::NAN, 7.]);
            out.insert(0, [44., 8.]);
            Ok(out)
        });
        assert_eq!(v["accepted"], 13);
        assert!(v["age"].is_null());
        let v = evaluate(nights(14), 100, Some(USER), true, |n, _| {
            Ok(n.keys()
                .map(|d| (*d, [if *d < 94 { 40. } else { 42. }, 7.]))
                .collect())
        });
        assert_eq!(v["status"], "ready");
        assert_eq!(v["age"], 41.);
        assert_eq!(v["delta"], 6.);
    }
    #[test]
    fn estimates_require_consent_weight_and_matching_ring() {
        let mut r = Runner(json!({"ringName":"QA TEST", "cvaProfile":{
            "sex":"F","ringSize":8,"age":42,"heightCm":162,"weightKg":63.5}}));
        let device = Some(("TEST", ""));
        assert!(r.demographics(device).is_none());
        r.0["cvaProfile"]["useForEstimates"] = json!(true);
        let d = r.demographics(device).unwrap();
        assert_eq!(
            (d.sex, d.age, d.height_m, d.weight_kg),
            ('F', 42., 1.62, 63.5)
        );
        assert!(r.demographics(Some(("OTHER", ""))).is_none());
        r.0["demoMode"] = json!(true);
        assert!(r.demographics(device).is_none());
        r.0["demoMode"] = json!(false);
        r.0["cvaProfile"]["weightKg"] = Value::Null;
        assert!(r.demographics(device).is_none());
    }

    #[test]
    fn profile_requires_explicit_values() {
        assert!(profile(&json!({})).is_none());
        for (age, cm, valid) in [
            (15, 110, true),
            (120, 250, true),
            (14, 170, false),
            (121, 180, false),
            (20, 109, false),
            (20, 251, false),
        ] {
            assert_eq!(
                profile(&json!({"sex":"F","ringSize":8,"age":age,"heightCm":cm})).is_some(),
                valid
            );
        }
    }
    #[test]
    fn anchor_and_packet_integrity() {
        let mut body = vec![128, 255, 255, 255];
        body.extend([1; 1499]);
        let x = unpack(&body).unwrap();
        assert_eq!((x[0], x[11], x[1499]), (-1, 10, 1498));
        assert!(unpack(&body[1..]).is_none());
        assert!(unpack(&body[..1499]).is_none());
        assert!(unpack(&[128, 0, 0]).is_none());
        assert!(unpack(
            &[128, 0, 0, 0]
                .into_iter()
                .chain([0; 1499])
                .collect::<Vec<_>>()
        )
        .is_none());
    }
}
