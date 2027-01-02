//! Build a synthetic Oura database and the bundled demo fixtures used by the
//! Sailfish UI in demo mode.
//!
//! Usage:
//!   cargo run -p oura-sailfish-helper --example seed_demo -- <db-path> <out-dir>
//!
//! Writes `<out-dir>/demo_summary.json` and `<out-dir>/demo_hourly_hr.json`.
//! All timestamps are synthetic; the data is generated from deterministic patterns
//! (no personal health data).

use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use rusqlite::{params, Connection};
use serde_json::{json, Value};

use oura_store::storage::Store;

const SERIAL: &str = "DEMO0001";
const TZ: f64 = 2.0;
const ANCHOR_UNIX: i64 = 1_797_206_400; // 2026-12-14 00:00:00 UTC
const ANCHOR_DS: i64 = 1_000;

fn ds_for(unix: i64) -> i64 {
    ANCHOR_DS + (unix - ANCHOR_UNIX) * 10
}

fn insert_event(
    conn: &Connection,
    tag: u8,
    name: &str,
    ds: i64,
    decoded: &Value,
    captured_unix: i64,
) -> Result<()> {
    // Synthetic DB: use the decoded JSON bytes as a unique non-empty body so the
    // events(slot, tag, ring_timestamp, body) uniqueness constraint is satisfied
    // for multi-page sleep_phase_data events sharing one timestamp.
    let body = decoded.to_string().into_bytes();
    conn.execute(
        "INSERT INTO events (serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
        params![
            SERIAL,
            tag as i64,
            name,
            ds,
            body,
            decoded.to_string(),
            captured_unix
        ],
    )?;
    Ok(())
}

/// Deterministic stage code for epoch `e` (0..960) of night `night` (0..10):
/// 1=deep, 2=light, 3=rem, 4=awake.
fn stage_code(night: i64, e: i64) -> u8 {
    // A little night-to-night variation so the summary isn't perfectly flat.
    let shift = ((night * 17 + 3) % 11) - 5;
    let pos = (e + shift).rem_euclid(180);
    if e < 10 || (e > 780 && (e + night) % 37 < 2) {
        return 4; // sleep onset / brief awakenings
    }
    match pos {
        0..=24 => 1,   // deep bout early in each 90-min cycle
        25..=59 => 2,  // light
        60..=104 => 3, // rem
        _ => 2,
    }
}

fn push_pages(conn: &Connection, start_unix: i64, end_unix: i64, night: i64) -> Result<()> {
    let start_ds = ds_for(start_unix);
    let end_ds = ds_for(end_unix);
    let stages: Vec<&str> = (0..960)
        .map(|e| match stage_code(night, e) {
            1 => "deep",
            2 => "light",
            3 => "rem",
            _ => "awake",
        })
        .collect();
    let chunks: Vec<&[&str]> = stages.chunks(52).collect();
    let page_count = chunks.len();
    for (page, chunk) in chunks.iter().enumerate() {
        let decoded = json!({
            "header": page as i64,
            "phases": chunk,
        });
        // All pages sit at the night end; ring_sleep_runs anchors the hypnogram to
        // the final page timestamp and walks back 30 s per epoch.
        let _ = page_count;
        insert_event(conn, 0x5a, "sleep_phase_data", end_ds, &decoded, end_unix)?;
    }
    let _ = start_ds;
    Ok(())
}

