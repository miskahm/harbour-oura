//! Command implementations.
//!
//! The BLE commands follow the upstream `open_oura` CLI semantics
//! (`cmd_scan`/`cmd_info`/`cmd_pair`/`cmd_sync`/`cmd_live_hr`); the offline
//! commands call `oura-summary` directly. Every command returns either a JSON
//! `data` value (envelope-printed by `main`) or, for `live-hr`, writes NDJSON
//! lines itself — runtime failures there become `{"type":"error",...}` lines,
//! never an envelope on top of a partial stream.

use std::cell::{Cell, RefCell};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use serde_json::{json, Value};

use oura_link::ble::{self, BleTransport, Discovered};
use oura_link::OuraClient;
use oura_protocol::device::Battery;
use oura_protocol::events::RingEvent;
use oura_store::storage::Store;

use crate::cli::Command;
use crate::error::{chain_message, classify, Code, HelperError};
use crate::keys;

/// Dispatch every command except `live-hr` (which streams NDJSON and is
/// handled separately in `main`).
pub async fn run(cmd: Command) -> Result<Value, HelperError> {
    match cmd {
        Command::Version => Ok(version()),
        Command::Scan { timeout, name } => scan(timeout, &name).await,
        Command::Info {
            address,
            key_file,
            timeout,
        } => info(&address, &key_file, timeout).await,
        Command::Features { address, key_file, changes, timeout } =>
            features(&address, key_file, &changes, timeout).await,
        Command::Pair {
            address,
            key_file,
            timeout,
        } => pair(&address, &key_file, timeout).await,
        Command::Sync {
            address,
            key_file,
            db,
            timeout,
        } => sync(&address, &key_file, &db, timeout).await,
        Command::Summary { db, tz_offset } => summary(&db, tz_offset),
        Command::HourlyHr {
            db,
            tz_offset,
            days,
        } => hourly_hr(&db, tz_offset, days),
        Command::LiveHr { .. } => {
            Err(HelperError::new(Code::Unknown, "live-hr is handled as an NDJSON stream"))
        }
    }
}

/// `version` — fixed contract payload.
fn version() -> Value {
    json!({
        "name": env!("CARGO_PKG_NAME"),
        "version": env!("CARGO_PKG_VERSION"),
    })
}

/// Connect to the ring by address (name needle fixed to "Oura", per contract).
async fn connect_client(
    address: &str,
    timeout: u64,
) -> std::result::Result<OuraClient<BleTransport>, HelperError> {
    let transport = BleTransport::connect("Oura", Some(address), Duration::from_secs(timeout))
        .await
        .map_err(|e| HelperError::from(e).prefixed("connecting to ring"))?;
    Ok(OuraClient::new(transport))
}

/// Write one NDJSON line to stdout and flush (one flush per line: the Sailfish
/// controller parses the stream incrementally and must never wait for exit).
pub fn ndjson_line(value: &Value) -> std::io::Result<()> {
    use std::io::Write;
    let mut out = std::io::stdout().lock();
    writeln!(out, "{value}")?;
    out.flush()
}

// ── scan ────────────────────────────────────────────────────────────────────

/// Build the `{"devices":[...]}` payload from discovered peripherals.
fn scan_devices(found: &[Discovered]) -> Value {
    json!({
        "devices": found.iter().map(|d| json!({
            "id": d.id,
            "name": d.name,
            "rssi": d.rssi,
        })).collect::<Vec<_>>(),
    })
}

async fn scan(timeout: u64, name: &str) -> Result<Value, HelperError> {
    // An empty scan is a success with `devices: []`.
    let found = ble::scan(name, Duration::from_secs(timeout))
        .await
        .map_err(|e| HelperError::from(e).prefixed("scanning for rings"))?;
    Ok(scan_devices(&found))
}

// ── info ────────────────────────────────────────────────────────────────────

