# Oura for Sailfish OS

A native Sailfish OS app for [Oura Ring](https://ouraring.com/): cloud-free BLE sync and a local health dashboard.

- **No cloud, no account.** The ring talks directly to your phone over Bluetooth LE. The app stores ring data locally and only shares summaries when you choose to.
- **Local dashboard.** Sleep score and stages, HRV, resting heart rate, skin temperature, SpO2, sleep debt, symptom radar, activity, and hourly heart rate.
- **Daily step goal.** Set your target under **Settings → Daily step goal**. The default is 10,000 steps. The progress ring on Overview, Activity History and the Activity cover shows the recorded count, your current goal and steps remaining.
- **Interactive cover.** Use Previous and Next to browse sleep, vitals, activity and heart rate. The cover skips pages without data. Turn off **Settings → Home screen cover → Rotate automatically** for manual navigation. Automatic mode changes pages every 15 seconds while the cover is active. Sync appears when a paired ring is ready.
- **[Routes integration](#routes-integration).** View workouts recorded in Routes and share daily ring summaries on the same phone.
- **Demo mode.** Explore the UI with bundled synthetic data before pairing a ring.
- **Reuses [open_oura](https://github.com/Th0rgal/open_oura) and [open_health](https://github.com/Th0rgal/open_health).** Protocol, sync, storage, and metrics come from those MIT-licensed Rust projects, compiled into a small helper binary.

Built for Sailfish OS 5.2 (aarch64) with Silica / Qt 5.6.

[Download the latest aarch64 RPM from GitHub Releases](https://github.com/miskahm/harbour-oura/releases/latest).

## Screenshots

![Overview page with demo data](screenshots/overview-dark.png)

<p>
  <img src="screenshots/overview-details.png" width="240" alt="Overview vitals and symptom radar">
  <img src="screenshots/history-sleep.png" width="240" alt="History: sleep stages and signals">
  <img src="screenshots/history-activity.png" width="240" alt="History: activity">
</p>
<p>
  <img src="screenshots/history-sleep-details.png" width="240" alt="History: sleep metrics and hourly heart rate">
  <img src="screenshots/ring.png" width="240" alt="Ring pairing and live heart rate">
  <img src="screenshots/settings.png" width="240" alt="Settings">
</p>

## How it works

```
Silica QML UI  ──>  OuraController (C++)  ──JSON CLI──>  oura-sailfish-helper (Rust)
                                                         ├─ oura-link  (BLE via BlueZ D-Bus)
                                                         ├─ oura-store (SQLite)
                                                         └─ oura-summary (metrics)
```

The UI never blocks: every operation is an async `QProcess` call returning a JSON envelope. The app launches its own executable with `--oura-helper` to run the linked Rust backend in a child process. Ring data lives in `~/.local/share/harbour-oura/harbour-oura/` (`oura.db`, `oura.key`, `settings.json`, `debug.log`).

## Pairing a ring

1. If the ring is linked to the official Oura app, factory-reset it (remove it from the app) first. Pairing erases ring data and the ring can only be paired with one host.
2. Open **Ring**, tap **Scan**, select your ring, and confirm. The app authenticates and stores a 16-byte auth key in `oura.key` (mode 0600).
3. Alternatively, import an existing 32-hex-character auth key under **Ring → Auth key**.
4. Tap **Sync now**. Data is drained from the ring and committed to `oura.db`.

> SailJail asks for Bluetooth to communicate with your ring and Documents for optional Routes sharing. The helper ships a patched [bluez-async 0.8.2](backend/third_party/bluez-async/VENDORED.md) that no longer forces `Adapter.Powered = true` (Sailfish's sandbox blocks the privileged radio operation); scanning with Bluetooth already enabled works inside the jail (verified on a Sailfish OS 5.2 device). Version 0.3.1 links the Rust backend into one executable and includes the D-Bus client from libdbus-sys 0.2.7. See [D-Bus notices](src/DBUS-COPYING).

## Routes integration

Install [Routes for Sailfish OS](https://github.com/miskahm/harbour-routes/releases/latest) and Oura 0.3.0 or later on the same phone. Allow Documents access in both apps. Sharing is manual.

1. In Routes, choose **Oura → Share workouts**. Open **Routes** at the bottom of the Oura dashboard to see the sport, date, start time, duration and distance. Workouts stay separate from ring totals.
2. In Oura, sync your ring and choose **Routes → Share ring data**. In Routes, open **Oura** to see available steps, active calories and sleep scores. Demo data cannot be shared.

<img src="screenshots/routes.png" width="260" alt="Workouts shared from Routes using synthetic data">

Both apps read manual snapshots in `Documents/Routes/`. **Refresh** reloads `workouts-v1.json`. Sharing replaces `oura-v1.json`, and **Remove my file** deletes that ring snapshot. Other apps with Documents permission can read these files. The exchange excludes raw GPS coordinates, ring keys and raw events. Share again after changes.

## Development

### Layout

- `backend/` — Rust workspace: `helper` (CLI binary) plus vendored `open_oura` / `open_health` crates under `backend/third_party/`.
- `qml/` — Silica UI (`pages/`, `cover/`, `components/`, `fixtures/` embedded via qrc).
- `src/` — C++ `OuraController` and `main.cpp`.
- `rpm/`, `CMakeLists.txt`, `harbour-oura.desktop` — packaging.
- `build-helper.sh` — cross-builds the helper in the `sfbuild` podman container and writes `prebuilt/liboura_sailfish_helper.a`.
- `PLAN.md` — architecture and CLI/controller/UI contracts.

### Build the helper

```sh
./build-helper.sh            # cross-build aarch64 in sfbuild -> prebuilt/liboura_sailfish_helper.a
./build-helper.sh --host     # host build for quick CLI testing
```

The cross build expects the Sailfish SDK (`sfbuild` container) to have Rust 1.101.0 (`rustup` in `/home/mersdk/.cargo`). `backend/helper/examples/seed_demo.rs` regenerates the demo fixtures:

```sh
cd backend
cargo run -q -p oura-sailfish-helper --example seed_demo -- /tmp/oura-demo/oura.db ../qml/fixtures
```

### Build the RPM

Run `./build.sh` from the repository root. It starts the configured SDK container, rebuilds the Rust archive with Cargo’s locked mode, stages just the packaging inputs and invokes mb2. The aarch64 RPM is written to `dist/`. The Rust archive is generated locally and excluded from Git.

Run `tests/smoke.sh` on the host. After installation, run `tests/phone-backend.sh root@phone` to exercise the packaged CLI with a temporary synthetic database. The test uses an Ed25519 SSH key and leaves the ring database untouched.

### Install on device

```sh
scp dist/harbour-oura-*.aarch64.rpm root@<phone>:/tmp/
ssh root@<phone> "rpm -Uvh /tmp/harbour-oura-*.aarch64.rpm"
```

## Helper CLI (summary)

Every command prints `{"ok":true,"data":...}` or `{"ok":false,"error":{"code","message"}}` (except `live-hr`, which streams NDJSON). Commands: `version`, `scan`, `info`, `pair`, `sync`, `summary`, `hourly-hr`, `live-hr`. See `PLAN.md` for the full contract.

## QA harness & Sailfish gotchas

Run the device harnesses against a temporary copy of `/usr/share/harbour-oura/qml`. Bind the copy over that directory in a private mount namespace and set `XDG_DATA_HOME` to an isolated directory owned by the app user. The RPM excludes `qa/` and `tests/`.

- For layout checks, copy `qa/qa-main.qml` to the temporary `harbour-oura.qml` and `qa/QaPage.qml` to its `pages/` folder. Check the log for errors and `QA SUMMARY`. Expect zero overflows, truncated buttons and bad texts, with four cover checks in demo mode and one with empty data.
- For rotation checks, use `qa/cover-main.qml` as the temporary `harbour-oura.qml`. Set `demoMode` to true in the isolated settings and run once for each value of `rotateCover`. Leave the minimized cover visible for 17 seconds and check for `QA COVER_MODE` ending in `PASS`. The test exercises both directions programmatically. Check physical button taps separately.
- Load `tests/CoverStates.qml` in a Sailfish QML runner to check partial readings, wraparound and sync availability without a ring. Expect `CoverStates failures=0`.

Two Qt 5.6 / Silica behaviours this harness exists to catch:

1. **A sized `Loader` resizes its loaded item to the loader's own size**, clobbering any `width: parent…` binding on the item. Dialog content therefore lives in a `Loader` with `anchors.left/right` + `anchors.leftMargin/rightMargin: Theme.horizontalPageMargin`, and the inner `Column` has **no** width binding (the Loader sizes it). A full-width `anchors.fill` Loader pushes content 46 px past the right screen edge. See the `pairDlg` / `forgetDlg` comments in `qml/pages/`.
2. **Headless testing has no frame callbacks, so `XAnimator` never progresses** and animated page/dialog transitions stick forever (`PropertyAnimation` is fine). On a real device this does not happen. The QA harness works around it by opening dialogs with `open(false, PageStackAction.Immediate)` and popping pages with `PageStackAction.Immediate`, and it checks `status` (not `visible`) because animated-loader artifacts report `visible=false` for active pages.

Also note: Silica's `PanelBackground` uses `rotation: 180` (`Dock.Top`), so geometry audits must map all four corners and take min/max — `mapToItem(root, 0, 0)` on a rotated item returns the visual right edge, not the left.

## Privacy & data

- Oura has no cloud sync. Optional Routes sharing writes plaintext summaries to Documents, where other apps with access can read them. Your ring key stays private.
- `oura.db` stores raw decoded events plus local metrics; `oura.key` is owner-only.
- **Forget ring** in Settings removes the key and ring address; the database is kept until you delete it.
- Demo data is synthetic and embedded in the app.

## Licenses

MIT. Vendored `open_oura` and `open_health` crates are MIT; see `backend/third_party/*/LICENSE`. The vendored, patched `bluez-async` 0.8.2 is MIT OR Apache-2.0 (Andrew Walbran, David Laban); see `backend/third_party/bluez-async/VENDORED.md`.