fn main() -> Result<()> {
    let mut args = std::env::args().skip(1);
    let db_path = args.next().unwrap_or_else(|| {
        eprintln!("usage: seed_demo <db-path> <out-dir>");
        std::process::exit(2);
    });
    let out_dir = args.next().unwrap_or_else(|| {
        eprintln!("usage: seed_demo <db-path> <out-dir>");
        std::process::exit(2);
    });
    let db = Path::new(&db_path);
    let out = Path::new(&out_dir);
    std::fs::create_dir_all(out)?;
    if db.exists() {
        std::fs::remove_file(db)?;
    }
    if let Some(parent) = db.parent() {
        std::fs::create_dir_all(parent)?;
    }

    {
        let store = Store::open(db).context("creating store schema")?;
        let info = oura_protocol::device::DeviceInfo {
            api_version: "1.0.0".into(),
            firmware_version: "3.4.3".into(),
            bootloader_version: "1.0.0".into(),
            bt_stack_version: "1.0.0".into(),
            mac: "A1:B2:C3:D4:E5:F6".into(),
        };
        store.upsert_device(SERIAL, Some("OURA-DEMO-4"), Some(&info))?;
    }

    let now_unix = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_secs() as i64;

    let conn = Connection::open(db)?;
    // Anchor the boot clock. 2026-12-14 00:00 UTC = 02:00 local (UTC+2).
    insert_event(
        &conn,
        0x42,
        "time_sync",
        1_000,
        &json!({ "unix_time": ANCHOR_UNIX }),
        ANCHOR_UNIX,
    )?;

    let rhr_base = 53.0_f64;
    let hrv_base = 58.0_f64;

    // 10 nights: wake dates 2026-12-15 .. 2026-12-24 (local UTC+2).
    for night in 0..10_i64 {
        let wake_midnight = ANCHOR_UNIX + (night + 1) * 86_400; // 00:00 UTC on wake day
        // Local 23:00 previous day -> UTC 21:00 previous day.
        let start_unix = wake_midnight - 3 * 3600;
        // Local 07:00 wake day -> UTC 05:00 wake day.
        let end_unix = wake_midnight + 5 * 3600;
        let start_ds = ds_for(start_unix);
        let end_ds = ds_for(end_unix);

        insert_event(
            &conn,
            0x76,
            "bedtime_period",
            end_ds,
            &json!({
                "bedtime_start_ds": start_ds,
                "bedtime_end_ds": end_ds,
                "duration_hours": 8.0,
            }),
            end_unix,
        )?;

        push_pages(&conn, start_unix, end_unix, night)?;

        // Last night: a mild "something is brewing" shift (higher RHR/temp/breath,
        // lower HRV) so the demo shows the symptom radar.
        let is_last = night == 9;
        let rhr = if is_last {
            57.0
        } else {
            rhr_base + ((night as f64) - 4.0) * 0.35 + ((night * 7) % 5) as f64 * 0.3
        };
        let hrv = if is_last {
            49.0
        } else {
            hrv_base + ((night as f64) - 4.0) * 0.7 + ((night * 3) % 7) as f64 * 1.1
        };
        let skin = if is_last {
            35.15
        } else {
            34.85 + ((night * 5) % 6) as f64 * 0.025
        };
        let breath = if is_last {
            15.4
        } else {
            14.2 + ((night * 3) % 4) as f64 * 0.1
        };
        let spo2 = if is_last { 96.0 } else { 97.0 };

        let samples = 96usize; // every 5 minutes over 8 hours
        let mut hr_bpm = Vec::with_capacity(samples);
        let mut rmssd = Vec::with_capacity(samples);
        for i in 0..samples {
            let relax = (i as f64 / samples as f64 * std::f64::consts::PI).sin();
            let hr_val = rhr + 2.5 + (i % 7) as f64 * 0.55 - relax * 1.2;
            let hrv_val = hrv + ((i * 13) % 11) as f64 - 5.0 + relax * 4.0;
            hr_bpm.push((hr_val * 10.0).round() / 10.0);
            rmssd.push((hrv_val * 10.0).round() / 10.0);
        }
        insert_event(
            &conn,
            0x5d,
            "hrv_event",
            end_ds,
            &json!({
                "interval_min": 5,
                "hr_bpm": hr_bpm,
                "rmssd_ms": rmssd,
            }),
            end_unix,
        )?;

        let temps: Vec<f64> = (0..160)
            .map(|i| {
                let wobble = ((i * 7) % 9) as f64 * 0.01 - 0.04;
                (skin + wobble) * 100.0 / 100.0
            })
            .map(|v| (v * 100.0).round() / 100.0)
            .collect();
        insert_event(
            &conn,
            0x75,
            "sleep_temp_event",
            end_ds,
            &json!({ "temps_c": temps }),
            end_unix,
        )?;

        let spo2_vals: Vec<f64> = (0..96)
            .map(|i| spo2 + if i % 11 == 0 { -1.0 } else { 0.0 })
            .collect();
        insert_event(
            &conn,
            0x6f,
            "spo2_event",
            end_ds,
            &json!({ "spo2_percent": spo2_vals }),
            end_unix,
        )?;

        // Per-window sleep samples: breathing rate + sleep_state=1.
        for k in 0..8_i64 {
            let at = start_unix + (k + 1) * 3300;
            let b = breath + ((k * 3) % 5) as f64 * 0.08 - 0.16;
            insert_event(
                &conn,
                0x6a,
                "sleep_period_information_2",
                ds_for(at),
                &json!({
                    "sleep_state": 1,
                    "breath": (b * 100.0).round() / 100.0,
                    "hr": rhr,
                }),
                at,
            )?;
        }

        // A few motion events through the night.
        for k in 0..16_i64 {
            let at = start_unix + (k + 1) * 1700;
            insert_event(
                &conn,
                0x47,
                "motion_event",
                ds_for(at),
                &json!({ "motion_seconds": if k % 5 == 0 { 4.0 } else { 0.0 } }),
                at,
            )?;
        }
    }

    // Daily activity: local-midnight MET bins for 10 days ending 2026-12-24.
    for day in 0..10_i64 {
        // Wake day (local) = 2026-12-15 + day; local midnight = UTC midnight - 2h.
        let local_midnight = ANCHOR_UNIX + (day + 1) * 86_400 - 2 * 3600;
        let mut met = vec![1.0_f64; 1440];
        let weekday_factor: f64 = match (day + 1) % 7 {
            5 | 6 => 0.7,
            _ => 1.0,
        };
        for (minute, m) in met.iter_mut().enumerate() {
            let h = minute / 60;
            if (8 * 60..8 * 60 + 40).contains(&minute) {
                *m = 2.8 * weekday_factor.max(0.5);
            } else if (12 * 60 + 30..13 * 60 + 10).contains(&minute) {
                *m = 3.2 * weekday_factor.max(0.5);
            } else if (17 * 60 + 30..18 * 60).contains(&minute) && weekday_factor > 0.8 {
                *m = 7.5;
            } else if (7 * 60..22 * 60).contains(&h) && minute % 17 == 0 {
                *m = 2.6;
            }
        }
        // Exercise real packet boundaries, including a partial final packet.
        for (index, bins) in met.chunks(13).enumerate() {
            let last = local_midnight + (13 * index + bins.len() - 1) as i64 * 60;
            insert_event(
                &conn,
                0x50,
                "activity_information",
                ds_for(last),
                &json!({ "met": bins }),
                last,
            )?;
        }
    }

    // Four low-motion quarters per day, spread across the waking hours.
    // Each quarter has two bursts of four packets separated by five minutes.
    for day in 1..=10_i64 {
        for (i, hour) in [10, 11, 14, 16].iter().enumerate() {
            let at = ANCHOR_UNIX + day * 86400 + (hour - 2) * 3600 + 300;
            let (base, delta) = if day < 6 { (900, 20) } else {
                [(1020, 30), (900, 20), (840, 17), (760, 10)][i]
            };
            let ibi = [base-delta,base+delta,base-delta,base+delta,base-delta,base+delta,base-delta];
            for j in 0..8 {
                let t = at + (j / 4) * 300 + (j % 4) * 7;
                insert_event(&conn, 0x80, "green_ibi_quality_event", ds_for(t),
                    &json!({"quality":[1,1,1,1,1,1,1],"ibi_ms":ibi,
                        "hr_bpm":ibi.map(|ms|60000/ms)}), t)?;
            }
        }
    }

    // Daytime HR samples for the last two days (hourly bars + latest HR).
    let mut latest_hr_unix = 0_i64;
    for day in 0..2_i64 {
        // 2026-12-23 and 2026-12-24 local daytime 07:00..22:00 (UTC 05:00..20:00).
        let day_midnight = ANCHOR_UNIX + (9 + day) * 86_400; // 00:00 UTC (Dec 23, Dec 24)
        for hour in 0..16_i64 {
            let at = day_midnight + (5 + hour) * 3600; // UTC 05:00..20:00 = local 07..22
            let base = if hour < 2 { 56.0 } else if hour < 10 { 64.0 } else { 70.0 };
            let bpm: Vec<f64> = (0..5)
                .map(|k| {
                    let v = base + ((hour * 3 + k * 7) % 9) as f64 - 4.0;
                    v.round()
                })
                .collect();
            insert_event(
                &conn,
                0x80,
                "green_ibi_quality_event",
                ds_for(at),
                &json!({ "hr_bpm": bpm, "ibi_ms": [880, 870, 860, 850, 840] }),
                at,
            )?;
            latest_hr_unix = latest_hr_unix.max(at);
        }
    }
    // A separate synthetic Routes recording with a 20-second signal gap.
    let workout_start = ANCHOR_UNIX + 10 * 86_400 + 7 * 3600;
    for i in 0..=120 {
        if (51..54).contains(&i) { continue; }
        let bpm = 84 + 18 * (i / 20).min(5);
        conn.execute(
            "INSERT INTO readings(serial, kind, value, unit, captured_unix)
             VALUES (?1, 'heart_rate_workout', ?2, 'bpm', ?3)",
            params![SERIAL, bpm, workout_start + i * 5],
        )?;
    }

    // Latest cached HR reading.
    let latest_at = ANCHOR_UNIX + 10 * 86_400 + 10 * 3600; // 2026-12-24 10:00 UTC (12:00 local)
    insert_event(
        &conn,
        0x80,
        "green_ibi_quality_event",
        ds_for(latest_at),
        &json!({ "hr_bpm": [64, 65, 63, 64], "ibi_ms": [938, 923, 952, 938] }),
        latest_at,
    )?;
    let _ = latest_hr_unix;

    // Device freshness: pretend the last sync happened right now.
    let now_for_sync = now_unix.max(latest_at);
    conn.execute(
        "INSERT INTO sync_state (serial, next_cursor, last_sync_unix)
         VALUES (?1, ?2, ?3)
         ON CONFLICT(serial) DO UPDATE SET
           next_cursor = excluded.next_cursor,
           last_sync_unix = excluded.last_sync_unix",
        params![SERIAL, 12345, now_for_sync],
    )?;
    drop(conn);

    // profile.json next to the db (open_health reads this for BMR / sleep score).
    let profile = json!({
        "sex": "M",
        "age": 34.0,
        "height_m": 1.80,
        "weight_kg": 76.0,
        "ring_size": 10.0,
    });
    if let Some(dir) = db.parent() {
        std::fs::write(dir.join("profile.json"), serde_json::to_vec_pretty(&profile)?)?;
    }

    let summary = oura_summary::build_summary(db, TZ, &oura_summary::NoModelRunner)
        .context("building demo summary")?;
    std::fs::write(
        out.join("demo_summary.json"),
        serde_json::to_vec_pretty(&summary)?,
    )?;
    let hourly = oura_summary::hourly_hr::hourly_hr(db, TZ, 7)
        .context("building demo hourly HR")?;
    std::fs::write(
        out.join("demo_hourly_hr.json"),
        serde_json::to_vec_pretty(&hourly)?,
    )?;

    // Keep a copy of the generated db+profile next to the fixtures for tests?
    // The caller decides where the temp DB goes; nothing personal is in it.
    eprintln!(
        "wrote {} and {}",
        out.join("demo_summary.json").display(),
        out.join("demo_hourly_hr.json").display()
    );
    Ok(())
}