async fn info(
    address: &str,
    key_file: &Option<PathBuf>,
    timeout: u64,
) -> Result<Value, HelperError> {
    let client = connect_client(address, timeout).await?;
    let result = async {
        // Firmware and serial are fatal (PLAN.md contract); the rest is best
        // effort (null / []).
        let dev = client.firmware().await.context("reading firmware")?;
        let serial = client.serial().await.context("reading serial")?;
        let hardware_id = client.hardware_id().await.ok();
        let capabilities = client.capabilities().await.unwrap_or_default();

        let mut authenticated = false;
        let mut auth_error: Option<String> = None;
        let mut battery: Option<Battery> = None;
        if let Some(key) = keys::load_key(key_file)? {
            match client.authenticate(&key).await {
                Ok(_) => {
                    authenticated = true;
                    battery = client.battery().await.ok();
                }
                Err(e) => auth_error = Some(e.to_string()),
            }
        }

        let mut modes = serde_json::Map::new();
        if authenticated {
            for feature in client.capture_features().await {
                modes.insert(feature.name.to_string(), json!(feature.mode));
            }
        }
        Ok(json!({
            "capture_modes": modes,
            "firmware": dev.firmware_version,
            "api_version": dev.api_version,
            "bt_stack_version": dev.bt_stack_version,
            "bootloader_version": dev.bootloader_version,
            "mac": dev.mac,
            "serial": serial,
            "hardware_id": hardware_id,
            "capabilities": capabilities,
            "authenticated": authenticated,
            "auth_error": auth_error,
            "battery_percent": battery.as_ref().map(|b| b.percent),
            "charging_progress": battery.as_ref().map(|b| b.charging_progress),
            "charging_recommended": battery.as_ref().map(|b| b.charging_recommended),
        }))
    }
    .await;
    // Always disconnect, on every path.
    let _ = client.transport().disconnect().await;
    result.map_err(|e| classify(e, Code::BleError))
}

/// No writes unless the caller supplied an explicit, validated change set.
async fn features(
    address: &str,
    key_file: PathBuf,
    changes: &[(u8, u8)],
    timeout: u64,
) -> Result<Value, HelperError> {
    let key = keys::load_key(&Some(key_file))?
        .ok_or_else(|| HelperError::new(Code::AuthError, "Pair your ring first"))?;
    let client = connect_client(address, timeout).await?;
    let result: Result<Value> = async {
        client.authenticate(&key).await.context("authenticating")?;
        let features = client.set_capture_modes(changes).await?;
        anyhow::ensure!(features.iter().any(|f| f.mode.is_some()), "No feature replies. Check your connection and retry.");
        let modes: serde_json::Map<String, Value> = features.into_iter()
            .map(|f| (f.id.to_string(), json!(f.mode))).collect();
        Ok(json!({ "modes": modes }))
    }.await;
    let _ = client.transport().disconnect().await;
    result.map_err(|e| classify(e, Code::BleError))
}

// ── pair ────────────────────────────────────────────────────────────────────

// Do this only for an explicitly confirmed pair, never for a background read.
// A reset ring can resolve all GATT services but stall subscribing until bonded.
#[cfg(target_os = "linux")]
fn ensure_bond(address: &str) -> Result<(), HelperError> {
    use dbus::blocking::{Connection, stdintf::org_freedesktop_dbus::Properties};
    let missing = || HelperError::new(Code::DeviceNotFound,
        "This ring address is no longer available. Scan again and select the ring.");
    let Some((adapter, device)) = address.split_once("/dev_") else {
        return Err(missing());
    };
    let index = adapter.strip_prefix("hci").ok_or_else(missing)?;
    if index.is_empty() || !index.bytes().all(|c| c.is_ascii_digit())
        || device.split('_').count() != 6
        || !device.split('_').all(|part| part.len() == 2 && part.bytes().all(|c| c.is_ascii_hexdigit()))
    {
        return Err(missing());
    }
    let bus = Connection::new_system().map_err(|_| HelperError::new(Code::BleError,
        "Cannot reach Bluetooth. Check Sailfish Bluetooth settings."))?;
    let path = format!("/org/bluez/{address}");
    let iface = "org.bluez.Device1";
    let device = bus.with_proxy("org.bluez", &path, Duration::from_secs(3));
    let uuids: Vec<String> = device.get(iface, "UUIDs").map_err(|_| missing())?;
    if !uuids.iter().any(|u| u.eq_ignore_ascii_case(&oura_protocol::protocol::OURA_SERVICE.to_string())) {
        return Err(missing());
    }
    let paired: bool = device.get(iface, "Paired").map_err(|_| missing())?;
    if !paired {
        let pairing = bus.with_proxy("org.bluez", &path, Duration::from_secs(60));
        let result: Result<(), dbus::Error> = pairing.method_call(iface, "Pair", ());
        if result.is_err() && !device.get::<bool>(iface, "Paired").unwrap_or(false) {
            return Err(HelperError::new(Code::BleError,
                "Bluetooth pairing did not finish. Pair the ring in Sailfish Settings → Bluetooth, then scan again here."));
        }
    }
    Ok(())
}

