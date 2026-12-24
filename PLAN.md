# Oura for Sailfish OS — Implementation Plan

## Goal

A native Sailfish OS / Silica app (`harbour-oura`) that reads an Oura Ring directly
over Bluetooth LE and shows a local health dashboard. No Oura cloud account, no
telemetry, no network calls beyond the local OS Bluetooth stack.

Upstream code is reused under its MIT licence:

- [`Th0rgal/open_oura`](https://github.com/Th0rgal/open_oura) — BLE protocol, auth,
  event decoding, SQLite store (`ef5d6c3ac1b22e320a096dcfe4480fc10907ef6f`).
- [`Th0rgal/open_health`](https://github.com/Th0rgal/open_health) — dashboard summary
  computation (`build_summary`, `hourly_hr`, model-free `NoModelRunner`).

Target: Sailfish OS 5.2, Qt 5.6 / QML 2.6, `aarch64`, built with the
`coderus/sailfishos-platform-sdk` container and `mb2`.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│ harbour-oura (Sailfish app, Qt 5.6 / Silica / C++14)         │
│                                                             │
│  QML pages ──► OuraController (Q_PROPERTY + Q_INVOKABLE)     │
│                  │ QProcess (JSON CLI)                      │
│                  ▼                                           │
│  /usr/libexec/harbour-oura/oura-sailfish-helper (Rust)       │
│    ├─ oura-link / oura-protocol / oura-store (open_oura)     │
│    └─ oura-summary (open_health)                             │
└─────────────────────────────────────────────────────────────┘
```

Why a separate Rust helper: the ring protocol + decode + summary crates already
exist as Rust; reimplementing them in C++ would be slower and error-prone. The app
itself stays a small, conventional Sailfish Qt app. Trade-off: a second ELF under
`/usr/libexec`, which is acceptable for OpenRepos/Chum but not for the Harbour
store's single-ELF rule (documented in README).

### Repository layout

```
oura_sailfish/
├── PLAN.md, README.md, LICENSE
├── build-helper.sh             # cross-build Rust helper in sfbuild -> prebuilt/
├── scriptlets/                 # mb2 helper scripts (optional)
├── CMakeLists.txt
├── harbour-oura.desktop
├── rpm/harbour-oura.spec
├── icons/{86x86,108x108,128x128,172x172}/harbour-oura.png
├── src/
│   ├── main.cpp                # SailfishApp setup, context property "oura"
│   ├── ouracontroller.h/.cpp   # helper runner, JSON state, settings
│   └── ouraprocessor.*         # (optional) pure JSON/envelope parsing + tests
├── qml/
│   ├── harbour-oura.qml        # ApplicationWindow + PageStack
│   ├── cover/CoverPage.qml
│   ├── pages/OverviewPage.qml
│   ├── pages/HistoryPage.qml
│   ├── pages/RingPage.qml
│   ├── pages/SettingsPage.qml
│   ├── components/...          # small reusable Silica cards/rows
│   └── fixtures/               # demo summary + hourly HR JSON (compiled into qrc)
├── backend/
│   ├── Cargo.toml              # workspace (all vendored crates + helper)
│   ├── Cargo.lock
│   ├── third_party/open_oura/crates/{oura-protocol,oura-link,oura-analysis,oura-store}
│   ├── third_party/open_health/crates/oura-summary
│   └── helper/                 # bin: oura-sailfish-helper
├── prebuilt/oura-sailfish-helper  # aarch64 binary produced by build-helper.sh
├── tests/                      # host-side tests / sample tools
└── dist/                       # built RPMs
```

## Helper CLI contract (`oura-sailfish-helper`)

All commands print **exactly one JSON object on stdout** and log diagnostics to
stderr, except `live-hr` which prints newline-delimited JSON events.

Envelope:

```json
{"ok": true, "data": { ... }}
{"ok": false, "error": {"code": "ble_error", "message": "human readable"}}
```

Exit status: 0 when `ok == true`, 1 when `ok == false`. Error codes are stable
strings (`bad_args`, `ble_error`, `auth_error`, `device_not_found`, `timeout`,
`summary_failed`, `db_error`, `io_error`, `unknown`), with `message` carrying the
actionable detail.

Commands (all accept `--timeout <seconds>` where BLE scan/connect is involved):

| Command | Arguments | `data` on success |
|---|---|---|
| `scan` | `--timeout N` (default 12), `--name NEEDLE` (default `Oura`) | `{"devices":[{"id","name","rssi"}]}` |
| `info` | `--address ID`, `--key-file PATH` (optional), `--timeout N` | device metadata, `authenticated`, `auth_error`, battery fields |
| `pair` | `--address ID`, `--key-file PATH`, `--timeout N` | `{"serial","key_file","battery_percent","authenticated"}` |
| `sync` | `--address ID`, `--key-file PATH`, `--db PATH`, `--timeout N` | `{"serial","events_received","events_inserted","next_cursor"}` |
| `summary` | `--db PATH`, `--tz-offset HOURS` (float, default 0) | the `build_summary` JSON object |
| `hourly-hr` | `--db PATH`, `--tz-offset HOURS`, `--days N` (default 7, 0=all) | the `hourly_hr` JSON object |
| `live-hr` | `--address ID`, `--key-file PATH` (optional), `--db PATH` (optional), `--seconds N`, `--timeout N` | NDJSON stream, see below |
| `version` | — | `{"name":"oura-sailfish-helper","version":"0.1.0"}` |

`live-hr` stream lines:

```json
{"type":"started","serial":"..."}
{"type":"sample","bpm":72,"ibi_ms":833}
{"type":"done","samples":12}
{"type":"error","code":"ble_error","message":"..."}
```

Notes:

- `info`: read `firmware()`, `serial()`, `hardware_id()`, `capabilities()`. If a key
  file is supplied and non-empty, attempt `authenticate()` and `battery()`; include
  `"authenticated": true/false`, `"auth_error": "..."` on failure, and battery
  fields (`battery_percent`, `charging_progress`, `charging_recommended`) when read.
  Firmware/serial failures are fatal; hardware/capabilities/battery failures may be
  null.
- `pair`: follows upstream `cmd_pair`: connect (selected by address), read serial,
  reuse existing key file or generate 16 random bytes, save key file with mode 0600
  **before** installing, `set_auth_key`, `authenticate`, read battery, disconnect.
  Always disconnect on all paths.
- `sync`: follows upstream `cmd_sync`: auth → `setup_app_stream` → best-effort
  `sync_time_app` (fallback `sync_time`) → best-effort `check_sleep_analysis(false)`
  → open `Store` → drain events with batch commit + cursor, phone anchor, disconnect.
  Must match upstream cursor/commit semantics. No `factory-reset` command.
- `summary`: `oura_summary::build_summary(Path::new(db), tz_hours, &NoModelRunner)`.
  If the DB has no decoded events, return `ok:false` with code `summary_failed` and
  message from the error.
- `live-hr`: auth if key available, stream HR for `seconds`, persist readings to DB
  if given (`heart_rate_live`), flush one NDJSON line per sample.
- Logging uses tracing to stderr only; stdout is reserved for JSON. Ensure one flush
  per line for NDJSON.

## Controller contract (`OuraController`, context property `oura`)

Data lives under `QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)`:

- `oura.db` — SQLite store
- `oura.key` — 16-byte hex auth key (0600)
- `settings.json` — `{"demoMode":false,"ringAddress":"","ringName":"","hourlyDays":7}`
- `debug.log`

Helper lookup order: `OURA_HELPER` env var → `applicationDirPath()/oura-sailfish-helper`
→ `/usr/libexec/harbour-oura/oura-sailfish-helper` → `oura-sailfish-helper` in PATH.

`main.cpp` creates the controller, sets it as context property `oura`, creates the
QQuickView via `SailfishApp::createView()`, sets `qml/harbour-oura.qml`, and calls
`oura.initialize()` after the root object is loaded.

Read-only `Q_PROPERTY`s (all with `NOTIFY <name>Changed`; no signal parameters):

| Property | Type | Meaning |
|---|---|---|
| `busy` | bool | a helper command is running |
| `busyText` | QString | e.g. `Scanning…`, `Syncing…` |
| `errorText` | QString | last error; cleared at start of each operation or via `clearError()` |
| `infoText` | QString | last success/status message |
| `summaryJson` | QString | compact JSON object (summary) or empty if none |
| `hourlyHrJson` | QString | compact JSON object or empty |
| `ringInfoJson` | QString | compact JSON object from `info`/`pair` or empty |
| `scanResultsJson` | QString | compact JSON from `scan`, e.g. `{"devices":[...]}` |
| `demoMode` | bool | persisted demo mode; demo uses bundled fixture summary |
| `hasKey` | bool | `oura.key` exists and is non-empty |
| `ringAddress` | QString | persisted selected ring address |
| `ringName` | QString | persisted selected ring name |
| `hourlyDays` | int | persisted history window (default 7) |
| `liveActive` | bool | live HR stream running |
| `liveBpm` | int | latest live BPM, 0 if none |
| `liveIbiMs` | int | latest live IBI ms, 0 if none |

`Q_INVOKABLE` methods:

- `initialize()` — load settings, refresh summary/hourly HR if DB exists or demo
  mode; if ring address exists, optionally refresh info asynchronously.
- `void refreshSummary()` — if `demoMode`, load bundled `:/fixtures/demo_summary.json`;
  else run helper `summary --db ... --tz-offset <current UTC offset hours>` and store
  result. Errors from empty/missing DB should set `summaryJson` empty and set
  `infoText` (not a scary error) when no DB exists; helper error sets `errorText` when
  the DB exists but summary failed.
- `void refreshHourlyHr()` — same for `hourly-hr` with `hourlyDays`; demo loads
  `:/fixtures/demo_hourly_hr.json`.
- `void scanRings()` — run helper `scan`; store `scanResultsJson`.
- `void pairRing(const QString &address, const QString &name)` — run helper `pair`
  using `oura.key`; persist address/name on success; store pair result in
  `ringInfoJson`; set `hasKey`. Errors display cleanly (factory-reset hint).
- `void refreshInfo()` — run helper `info` for saved address (with key if `hasKey`);
  store `ringInfoJson`.
- `void syncNow()` — requires address+key; run helper `sync`; on success set
  `infoText` with counts, then refresh summary, hourly HR, and info. Keep `busy`
  true across chained refreshes if practical; otherwise individual refreshes are
  fine. On error, set `errorText`.
- `bool saveAuthKey(const QString &hex)` — validate 32 hex chars (case-insensitive,
  trim whitespace), write `oura.key` mode 0600, update `hasKey`; returns false and
  sets `errorText` on invalid input. Does not talk to the ring.
- `void forgetRing()` — remove `oura.key`, clear address/name/ring info/scan/summary
  state (and DB? keep DB; just disconnect identity — document). Safer: keep DB,
  clear key + saved address + ring properties.
- `void startLiveHr(int seconds)` — requires address; run helper `live-hr` with key
  if present; parse NDJSON per line and update `liveBpm`/`liveIbiMs`; `liveActive`
  true until done/error. Stop any previous process first.
- `void stopLiveHr()` — terminate/kill helper, set `liveActive=false`.
- `void clearError()` — clear `errorText`.
- `void setDemoMode(bool enabled)` — persist, switch summary source; when enabling
  load demo fixtures, when disabling refresh from DB/clear.
- `void setHourlyDays(int days)` — clamp 1..90, persist, refresh hourly HR.

Time zone: pass current `QDateTime::currentDateTime().offsetFromUtc() / 3600.0`
formatted with up to 2 decimals. `summary`/`hourly-hr` are offline.

Chained helper call conventions: use `QProcess` asynchronously (`start()` + signals
`readyReadStandardOutput`, `finished`, `errorOccurred`); never block the UI thread.
Inspect exit status AND JSON `ok`; stderr can hold diagnostics and should be logged
to `debug.log`. Cap output capture reasonably.

## QML UI contract

Silica 1.0, QtQuick 2.6, **no QtQuick.Layouts**, no QQC2. Use `Flickable` +
`Column` for scrollable dynamic lists (avoid ScrollDecorator crash with Repeaters),
`Label`, `Button`/`TextButton`, `IconButton`, `ListItem`, `ValueButton`, `Dialog`
+ `DialogHeader`, `Separator`, `PageHeader`, `PullDownMenu` (on static pages only),
`coverBackground`/`CoverPage`.

Pages (PageStack):

1. **OverviewPage** — dashboard:
   - Header `Oura` with pulley: Sync now / Refresh / Settings (or navigation via
     `pageStack` root pages).
   - Show top status / digest, demo badge if demo mode.
   - Score card: latest night sleep score (if present), sleep duration, efficiency;
     show "—" or friendly "Need more data" when null. (There is no readiness score
     in summary; show digest + sleep score + sleep debt instead.)
   - Vitals grid/cards: latest HRV (ms), RHR (bpm), skin temp deviation (°C),
     latest HR (bpm), SpO2 mean from latest night. Show baseline/delta if available.
   - Sleep stages row/bar for latest night: deep/light/rem/wake percentages.
   - Activity today/recent: steps, active kcal, sleep debt state, VO2max.
   - Symptom Radar card if `symptoms.available`: status text, colour dot.
   - Error/busy/empty states: with no summary, explain "Pair your ring and sync"
     and provide buttons to Ring page / Settings (demo mode).
   - Pull-down Sync when not busy.
2. **HistoryPage** — nights list (from `summary.nights`, newest first), each night
   date, sleep score, in-bed duration, HRV/RHR, stage split. Tapping a night opens
   an inline detail or a separate detail page with sleep stage bar and series
   summary (keep simple; no complex chart needed, but a small stage timeline /
   HR series sparkline is a plus). Also hourly HR day view from `hourlyHrJson`:
   list of hour rows or bars with low–high BPM.
3. **RingPage** — ring connection:
   - Scan button → shows scan results (`devices`); tapping a device selects and
     pairs it (confirm dialog explaining factory-reset ring requirement), or pairs
     directly with clear hint.
   - Show saved ring address/name, battery/firmware/serial/model from `ringInfoJson`.
   - Sync now button (enabled when key+address), last sync info.
   - Live heart rate section: Start 30 s / Stop, big BPM + IBI while active.
   - Auth key import: paste 32-hex key field/sheet → `saveAuthKey`.
   - Help text: factory reset ring required for new pairing; existing ring key can
     be imported from rooted Android extraction.
   - Show errors/info status.
4. **SettingsPage**:
   - Demo mode switch (uses bundled synthetic data, no ring needed).
   - History window (7/14/30/90 days) calling `setHourlyDays`.
   - Forget ring (confirm; clears key/address, keeps DB) — `remorse` or Dialog.
   - Storage/privacy note + helper path/version/credits/licences.
5. **CoverPage**:
   - When summary available: sleep score/latest HRV/RHR or digest summary, plus
     status. When busy: "Syncing…" / "Scanning…". When no data: "No data — open app"
     or "Demo". Keep compact, theme sizes.

QML must work even if fields are missing/null: always guard with `|| {}`,
`!= null` checks, helper functions. No ES6 unsupported features beyond Qt 5.6
(avoid arrow functions, template literals, `let/const` maybe ok but use `var`/function
style for safety). No `.toInt()`.

Bundled fixtures (`qml/fixtures/demo_summary.json`, `demo_hourly_hr.json`) contain a
realistic model-free summary produced from a synthetic DB (or a faithful handcrafted
object with matching schema), with multiple nights, vitals, activity, symptoms, and
hourly HR bars. Qt resource `qml/fixtures/fixtures.qrc` maps `:/fixtures/...`.

## Packaging / build

- CMake minimum 3.1, C++14, Qt5 Core/Qml/Quick/Network + pkg-config sailfishapp,
  `AUTOMOC`, qrc for fixtures.
- Install main binary `harbour-oura` → `%{_bindir}`, QML → `%{_datadir}/harbour-oura/qml`,
  icons, desktop file, helper prebuilt → `/usr/libexec/harbour-oura/`.
- RPM spec modelled on harbour-ticker, plus `%files` for libexec helper.
  `Requires:` for BlueZ/DBus dependencies will be auto-detected; verify `ldd` on
  the built helper.
- `build-helper.sh`: copy backend to `/home/mersdk/oura-backend` in `sfbuild`, install
  Rust toolchain in container or host-cross compile, target
  `aarch64-unknown-linux-gnu` with linker `/opt/cross/bin/aarch64-meego-linux-gnu-gcc`
  and sysroot `/srv/mer/targets/SailfishOS-5.2.0.15-aarch64` (note sysroot layout
  and library path), build `--release`, strip, copy to `prebuilt/`.
- Device deploy/test recipes per `~/llm-wiki/concepts/sailfish-sdk-build.md`
  (`dist/*.rpm`, ssh to Jolla). Device `jolla2` (Sailfish OS
  5.2.0.23) is reachable and used for runtime verification; still no physical
  ring/auth key, so BLE pairing/sync/live-HR against real hardware remains
  untested (helper `scan` was verified in-jail; see Verification).

## Delegation plan

Main agent first writes plan, contract, vendor tree and demo fixture inputs.

Then parallel subagents using local Radiance Qwen
(`llama-swap/qwen4-35b-a3b` — gateway-routed to `radiance/qwen4-35b-a3b`):

- **Backend subagent** → `backend/`: vendor workspace, helper CLI implementation
  (all commands + tests), host build + unit tests. Must not modify `src/`, `qml/`,
  `CMakeLists.txt`, `rpm/`.
- **C++/build subagent** → `src/`, `CMakeLists.txt`, `harbour-oura.desktop`,
  `rpm/`: controller implementation matching contract, qrc, packaging metadata.
  Must not modify `backend/` or `qml/` other than CMake references.
- **QML subagent** → `qml/`: full Silica UI, pages, cover, components, demo fixture
  files (if fixture not already provided), following Qt 5.6/Silica traps.

Main agent integrates, verifies helper/tests, cross-builds helper, builds RPM with
mb2, reviews all subagent output, fixes gaps, and attempts device deploy only if
reachable.

## Verification

- `cargo test` for helper/vendored crates (host).
- Helper host smoke tests: `version`, `scan` (expects clean error/no adapter or
  devices), `summary` on seeded synthetic DB, `hourly-hr`, error envelope cases.
- C++ host syntax/compile if Qt5 dev available (else mb2 build).
- QML static checks (parse/open with `qmlscene` if available; at minimum grep for
  forbidden imports/types and known traps).
- `build-helper.sh` produces aarch64 ELF; `file`, `ldd` (via qemu/sysroot or `readelf`)
  checks.
- `mb2` aarch64 RPM build; inspect RPM contents (`rpm -qlp`), ensure helper in
  `/usr/libexec/harbour-oura/` and QML fixtures included.
- Device smoke test / BLE pairing and sync when a Jolla device and ring are available.

## Open blockers / risks

- ~~Jolla devices offline~~ resolved: deployed and runtime-QA'd on `jolla2`
  (Sailfish OS 5.2.0.23) with an on-device QML harness (page geometry, dialog
  activation, cover, overflow/truncation/bad-text checks).
- No Oura ring/auth key available; BLE pairing, sync and live-HR against real
  hardware cannot be tested here. Helper scan/discovery path verified in-jail.
- ~~Cross-compiling btleplug/dbus~~ resolved: `build-helper.sh` cross-builds in
  `sfbuild` (i686 userland, `aarch64-unknown-linux-gnu` target, cross gcc with
  `-B` symlink dir + `--sysroot=/srv/mer/targets/SailfishOS-5.2.0.15-aarch64`).
- ~~SailJail may restrict BlueZ~~ resolved: app declares `Permissions=Bluetooth`
  (first-launch user prompt; for headless testing grants can be set via system
  D-Bus `SetGrantedPermissions`/`SetLaunchAllowed`). Upstream `bluez-async`
  unconditionally sets `Adapter.Powered=true`, which SailJail denies; vendored
  patched copy skips it when already powered (`backend/third_party/bluez-async/
  VENDORED.md`). In-jail scan verified returning a clean device list.
- Summary JSON has no readiness score; UI labels must match actual upstream fields.
