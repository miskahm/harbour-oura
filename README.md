# Oura for Sailfish OS

Sync your [Oura Ring](https://ouraring.com/) directly over Bluetooth LE and view sleep, heart rate, HRV, activity, skin temperature and blood oxygen on your phone. The app works without an Oura account or cloud sync.

[Latest published aarch64 RPM](https://github.com/miskahm/harbour-oura/releases/latest) · [Pair your ring](#pairing-a-ring) · [Ring features](#configure-native-recording) · [Routes](#routes-integration) · [Build from source](#build-the-rpm)

Built for Sailfish OS 5.2 on aarch64 with Silica and Qt 5.6. Install the Oura RPM on its own or add Routes for workout tracking.

> **[Bring your own models](#bring-your-own-models)** · Oura’s proprietary PyTorch models are excluded from this repository and the release RPM. You can track qualifying nights without them.

## What's in 0.18.0

- **Experimental gait-based steps.** Install your own step decoder and counter to estimate steps from synced gait and motion packets. Today shows the source, coverage and latest data time. See [private setup](README.md#bring-your-own-models).
- **Fallback and corrections.** Minutes without a usable model result retain the intensity estimate. The two sources never count the same minute twice. Cycling and swimming corrections use the selected counts. See [how steps are calculated](READINESS.md#steps-and-energy-after-a-sync).

<details>
<summary>Earlier releases</summary>

## What's in 0.17.1

- **Sleep detection.** Short bedtime markers without sleep evidence no longer combine into a long sleep during quiet wakefulness. Existing history is recalculated when the app opens. The ring records stay intact.
- **Naps.** Short sessions can still appear when the ring supplies sleep stages or sustained asleep states. A real nap without this evidence may be missed. See [sleep timing and limits](README.md#sleep-timing-and-limits).

## What's in 0.17.0

- **Steps.** Today and the Activity cover show the latest movement data time. The estimate updates after sync and no longer rounds to hundreds. Short or light walks may still contribute zero. See [how steps are estimated](READINESS.md#steps-and-energy-after-a-sync).
- **Bluetooth.** Retry a pending BlueZ connection once when the selected ring is still disconnected. The app keeps the existing pairing.
- **Heart rate and workouts.** The hourly chart and dashboard use the same latest dated pulse. Workout energy requires a matching ring and an unambiguous start time.
- **Performance.** Faster history queries, Routes matching and activity reviews. See the [benchmark and review](REVIEW.md).

## What's in 0.16.0

- **Routes.** Review GPS pace or cycling speed alongside movement coverage from the ring. Walks, hikes and runs can show an estimated cadence when the data is complete and consistent with GPS speed.
- **Privacy.** Matching happens on your phone. The apps exchange summaries only. GPS tracks and the minute-by-minute movement history stay private. See [matching rules and limits](ROUTES.md).

## What's in 0.15.0

- **Detected movement.** Two short bouts can now qualify together across one lighter minute. Overlapping ring packets count once.
- **Steps.** Confirm cycling or swimming to remove estimated steps for those minutes. Change the label or undo to restore them.
- **Workout energy.** See estimated active calories with at least 80% movement coverage for recorded workouts. Estimates stay separate from daily totals. See [steps and energy](READINESS.md#steps-and-energy-after-a-sync).

## What's in 0.14.0

- **Weekly cumulative stress.** Open Daytime stress details for the week ending Sunday. An estimate requires 21 qualifying day and night pairs in 31 days. With the earlier baselines this takes at least 35 nights.
- **Resilience.** Contributor bars show daytime load, daytime recovery and overnight recovery. See [eligibility and the local calculations](STRESS.md#weekly-cumulative-stress).

## What's in 0.13.0

- **Training load.** Review moderate and vigorous minutes, compare four weeks and see how a complete week compares with your earlier activity. Missing coverage remains visible.
- **Stress and recovery.** Open Daytime stress details for the start, end and duration of each stressed or restored period. Gaps separate periods. See [training points and quiet periods](TRAINING.md).

## What's in 0.12.0

- **Quiet waking pulse.** Today shows the lowest and highest well-sampled 15-minute averages and when they occurred. Expand the history to compare dates. This view is for retrospective use only.
- **Trends.** Browse trends shows a fitted weekly change when enough dates have readings.
- **Daily calories.** Sedentary minutes up to 1.5 MET no longer add active calories. See [coverage and calculations](HEART_RATE.md).

## What's in 0.11.0

- **Experimental Daytime Stress.** Today compares quiet waking pulse and variability with five or more qualifying earlier days. Tap the 15-minute chart for a time or open **Details and history**. Sleep, recorded workouts, activity and missing data leave gaps.
- **Resilience.** The app pairs daytime load and recovery with the following night's recovery. It shows calibration progress until ten days are paired and five have usable scores in the last two weeks.
- **Local estimates.** Both features run after sync. They use personal baselines and require no proprietary model. See [the calculation, data requirements and limitations](STRESS.md).

## What's in 0.10.0

- **Workout heart rate.** Today shows average and peak BPM, sample count and signal coverage for recent Routes recordings. Set **Settings → Max heart rate** to see your live zone and time in six zones. See [workout coverage](HEART_RATE.md#workout-recordings-and-zones) for the calculation.
- **Workout priority.** Starting a Routes workout during a live spot check now ends the spot check and requests the workout stream after disconnection.
- **Activity labels.** Choose walking, running, cycling, strength training or other when confirming detected movement. You can change the label in **Show reviewed**. Leaving it unspecified is fine.

## What's in 0.9.0

- **Experimental Readiness.** Today shows a local 0–100 estimate with recovery, sleep and body balance. Tap **Show contributors** to see how much data is available and browse previous nights. Missing measurements carry no weight.
- **Detected movement.** Review sustained moderate or vigorous activity after sync. Confirm, dismiss or undo a suggestion. The app checks recorded workout HR for overlap and keeps existing activity totals separate.
- **Activity timing.** Packed movement samples now count backward from the final minute. Times and daily totals around midnight may shift when summaries refresh.

See [Readiness and activity detection](READINESS.md) for formulas, baseline requirements, sources and limitations. These experimental features work without proprietary models.

## What's in [0.8.1](https://github.com/miskahm/harbour-oura/releases/tag/v0.8.1)

- **Optional personalization.** In **Settings → Heart profile**, enter weight and enable **Personalize sleep and activity** to recalculate sleep scores and energy estimates with your profile. Existing profiles stay opted out until you enable it.
- **Nightly vitals.** Each night uses valid oxygen percentages from the ring when available. Ratio-based values are marked estimated. A sparse temperature mean is labeled separately and excluded from the symptom baseline.
- **Heart rate timing.** Vitals shows how long before waking your smoothed overnight heart rate first reached its low when enough samples exist. See [coverage and timing](HEART_RATE.md#overnight-low-timing).
- **Faster summary processing.** The helper skips unrelated packets before searching sleep windows. The [packet audit](tools/hr_audit.py) reports always-on HR quality counts separately.

## What's in 0.8.0

- **[Cardiovascular age](#cardiovascular-age).** Track qualifying nights under **My Health**. Add a private heart profile in Settings. Experimental estimates require a separate local runtime and at least 14 qualifying nights in the last 30 days.

## What's in 0.7.2

- **Fixed cover buttons.** Paired covers keep Previous, Next, Heart and Sync in that order. Heart and Sync dim while unavailable. The header shows measurement and sync progress, then reports sync success or failure for five seconds.

## What's in 0.7.1

- **Home screen cover.** Both arrows remain available. The heart replaces the old star and the card shows progress and the result of a live check.
- **Recording checks.** The [packet audit](HEART_RATE.md#raw-interval-validation) now checks evidence for all six recording modes. Enabling a mode does not guarantee immediate samples.

## What's in 0.7.0

- **Configure six native sensors and recording modes.** Open **Settings → Ring features → Read from ring** to see what your firmware supports. Review pending changes before applying them.
- **Check your pulse from the cover.** Tap the star (heart in 0.7.1) on a paired, idle cover for a 30-second reading. The app requests restoration of your previous daytime recording mode afterward.
- **Record workout heart rate.** Routes 0.5.1 can start and stop a live Bluetooth session with your workout. Oura saves valid samples in the hourly chart. Keep your phone nearby.
- **Load history with less memory.** The hourly chart skips unrelated event payloads. See the [review and benchmark](REVIEW.md).

</details>

## Screenshots

Captured on Jolla in demo mode with synthetic ring data, tags and workouts. Select an image for the full-size view.

<p>
  <a href="screenshots/overview-dark.png"><img src="screenshots/overview-dark.png" width="240" alt="Today with sleep and activity"></a>
  <a href="screenshots/overview-details.png"><img src="screenshots/overview-details.png" width="240" alt="Vitals and symptom radar"></a>
  <a href="screenshots/my-health.png"><img src="screenshots/my-health.png" width="240" alt="My Health and sleep timing"></a>
</p>
<p>
  <a href="screenshots/history-sleep.png"><img src="screenshots/history-sleep.png" width="240" alt="Sleep history"></a>
  <a href="screenshots/history-sleep-details.png"><img src="screenshots/history-sleep-details.png" width="240" alt="Sleep stages and hourly heart rate"></a>
  <a href="screenshots/history-activity.png"><img src="screenshots/history-activity.png" width="240" alt="Activity and step goal"></a>
</p>
<p>
  <a href="screenshots/trends.png"><img src="screenshots/trends.png" width="240" alt="Steps with a selected day"></a>
  <a href="screenshots/tags.png"><img src="screenshots/tags.png" width="240" alt="Daily tags"></a>
  <a href="screenshots/menu.png"><img src="screenshots/menu.png" width="240" alt="Menu and Rest Mode"></a>
</p>
<p>
  <a href="screenshots/ring.png"><img src="screenshots/ring.png" width="240" alt="Ring and live heart rate controls"></a>
  <a href="screenshots/settings.png"><img src="screenshots/settings.png" width="240" alt="Activity and privacy preferences"></a>
  <a href="screenshots/routes.png"><img src="screenshots/routes.png" width="240" alt="Synthetic workouts from Routes"></a>
</p>

## Dashboard, sync and cover

- **Today, Vitals and My Health.** Swipe horizontally or tap the tabs. Each tab keeps its scroll position. Tap the active tab to return to the top. Today separates time asleep from time in bed and charts hourly heart rate. A paired ring can start a 30-second heart rate measurement. Use the arrows in Vitals to browse recorded nights. Current-only readings and the symptom radar are hidden when browsing older nights.
- **Sleep timing.** My Health shows the mean absolute change in bedtime and wake time between consecutive recorded nights over 14 calendar days. Clock differences use the shorter path across midnight. Gaps are skipped.
- **Trends.** My Health compares the latest 7 or 30 calendar days with the preceding period. Press and slide across a chart to read individual days. Periods end at the latest recorded wake or activity date. Missing values are excluded, recorded zeros count, and the longest measured sleep represents each wake date. Step goal counts use your current target.
- **Menu → Trends.** Pick one of 22 metrics and browse 7, 30, 90 or 365 days at a time. Bedtime and wake time averages wrap across midnight. Gold dots mark tagged dates. Select a day to read or edit its tags.
- **Tags.** Add presets or free text by date. Tags stay in an owner-only local file separate from Routes summaries. Demo tags are temporary.
- **Activity preferences.** Rest Mode pauses goal feedback while recording and sync remain available. Hide calories removes calorie readings from the dashboard, history, cover, trends and future Routes summaries. Existing shared files are unchanged. An optional maximum heart rate enables percentage display during a live reading.
- **Daily step goal.** Set your target under **Settings → Daily step goal**. The default is 10,000 steps. The progress ring on Overview, Activity History and the Activity cover shows the estimated count, your current goal and steps remaining.
- **Automatic sync.** By default a paired ring syncs after the dashboard loads on every launch. Returning to the app triggers another attempt if at least five minutes have passed since the previous attempt. Sailfish schedules hourly syncs while the app stays open or minimized. Closing the app stops them. Sync waits for live heart rate or other ring operations to finish and pauses in demo mode. **Settings → Automatic sync** shows the last successful sync and lets you disable scheduling. **Sync now** bypasses the cooldown.
- **Interactive cover.** The cover shows the last known ring battery percentage. A ~ prefix marks readings at least 24 hours old or without a timestamp. Use Previous and Next to cycle through sleep, vitals, activity and heart rate. On a paired, idle cover the heart starts a 30-second check after connecting. The last sample or “No reading” stays visible for 15 seconds. The heart card stays in view during the check unless you navigate away. The cover skips pages without data. Turn off **Settings → Home screen cover → Rotate automatically** for manual navigation. Automatic mode changes pages every 15 seconds while the cover is active. Tap the rightmost button to sync. It leaves the rotation setting unchanged.
## How it works

The RPM installs one executable, `/usr/bin/harbour-oura`. It contains the Silica interface, the C++ controller and the statically linked Rust backend.

For ring operations, the controller uses `QProcess` to launch a child process running that same executable with `--oura-helper`. The child runs the Rust backend without starting another UI. It returns JSON to the controller and exits when the operation finishes.

```text
harbour-oura  (Silica QML and C++)
└─ harbour-oura --oura-helper <command>  (Rust)
   ├─ oura-link     Bluetooth LE via BlueZ D-Bus
   ├─ oura-store    SQLite storage
   └─ oura-summary  Health metrics
```

The app uses [open_oura](https://github.com/Th0rgal/open_oura) for ring communication and storage and [open_health](https://github.com/Th0rgal/open_health) for local analysis.

Local data lives in `~/.local/share/harbour-oura/harbour-oura/`. This directory contains the ring database, pairing key, settings, tags and debug log.

## Sleep timing and limits

[Oura’s sleep timing guide](https://support.ouraring.com/hc/en-us/articles/360025445994-Edit-Bedtime-and-Wake-Up-Time) explains that stillness while awake can resemble sleep. [Oura’s nap guide](https://support.ouraring.com/hc/en-us/articles/1500009653181-Nap-Detection) describes naps of 15 minutes to three hours with evidence of a sleep stage.

Sailfish applies a local rule before combining bedtime markers. Markers under an hour require at least 15 minutes of sleep stages or sustained asleep states, unless a manual override exists. Temperature and accelerometer packets alone cannot establish a nap. Longer bedtime markers still indicate time in bed and can include awake time. A later sync can add evidence for a previously omitted session.

## Pairing a ring

1. Sync any unsaved data before switching phones. A [factory reset](https://support.ouraring.com/hc/en-us/articles/360025446854-Factory-Reset-an-Oura-Product) erases the ring’s unsynced data. Removing a phone’s Bluetooth bond alone does not reset the ring.
2. Place the ring on its powered charger near Jolla. Use **My ring → Guided setup** and select the ring from a fresh scan. After a reset, the previous Bluetooth address may be stale.
3. Confirm pairing. If Sailfish denies the Bluetooth pairing request, pair the ring under **Settings → Bluetooth**, then return to the app and scan again. The app checks the system bond before installing its app key. It stores that key in an owner-only file on the phone.
4. Wait for automatic sync or tap **Sync now** to start immediately. The app can reconnect to the saved Oura device even when a scan reports no signal strength.

> Sailjail requests Bluetooth access for the ring and Documents access for optional Routes sharing. Enable Bluetooth before scanning. The app uses a [patched bluez-async 0.8.2](backend/third_party/bluez-async/VENDORED.md) to avoid a privileged radio operation and includes the D-Bus client from libdbus-sys 0.2.7. See [D-Bus notices](src/DBUS-COPYING).

## Configure native recording

Open **Settings → Ring features** and tap **Read from ring** with a paired, idle ring nearby. Each switch shows the ring's automatic recording mode. A disabled switch indicates an unavailable feature, an active session or a dependency that cannot be checked.

| Switch | Effect |
|---|---|
| Daytime heart rate | Enables automatic daytime pulse measurements. Live checks temporarily override the mode and request restoration when they end. |
| Resting heart rate | Enables automatic resting measurements during sleep. |
| Step motion | Records motion for activity analysis. Turning this off also stages exercise heart rate off. |
| Exercise heart rate | Enables the ring's automatic exercise sensing. Turning it on also stages step motion on. This is separate from Routes live recording. |
| Blood oxygen (SpO₂) | Enables automatic oxygen sensing on supported rings. |
| PPG sampler | Records optical pulse data for cardiovascular age analysis. See My Health for recording progress. |

Check the rows marked **Pending**. **Discard changes** leaves the ring untouched. **Apply changes** authenticates, checks the current modes and writes only the requested differences. The app reads each changed mode back before continuing. A failed operation can leave earlier changes in place. Read the ring again before retrying. Enabling more sensors can reduce battery life. Firmware support and the availability of recorded data vary.

## Personalize sleep and activity

In **Settings → Heart profile**, enter your weight in kilograms, turn on **Personalize sleep and activity** and tap **Save profile**. Your age adjusts sleep scoring. Age, sex and weight affect energy and fitness estimates. Saving recalculates past summaries too, so historical values can change even when the underlying recordings stay the same.

This switch starts off, including after an upgrade. Turn it off and save to return to the default estimates while keeping your cardiovascular profile. Removing weight also disables personalization. The helper checks the paired ring and omits the profile fields from its summary output. Demo mode uses synthetic data.

## Reading nightly vitals

- **Blood O₂** shows *ring reading* when a night contains valid firmware percentages. Otherwise, *estimated* means the app converted optical ratios using a Gen4 calibration curve. Its accuracy on other hardware remains unverified. Missing readings stay blank.
- **Skin temp** shows *sparse mean* when there are too few usable windows for the standard calculation. The app excludes that fallback from the symptom baseline.
- **Heart rate** shows the time from the first smoothed overnight low to waking. Short, flat or incomplete recordings can leave this line hidden. [Timing rules](HEART_RATE.md#overnight-low-timing) explain how this differs from resting heart rate.

## Cardiovascular age

1. Enable **Settings → Ring features → PPG sampler** on a supported ring. Apply the change and check the readback.
2. Open **Settings → Heart profile**. Enter sex assigned at birth, current age (15–120), height (110–250 cm) and ring size (4–15). Update your age on your birthday. Weight is optional and unused by CVA 1.3.0.
3. Wear the ring during sleep and sync after waking. **My Health → Cardiovascular age** shows progress. A daytime spot check cannot add a qualifying night.

The [Oura baseline requirement](https://support.ouraring.com/hc/en-us/articles/28451491040019-Cardiovascular-Age) is at least 14 nights within 30 days. This implementation checks the current local wake date and 29 preceding calendar dates at each summary refresh. Multiple sessions on one date count once. The existing main sleep threshold of three hours filters short naps. A qualifying window needs a dated, normally completed feature 13 recording with 1,500 nonconstant samples. Recording progress can decrease when dates expire or the model rejects nights.

The RPM shows recording progress without a model. Estimates require the optional trusted local CVA 1.3.0 runtime. The app assumes 50 Hz and takes the median of the accepted nightly ages and estimated pulse wave velocities. It withholds both values unless at least 14 distinct nights in the window pass analysis. The whole-year difference is labelled Below or Above at six years or more, and Aligned otherwise. This experimental estimator has no independent accuracy validation. Oura’s proprietary calibration can produce different results. Use the feature for wellness only.

Your profile stays in owner-only settings. **Clear profile** removes it and hides the estimate. **Forget ring** also clears the profile. Raw recordings remain in the local history.

## Bring your own models

Oura owns the proprietary PyTorch models. The repository and GitHub releases contain the integration code and synthetic tests. They exclude Oura’s model files, weights, keys, and the optional PyTorch runtime. The app does not download or decrypt models. The vendored open_oura source also contains an independent [sleep classifier trained on simulated nights](backend/third_party/open_oura/crates/oura-analysis/src/ported/sleepstaging/bundled.rs), unrelated to the proprietary CVA models.

### Experimental step counter

1. Place your own trusted, authorized TorchScript files in the ignored **notes/models/** directory. The filenames are `steps_motion_decoder_2_0_0.pt` and `step_counter_1_3_0.pt`.
2. Run `tools/install-step-models.sh root@phone` over SSH, replacing the host with your aarch64 Sailfish phone running Python 3.11. The installer reuses the private runtime or uses `uv` on the host to install it (about 460 MiB). It checks both models before installing them together under `/usr/share/harbour-oura/cva/steps/`. No CVA model or personal profile is needed.
3. Enable **Step motion** in Ring features, restart the app and sync. Check **Today → Activity** for the step source. Model inference runs locally and can add several seconds to a refresh. It does not update live while walking.

The app uses ten calendar days ending with the most recent motion or gait packet. Older days revert to the intensity estimate as the window advances. Totals can change after a sync or if models become unavailable. This integration is experimental and can overcount or miss steps. Never load an untrusted model.

### Cardiovascular age setup

For experimental cardiovascular age estimates on your own phone:

1. Install the app RPM. You can use sync, the dashboard and recording progress without this extra setup.
2. Supply your own trusted, authorized, ready-to-load **CVA 1.3.0** TorchScript file at `notes/models/cva_1_3_0.pt` in your local checkout. The entire `notes/` directory is Git-ignored. Keep models and keys private. Never load an untrusted TorchScript file.
3. With `uv` and SSH available on the build host, run `tools/install-cva-runtime.sh root@phone` from the repository root. Replace `root@phone` with your own aarch64 Sailfish device running Python 3.11. The script obtains public CPU dependencies from PyPI, copies the supplied file and libraries to the phone, and checks that the model loads. Allow about 460 MiB.
4. Restart Oura and sync. The optional runtime lives in `/usr/share/harbour-oura/cva` and is managed separately from the RPM. The app runs inference in a child process inside Sailjail once a profile and enough nights are available.

CVA 2.1.5 requires a different input format and is supported only by the optional developer tests. Do not substitute it for the 1.3.0 file. Keep model assets, personal recordings and profile data out of issues, pull requests and release attachments.

## Why are some cover pages missing?

Seeing only **Activity** and **Heart rate** after pairing is normal. The Sailfish home screen cover skips pages without readings, both when rotating automatically and when you switch pages manually. Wear the ring overnight and open Oura in the morning to sync. Each page appears automatically as soon as its data is available.

| Cover page | What makes it appear |
|---|---|
| Sleep | At least one recorded night, even without a sleep score |
| Vitals | A latest reading or at least two historical samples for heart rate variability (HRV) or resting heart rate, or skin temperature or blood oxygen (SpO₂) from the latest night |
| Activity | A daily activity record |
| Heart rate | A live, recent or hourly heart rate reading |

Daytime heart rate alone is enough for **Heart rate**. **Vitals** needs one of the separate measurements listed above. If no pages are available yet, the cover shows a status message and the last successful sync time when known.

## Which heart rate readings appear?

The hourly chart combines quality-filtered daytime intervals (`0x80`), overnight averages (`0x5d`) and saved workout readings. Live spot checks use a separate Bluetooth stream. Connection time can extend a 30-second check.

Raw `0x60` intervals pass the bit-unpacking tests. Their timing remains unverified, so the app excludes them from displayed BPM and resting heart rate. See [heart rate sources and validation](HEART_RATE.md).

## Routes integration

### Automatic workout heart rate

Install [Routes for Sailfish OS](https://github.com/miskahm/harbour-routes) 0.5.1 or later and Oura 0.7.0 or later on the same phone. Starting a workout requests live heart rate automatically. Routes holds its session bus name during active recording and asks Sailjail to start Oura. If automatic launch is unavailable, open Oura before recording. Keep Oura open or minimized and the paired phone nearby. Pausing, finishing or exiting Routes releases the name and stops workout HR. **Stop workout HR** in Today opts out until the next resume. The session bus reveals that recording is active. No GPS, keys or BPM are sent through this signal.

Oura stores valid workout readings privately and includes them in the hourly chart. Spot checks and workout readings stay out of nightly RHR. This uses the live optical stream. Motion can cause gaps and long sessions use more battery. After ten seconds without a reading, Oura clears the live number. If the stream goes quiet it reconnects. A one-hour session limit also triggers reconnection during longer activities. See [heart rate implementation and verification](HEART_RATE.md).

### Manual summary sharing

For the separate summary exchange, allow Documents access in both apps. This feature works with Oura 0.3.0 or later.

1. In Routes, choose **Oura → Share workouts**. Open **Routes** at the bottom of the Oura dashboard to see the sport, date, start time, duration, distance and pace or speed. The app can [match recent ring movement](ROUTES.md) and estimate cadence for walks, hikes and runs. Workouts stay separate from ring totals.
2. In Oura, sync your ring and choose **Routes → Share ring data**. In Routes, open **Oura** to see available steps, active calories and sleep scores. Demo data cannot be shared.

Both apps read manual snapshots in `Documents/Routes/`. **Refresh** reloads `workouts-v1.json`. Sharing replaces `oura-v1.json`, and **Remove my file** deletes that ring snapshot. Other apps with Documents permission can read these files. The exchange excludes raw GPS coordinates, ring keys and raw events. Share again after changes.

## Development

### Layout

- `backend/` — Rust workspace containing the `helper` crate (static library for the app and standalone CLI for host testing) and vendored `open_oura` / `open_health` crates under `backend/third_party/`.
- `qml/` — Silica UI (`pages/`, `cover/`, `components/`, `fixtures/` embedded via qrc).
- `src/` — C++ `OuraController` and `main.cpp`.
- `rpm/`, `CMakeLists.txt`, `harbour-oura.desktop` — packaging.
- `build-helper.sh` — cross-builds the Rust backend in the `sfbuild` podman container and writes `prebuilt/liboura_sailfish_helper.a`.
- `PLAN.md` — architecture and CLI/controller/UI contracts.

### Dashboard and optional model checks

Run `node tests/route-motion.cjs` for GPS matching, `node tests/stress-periods.cjs` for stress intervals, `node tests/trends.cjs` for calendar calculations and `tests/smoke.sh` to exercise the helper and demo fixtures.

After installing the RPM, run `tests/phone-backend.sh root@phone` and `tests/phone-ui.sh root@phone` with the SSH alias for your Sailfish device. Both use temporary data. The UI test requires a running Wayland session, private mount namespaces, Python 3, dbus-python, GLib and dbus-run-session. It overlays the QA entry point for the test process and checks both demo and empty states, simulated swipes and taps, vertical scrolling, chart scrubbing, dated Vitals, both chart periods, history, settings, ring, Routes and cover navigation. It also checks the menu, metric picker, older periods, tag editing, file permissions and preferences across restart. It does not pair or sync a ring. Append a candidate RPM path to either phone command to test the candidate without replacing the installed app. The UI command also overlays the candidate QML. Run `tests/exchange.sh` on a Qt 5 development host for Routes privacy checks. Run `tests/forget.sh` with Qt 5 DBus, dbus-run-session, dbus-python and GLib to exercise bond removal against a temporary simulated BlueZ service.

The phone harness first runs `qa/qa-forget.qml` with a synthetic pairing. A private bus replaces the system bus for that process. The test cancels Forget ring, simulates a permission denial, retries removal and checks that guided setup opens. It then cancels recovery and verifies the key and saved settings on disk. A successful run prints `QA FORGET_PERSISTENCE_OK` before the dashboard checks. The host test also covers stale pairing recovery, adapter changes, missing bonds and ambiguous devices.

For an optional standalone runtime check on aarch64 Sailfish with Python 3.11, run `tests/phone-torch.sh root@phone` with uv and CPU PyTorch 2.8 installed on the host. Set PYTHON to the host interpreter if needed. The script stages roughly 464 MiB of public wheel files and a synthetic model in a temporary phone directory, runs inference as defaultuser and removes the directory on exit. This checks Python TorchScript outside Sailjail. The optional gait and CVA workers share the same private Python runtime.

The core Rust summary works without any external models. The optional host check `python tests/local_models.py` loads trusted local TorchScript files from the ignored `notes/models/` folder using CPU PyTorch 2.8.0. Keep all model assets and keys out of Git and distribution packages. To register the sleep operators, install NumPy and run:

```sh
PYTHONPATH=/path/to/open_health/tools python tests/local_models.py --nssa
```

This checks loading and a subset of synthetic calls. The Atlas trendline probe tests linear inputs over four window lengths and a short-history rejection. Its metric selector is unverified. Dashboard trends use native calendar arithmetic. Daytime stress requires time-aligned signals beyond the daily summaries. Sleep staging still requires separate classifier weights for inference. Activity 3.1.15 takes optional settings matrices where 3.1.12 accepted scalar options. The host-only `tools/local_cva.py` adapter selects CVA 1.3.0 for 50 Hz PPG (1,500 samples per segment with timestamps) or 2.1.5 for 128-feature embeddings. Passing raw samples to 2.1.5 causes error 112. Its synthetic test checks the interface using random features. Generating compatible embeddings from ring signals remains unresolved. Known blocked probes are reported separately from unexpected failures. These checks do not establish accuracy or on-device compatibility.

### Optional optical recording checks

Run `python3 -B tests/step_worker.py` with CPU PyTorch for gait tests. Run `tests/phone-cardio.sh root@phone --steps` on a phone with both private step models to check that a valid model zero replaces an intensity estimate inside Sailjail.

With the app and private runtime installed, run `tests/phone-cardio.sh root@phone` to exercise the My Health card under the normal Sailjail profile. The test binds temporary settings and 14 synthetic nights in a private mount namespace. It checks the ready state without writing to personal history. Run `python3 tests/cva_baseline.py /path/to/seed_demo.db backend/target/release/oura-sailfish-helper` on a model-free host to check the collecting, missing profile and missing runtime states.

Run `python3 tools/cva_capture.py /path/to/oura.db` on the machine holding the database. It opens SQLite read-only and reports session counts, timing and sample counts. It reconstructs signed deltas across packet boundaries within normally completed feature 13 sessions. A complete segment alone cannot establish sampling rate or accuracy.

For private local diagnostics, pipe `tools/cva_capture.py /path/to/oura.db --private-pipe` (run with Python 3) directly into `python3 tools/cva_probe.py --controls`. The intermediate stream contains sensitive samples. Avoid recording it. The NumPy probe assumes 50 Hz and compares periodicity against degraded inputs. Add `--model` to the probe for the optional local 1.3.0 interface test using synthetic profile and timestamp inputs. It reports no scores.

Run `python3 -m unittest discover -s tests` for reconstruction tests and `python3 tests/cva_signal.py` for NumPy checks. The optional `tests/phone-torch.sh root@phone --cva` temporarily stages both trusted local CVA models on the phone. It runs the 1.3.0 synthetic waveform and 2.1.5 embedding checks outside Sailjail. Run `python3 tests/cva_v2.py` on the host for the same deterministic 2.1.5 checks. The test numbers come from artificial features and have no personal interpretation. The normal RPM contains neither the model nor this runtime.

### Build the Rust backend separately (optional)

The RPM build runs the cross-build automatically. Use these commands for backend development.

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
rpm_file=harbour-oura-0.18.0-1.aarch64.rpm
scp -O "dist/$rpm_file" root@phone:/tmp/
ssh root@phone "rpm -Uvh /tmp/$rpm_file"
```

## Built-in command line

On Sailfish, run `/usr/bin/harbour-oura --oura-helper version` to check the backend. On a development host, `./build-helper.sh --host` builds `backend/target/release/oura-sailfish-helper`, which accepts commands directly.

Available commands are `version`, `scan`, `info`, `features`, `pair`, `sync`, `summary`, `hourly-hr`, `live-hr` and `workout-hr`. The two streaming commands emit newline-delimited JSON. The others return one JSON success or error object.

The authenticated `features` command is read-only unless supplied with `--changes`, a JSON object mapping decimal feature IDs to 0 (off) or 1 (automatic). The IDs are 2 (daytime), 8 (resting), 11 (step motion), 3 (exercise), 4 (SpO₂) and 13 (PPG). Use the Settings screen to review dependent changes together.

## QA harness & Sailfish gotchas

The phone checks select required features by installed RPM version or by the candidate's standard filename. A renamed candidate uses the current spec version. Keep the original filename when testing older builds. The checks cover the additions from 0.9 through 0.18, including step sources, movement timestamps, quiet pulse, weekly trends, training coverage, contributor bars, cycling and swimming corrections, and Routes matching with gaps. The ten-night demo exercises calibration. The UI harness also injects a temporary mature stress report to test the contributor display. The smoke test compares deterministic demo sections with newly generated synthetic data.

Run `node tests/features.cjs` for switch dependencies, `tests/forget.sh` for controller behavior on a private bus and `cargo test --locked --workspace` in `backend/` for the BLE protocol, readback and history tests.

Run `tests/phone-screenshots.sh root@phone` to capture the installed UI in an isolated demo session. It supplies synthetic tags and workouts, renders only the app pages and writes PNGs to a temporary host folder. Inspect the results before replacing the images in `screenshots/`.

Run the device harnesses against a temporary copy of `/usr/share/harbour-oura/qml`. Bind the copy over that directory in a private mount namespace and set `XDG_DATA_HOME` to an isolated directory owned by the app user. The RPM excludes `qa/` and `tests/`.

- For layout checks, copy `qa/qa-main.qml` to the temporary `harbour-oura.qml` and `qa/QaPage.qml` to its `pages/` folder. Check the log for errors and `QA SUMMARY`. Expect zero overflows, truncated buttons and bad texts, with four cover checks in demo mode and one with empty data.
- For rotation checks, use `qa/cover-main.qml` as the temporary `harbour-oura.qml`. Set `demoMode` to true in the isolated settings and run once for each value of `rotateCover`. Leave the minimized cover visible for 17 seconds and check for `QA COVER_MODE` ending in `PASS`. The test exercises both directions programmatically. Check physical button taps separately.
- Load `tests/CoverStates.qml` in a Sailfish QML runner to check partial readings, wraparound and sync availability without a ring. Expect `CoverStates failures=0`.

Two Qt 5.6 / Silica behaviours this harness exists to catch:

1. **A sized `Loader` resizes its loaded item to the loader's own size**, clobbering any `width: parent…` binding on the item. Dialog content therefore lives in a `Loader` with `anchors.left/right` + `anchors.leftMargin/rightMargin: Theme.horizontalPageMargin`, and the inner `Column` has **no** width binding (the Loader sizes it). A full-width `anchors.fill` Loader pushes content 46 px past the right screen edge. See the `pairDlg` / `forgetDlg` comments in `qml/pages/`.
2. **Headless testing has no frame callbacks, so `XAnimator` never progresses** and animated page/dialog transitions stick forever (`PropertyAnimation` is fine). On a real device this does not happen. The QA harness works around it by opening dialogs with `open(false, PageStackAction.Immediate)` and popping pages with `PageStackAction.Immediate`, and it checks `status` (not `visible`) because animated-loader artifacts report `visible=false` for active pages.

Silica's `PanelBackground` uses `rotation: 180` (`Dock.Top`), so geometry audits must map all four corners and take min/max — `mapToItem(root, 0, 0)` on a rotated item returns the visual right edge, not the left.

## Reconnecting after a ring reset

A reset can leave an old Bluetooth pairing on the phone. For `le-connection-abort-by-local`, first check that the ring is charged, close to the phone and disconnected from other devices. If the app has already forgotten a reset ring, open **My ring → Guided setup**, scan, select the ring and choose **Remove old pairing**. Confirm the warning to remove the selected Bluetooth pairing for all apps on the phone and rescan. If BlueZ denies access, remove that entry in Sailfish Bluetooth settings. A missing signal on a cached BlueZ device no longer counts as a nearby ring. A factory reset erases unsynced data.

## Privacy & data

- Oura has no cloud sync. Optional Routes sharing writes plaintext summaries to Documents, where other apps with access can read them. Your ring key stays private.
- `oura.db` stores raw decoded events plus local metrics; `oura.key` is owner-only.
- **Forget ring** in Settings always checks and removes the saved ring’s Bluetooth pairing for all apps on the phone before deleting the local key and address. Synced history stays on the phone. If the pairing cannot be verified or removal fails, the app keeps its key. An imported key without a saved ring has no associated Bluetooth device to remove.
- After removal, guided setup reopens outside demo mode. Forgetting a ring does not factory-reset the hardware or clear its internal authentication key. Sync before removal. Pairing again may require a [factory reset](https://support.ouraring.com/hc/en-us/articles/360025446854-Factory-Reset-an-Oura-Product), which erases unsynced data.
- Demo data is synthetic and embedded in the app.

## Licenses

MIT. Vendored `open_oura` and `open_health` crates are MIT; see `backend/third_party/*/LICENSE`. The vendored, patched `bluez-async` 0.8.2 is MIT OR Apache-2.0 (Andrew Walbran, David Laban); see `backend/third_party/bluez-async/VENDORED.md`.
