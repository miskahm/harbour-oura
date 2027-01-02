//! Optional private gait inference. Only minute totals leave the helper.
use anyhow::{ensure, Result};
use oura_protocol::events::{parse_motion_event, unpack_real_steps};
use oura_summary::ModelInputs;
use rusqlite::{Connection, OpenFlags};
use serde_json::json;
use std::collections::BTreeMap;
use std::path::Path;

const BASE: &str = "/usr/share/harbour-oura/cva/steps";
const DAY: i64 = 86_400_000;

#[derive(Default)]
struct Packets {
    motion: BTreeMap<i64, [i32; 8]>,
    first: BTreeMap<i64, (i64, [u8; 14])>,
    second: BTreeMap<i64, (i64, [u8; 14])>,
}

impl Packets {
    fn push(&mut self, tag: u8, tick: i64, ms: i64, body: &[u8]) {
        if tag == 0x47 {
            if let Some(m) = parse_motion_event(body) {
                self.motion.insert(
                    ms,
                    [
                        m.orientation.into(),
                        m.motion_seconds.into(),
                        m.avg_x,
                        m.avg_y,
                        m.avg_z,
                        m.regularity.into(),
                        m.low_intensity.unwrap_or(0).into(),
                        m.high_intensity.unwrap_or(0).into(),
                    ],
                );
            }
        } else if let Ok(bytes) = body.try_into() {
            let map = if tag == 0x7e {
                &mut self.first
            } else {
                &mut self.second
            };
            map.insert(ms, (tick, bytes));
        }
    }

    fn gait(&self) -> Vec<(i64, [u16; 27])> {
        self.first
            .iter()
            .filter_map(|(&ms, (tick, a))| {
                // Match on both the counter and resolved wall time. A reboot
                // can reuse a tick. The two halves may cross a sync boundary.
                let (_, (_, b)) = self
                    .second
                    .range(ms..=ms + 1000)
                    .find(|(_, (t, _))| tick.checked_add(1) == Some(*t))?;
                Some((ms, unpack_real_steps(a, b)?))
            })
            .collect()
    }
}

fn totals(rows: &[(i64, f64)], lo: i64, hi: i64, offset: i64) -> Result<BTreeMap<i64, u32>> {
    let mut result = BTreeMap::new();
    let mut day = None;
    let mut sum = 0_f64;
    for &(minute, count) in rows {
        ensure!((lo..=hi).contains(&minute) && (0.0..=300.).contains(&count));
        ensure!(result
            .last_key_value()
            .is_none_or(|(&prev, _)| prev < minute));
        let local = (minute + offset).div_euclid(1440);
        if day != Some(local) {
            sum = 0.;
            day = Some(local);
        }
        // Carry fractions so window deductions, Routes and daily totals agree.
        let prior = sum.round();
        sum += count;
        result.insert(minute, (sum.round() - prior) as u32);
    }
    Ok(result)
}

pub fn estimate(input: &ModelInputs, serial: &str) -> Result<BTreeMap<i64, u32>> {
    ensure!(!serial.is_empty() && serial != "unknown");
    let base = Path::new(BASE);
    ensure!(
        base.join("steps_motion_decoder_2_0_0.pt").is_file()
            && base.join("step_counter_1_3_0.pt").is_file()
    );
    let conn = Connection::open_with_flags(input.db, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    ensure!(!conn.query_row(
        "SELECT EXISTS(SELECT 1 FROM events WHERE serial<>?1)",
        [serial],
        |r| r.get::<_, bool>(0)
    )?);
    let mut stmt = conn.prepare(
        "SELECT tag,ring_timestamp,captured_unix,body FROM events
        WHERE serial=?1 AND tag IN (71,126,127) ORDER BY id DESC LIMIT 100000",
    )?;
    let mut rows = stmt.query([serial])?;
    let mut packets = Packets::default();
    let offset = (input.tz * 60.).round() as i64;
    let mut latest = 0;
    while let Some(row) = rows.next()? {
        let tick: i64 = row.get(1)?;
        let Some(unix) = input.clock.dated_unix(tick, row.get(2)?) else {
            continue;
        };
        let ms = (unix * 1000.).round() as i64;
        if ms <= 0 {
            continue;
        }
        latest = latest.max(ms);
        if ms < latest - 10 * DAY {
            continue;
        }
        packets.push(row.get(0)?, tick, ms, row.get_ref(3)?.as_blob()?);
    }
    let start = ((latest + offset * 60000).div_euclid(DAY) - 9) * DAY - offset * 60000;
    let gait: Vec<_> = packets
        .gait()
        .into_iter()
        .filter(|(ms, _)| *ms >= start)
        .collect();
    let motion: Vec<_> = packets.motion.range(start - 30000..).collect();
    ensure!(!gait.is_empty() && !motion.is_empty());
    let lo = (gait[0].0 - 30000).div_euclid(60000);
    let hi = gait.last().unwrap().0.div_euclid(60000);
    let output =
        crate::cardio::run_worker("--oura-step-worker", &json!({"gait":gait,"motion":motion}))?;
    let rows: Vec<(i64, f64)> = serde_json::from_slice(&output)?;
    let mut result = totals(&rows, lo, hi, offset)?;
    result.retain(|m, _| *m >= start.div_euclid(60000));
    Ok(result)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn halves_must_match_counter_and_boot() {
        let mut p = Packets::default();
        p.push(126, 100, 2000, &[0; 14]);
        p.push(127, 101, 5000, &[0; 14]);
        p.push(127, 102, 2100, &[0; 14]);
        p.push(127, 101, 2100, &[0; 13]);
        assert!(p.gait().is_empty());
        p.push(127, 101, 2100, &[0; 14]);
        assert_eq!(p.gait().len(), 1);
        p.push(71, 100, 2000, &[33, 1, 2, 255, 130, 3]);
        assert_eq!(p.motion[&2000], [1, 1, 8, 16, -8, 1, 2, 3]);
    }
    #[test]
    fn carry_stops_at_local_midnight_and_bad_results_fail_closed() {
        let a = totals(&[(1378, 0.4), (1379, 0.4), (1380, 0.6)], 1378, 1380, 60).unwrap();
        assert_eq!(a.values().copied().collect::<Vec<_>>(), [0, 1, 1]);
        for bad in [f64::NAN, -1., 400.] {
            assert!(totals(&[(1, bad)], 0, 2, 0).is_err());
        }
        assert!(totals(&[(1, 0.), (1, 2.)], 0, 2, 0).is_err());
        assert!(totals(&[(3, 1.)], 0, 2, 0).is_err());
    }
}