async fn pair(address: &str, key_file: &Path, timeout: u64) -> Result<Value, HelperError> {
    #[cfg(target_os = "linux")]
    ensure_bond(address)?;
    let client = connect_client(address, timeout).await?;
    let result = async {
        let serial = client.serial().await.unwrap_or_else(|_| "unknown".to_string());

        // Reuse an existing key file if present; otherwise mint a fresh key.
        let key = if key_file.exists() {
            keys::load_key(&Some(key_file.to_path_buf()))?
                .ok_or_else(|| HelperError::new(Code::IoError, format!("key file {} vanished", key_file.display())))?
        } else {
            // Persist before installing. Never truncate a previously paired key.
            let key = keys::generate_key()?;
            keys::save_key(key_file, &key)?;
            key
        };

        client
            .set_auth_key(&key)
            .await
            .map_err(|e| {
                HelperError::from(e).prefixed(
                    "set_auth_key failed (is the ring factory-reset / removed from the app?)",
                )
            })?;
        client
            .authenticate(&key)
            .await
            .map_err(|e| HelperError::from(e).prefixed("verifying auth"))?;

        // Best effort, like upstream: a failed battery read is not a pair failure.
        let battery = client.battery().await.ok();

        Ok(json!({
            "serial": serial,
            "key_file": key_file.display().to_string(),
            "battery_percent": battery.map(|b| b.percent),
            "authenticated": true,
        }))
    }
    .await;
    let _ = client.transport().disconnect().await;
    result
}

// ── sync ────────────────────────────────────────────────────────────────────

fn unix_now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

/// The `(ring_timestamp, unix_time)` pair of a phone anchor: the newest drained
/// ring timestamp (the cursor minus one) with the host clock. `None` when the
/// sync drained no event, because then no new ring time was observed.
fn phone_anchor(events_synced: u32, next_cursor: u32, now: u64) -> Option<(u32, u32)> {
    if events_synced == 0 || next_cursor == 0 || now == 0 {
        return None;
    }
    Some((next_cursor - 1, u32::try_from(now).ok()?))
}

/// Insert the phone anchor of a finished sync into `phone_anchors` (not
/// `events`: the ring never sent it). The insert ignores a duplicate
/// `(serial, ring_timestamp, unix_time)`, so repeating it is harmless.
fn record_phone_anchor(
    store: &Store,
    serial: &str,
    events_synced: u32,
    next_cursor: u32,
    now: u64,
) -> Result<Option<(u32, u32)>> {
    let Some((ring_ts, unix)) = phone_anchor(events_synced, next_cursor, now) else {
        return Ok(None);
    };
    Ok(store
        .insert_phone_anchor(serial, ring_ts, unix)?
        .then_some((ring_ts, unix)))
}

async fn sync(
    address: &str,
    key_file: &Path,
    db: &Path,
    timeout: u64,
) -> Result<Value, HelperError> {
    // History events are auth-gated: a missing/invalid key file is fatal here
    // (unlike info/live-hr, where "no key" just skips auth).
    let key = keys::load_key(&Some(key_file.to_path_buf()))?
        .ok_or_else(|| {
            HelperError::new(
                Code::BadArgs,
                format!(
                    "sync requires an auth key file (history events are auth-gated): {}",
                    key_file.display()
                ),
            )
        })?;

    let client = connect_client(address, timeout).await?;
    let result = async {
        client.authenticate(&key).await.context("authenticating")?;
        client
            .setup_app_stream()
            .await
            .context("running app-style stream setup")?;

        // Same order as the iOS app: the official-app counter form, then the
        // older unix+timezone form. The anchor event this writes is what dates
        // the history; a failure is worth a warning, not a failed sync.
        if let Err(e) = client.sync_time_app().await {
            tracing::debug!("app-style time sync failed ({e}); trying the legacy form");
            if let Err(e) = client.sync_time().await {
                eprintln!(
                    "warning: could not align the ring clock ({e}); recent nights may stay undated"
                );
            }
        }
        // Like the iOS app: ask the ring to postprocess its sleep before the
        // drain, so a finished night's bedtime_period lands in this sync
        // instead of the next one. Fire-and-forget: a refusal is not a sync
        // failure.
        let _ = client.check_sleep_analysis(false).await;

        let serial = client.serial().await.unwrap_or_else(|_| "unknown".to_string());
        let info = client.firmware().await.ok();

        let store = Store::open(db)?;
        store.upsert_device(&serial, None, info.as_ref())?;

        let cursor = store.cursor(&serial)?;
        tracing::info!("syncing events");

        let inserted = Cell::new(0u32);
        // Capture any DB error so a failure surfaces loudly instead of being
        // swallowed — and so the cursor is never advanced past events we failed
        // to store (which would drop them permanently on the next sync).
        let db_err: RefCell<Option<anyhow::Error>> = RefCell::new(None);
        // Track whether any batch cursor was actually persisted, so the error
        // message is accurate even when earlier batches already advanced it.
        let cursor_advanced = Cell::new(false);
        // Events are buffered per batch and committed with the cursor in ONE
        // transaction (row-by-row autocommit under WAL + synchronous=FULL costs
        // an fsync per event on slow storage).
        let pending: RefCell<Vec<RingEvent>> = RefCell::new(Vec::new());

        let outcome = client
            .drain_events(
                cursor,
                |ev| {
                    pending.borrow_mut().push(ev.clone());
                    true
                },
                |p| {
                    let events = std::mem::take(&mut *pending.borrow_mut());
                    match store.commit_batch(&serial, &events, p.next_cursor) {
                        Ok(n) => {
                            inserted.set(inserted.get() + n);
                            cursor_advanced.set(true);
                        }
                        Err(e) => {
                            *db_err.borrow_mut() = Some(anyhow::Error::new(e));
                            return false;
                        }
                    }
                    tracing::debug!(
                        events_synced = p.events_synced,
                        bytes_left = p.bytes_left,
                        batch = events.len(),
                        "batch committed"
                    );
                    true
                },
            )
            .await;

        if let Some(e) = db_err.into_inner() {
            let ctx = if cursor_advanced.get() {
                "storing event during sync (cursor advanced through earlier batches)"
            } else {
                "storing event during sync (cursor not advanced)"
            };
            return Err(e.context(ctx));
        }
        let outcome = outcome?;

        store.set_cursor(&serial, outcome.next_cursor)?;
        tracing::info!("sync done");

        // Pair the newest drained ring timestamp with the host clock, so a later
        // reader has a wall-clock point on this side of a ring clock reset. A
        // failure costs only that point and never fails the sync.
        match record_phone_anchor(
            &store,
            &serial,
            outcome.events_synced,
            outcome.next_cursor,
            unix_now(),
        ) {
            Ok(_) => {}
            Err(e) => eprintln!("warning: phone anchor not saved ({e})"),
        }

        // Use the authenticated connection before disconnecting. A missing
        // battery response must not invalidate an already committed sync.
        let battery = client.battery().await.ok();
        Ok(json!({
            "serial": serial,
            "battery_percent": battery.map(|b| b.percent),
            "events_received": outcome.events_synced,
            "events_inserted": inserted.get(),
            "next_cursor": outcome.next_cursor,
        }))
    }
    .await;
    let _ = client.transport().disconnect().await;
    result.map_err(|e| classify(e, Code::BleError))
}

// ── offline summary / hourly HR ─────────────────────────────────────────────

fn summary(db: &Path, tz_offset: f64) -> Result<Value, HelperError> {
    oura_summary::build_summary(db, tz_offset, &crate::cardio::Runner::load(db))
        .map(|mut summary| {
            // Personal fields stay in private settings, outside the dashboard cache.
            if let Some(obj) = summary.as_object_mut() {
                obj.remove("profile");
            }
            summary
        })
        .map_err(|e| HelperError::new(Code::SummaryFailed, chain_message(&e)))
}

fn hourly_hr(db: &Path, tz_offset: f64, days: u32) -> Result<Value, HelperError> {
    oura_summary::hourly_hr::hourly_hr(db, tz_offset, days)
        .map_err(|e| HelperError::new(Code::SummaryFailed, chain_message(&e)))
}

// ── live HR (NDJSON) ────────────────────────────────────────────────────────

/// Stream live heart rate as NDJSON on stdout. Returns `Err` for anything that
/// must surface as a `{"type":"error",...}` line (the caller never prints an
/// envelope for this command).
pub async fn live_hr(
    address: &str,
    key_file: &Option<PathBuf>,
    db: &Option<PathBuf>,
    seconds: u64,
    timeout: u64,
    workout: bool,
) -> Result<(), HelperError> {
    let client = connect_client(address, timeout).await?;
    let result: Result<()> = async {
        // Auth when a key is available; a bad key is an error (the caller
        // emits the NDJSON error line), a missing key file just skips auth.
        if let Some(key) = keys::load_key(key_file)? {
            client.authenticate(&key).await.context("authenticating")?;
        }
        let serial = client.serial().await.unwrap_or_else(|_| "unknown".to_string());

        // Best-effort persistence: warn (stderr) rather than fail the command,
        // but not pretend it succeeded.
        let store = match db {
            Some(p) => match Store::open(p) {
                Ok(s) => Some(s),
                Err(e) => {
                    eprintln!(
                        "warning: live readings won't be saved — can't open {}: {e}",
                        p.display()
                    );
                    None
                }
            },
            None => None,
        };

        ndjson_line(&json!({ "type": "started", "serial": serial }))
            .map_err(HelperError::from)?;

        #[cfg(unix)]
        let mut terminate = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())?;
        let stop = async {
            #[cfg(unix)]
            terminate.recv().await;
            #[cfg(not(unix))]
            std::future::pending::<()>().await;
        };
        let kind = if workout { "heart_rate_workout" } else { "heart_rate_live" };
        let mut count = 0u32;
        client
            .live_heart_rate_until(Duration::from_secs(seconds), false, |s| {
                count += 1;
                // Best effort: a dead stdout pipe must not panic the stream.
                let _ = ndjson_line(&json!({
                    "type": "sample",
                    "bpm": s.bpm,
                    "ibi_ms": s.ibi_ms,
                }));
                if let Some(store) = &store {
                    if workout && count == 1 {
                        let _ = store.insert_reading(&serial, "workout_start", 1.0, "stream");
                    }
                    let _ = store.insert_reading(&serial, kind, s.bpm as f64, "bpm");
                }
            }, stop)
            .await?;

        ndjson_line(&json!({ "type": "done", "samples": count }))
            .map_err(HelperError::from)?;
        Ok(())
    }
    .await;
    let _ = client.transport().disconnect().await;
    result.map_err(|e| classify(e, Code::BleError))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn version_payload_matches_contract() {
        assert_eq!(
            version(),
            json!({ "name": "oura-sailfish-helper", "version": "0.1.0" })
        );
    }

    #[test]
    fn scan_payload_is_devices_array() {
        let found = vec![
            Discovered {
                id: "AA:BB".into(),
                name: "Oura Ring 4".into(),
                rssi: -55,
            },
            Discovered {
                id: "CC:DD".into(),
                name: "(unnamed)".into(),
                rssi: -80,
            },
        ];
        assert_eq!(
            scan_devices(&found),
            json!({ "devices": [
                { "id": "AA:BB", "name": "Oura Ring 4", "rssi": -55 },
                { "id": "CC:DD", "name": "(unnamed)", "rssi": -80 },
            ]})
        );
        // Empty scan is still a well-formed success payload.
        assert_eq!(scan_devices(&[]), json!({ "devices": [] }));
    }

    #[test]
    fn phone_anchor_needs_newly_drained_events() {
        assert_eq!(phone_anchor(0, 500, 1_789_056_420), None);
        assert_eq!(phone_anchor(3, 0, 1_789_056_420), None);
        assert_eq!(phone_anchor(3, 705_001, 0), None);
        assert_eq!(
            phone_anchor(3, 705_001, 1_789_056_420),
            Some((705_000, 1_789_056_420))
        );
        assert_eq!(phone_anchor(3, 705_001, u64::MAX), None);
    }

    #[test]
    fn sync_records_one_anchor_and_repeats_are_harmless() {
        let store = Store::open_in_memory().unwrap();
        assert_eq!(
            record_phone_anchor(&store, "S1", 0, 500, 1_789_056_420).unwrap(),
            None
        );
        assert!(store.decoded_events().unwrap().is_empty());

        let added = record_phone_anchor(&store, "S1", 3, 705_001, 1_789_056_420).unwrap();
        assert_eq!(added, Some((705_000, 1_789_056_420)));
        // the same pair again (a resumed run) adds nothing
        assert_eq!(
            record_phone_anchor(&store, "S1", 3, 705_001, 1_789_056_420).unwrap(),
            None
        );
        // a later sync adds a second point; the first stays
        assert!(record_phone_anchor(&store, "S1", 1, 705_050, 1_789_056_500)
            .unwrap()
            .is_some());

        assert_eq!(store.event_totals().unwrap(), (0, 0));
        let stream = store.decoded_events().unwrap();
        assert_eq!(stream.len(), 2);
        assert_eq!((stream[0].0, stream[0].1), (705_000, 0x42));
        assert!(
            stream[0].2.contains("\"unix_time\":1789056420"),
            "{}",
            stream[0].2
        );
        assert!(stream[0].2.contains("\"source\":\"phone\""), "{}", stream[0].2);
    }

    #[test]
    fn summary_on_missing_db_is_summary_failed() {
        let missing = std::env::temp_dir().join("oura_helper_definitely_not_a_db.db");
        let _ = std::fs::remove_file(&missing);
        let e = summary(&missing, 0.0).expect_err("summary must fail");
        assert_eq!(e.code, Code::SummaryFailed);
        assert!(!e.message.is_empty());
    }
}
