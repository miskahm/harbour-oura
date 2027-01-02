# Oura for Sailfish OS

## Feature research

- Before planning or implementing each Oura feature or version, open [Oura Member Care → App Features](https://support.ouraring.com/hc/en-us/sections/4415723869331-App-Features) and read the relevant current articles. Check update dates, generation limits, prerequisites, timing and missing-data behavior. Link the articles in the feature documentation and distinguish documented Oura behavior from local choices and unverified assumptions. If the pages are unavailable, record that limitation and avoid claims of parity.

## Where to start

- Read README.md for the current user workflow. For sensor changes, read HEART_RATE.md and any relevant local notes in LOCAL_FINDINGS.md if present. Keep local observations private.
- The Sailfish UI lives in qml/ and the Qt controller in src/. Target Qt 5.6 and Sailfish Silica. The same executable runs the Rust helper via `--oura-helper`.
- Start in backend/helper for commands and hourly aggregation. Packet parsing lives in backend/third_party/open_oura/crates/oura-protocol and summaries in backend/third_party/open_health/crates/oura-summary. Keep changes to vendored code narrow and add regression tests.
- Routes is a separate application. Check the session bus contract and workout lifecycle when changing live heart rate.

## Data and device checks

- Use synthetic fixtures for automated tests. Keep personal readings, device identifiers, keys, captures and proprietary model files out of Git, logs shared publicly and release assets. Store investigation notes in the ignored LOCAL_FINDINGS.md.
- Distinguish firmware mode readback, recorded events, successful decoding and independent measurement validation. Keep raw `0x60` intervals out of displayed BPM and RHR pending timing and accuracy validation.
- For a requested device audit, run `python3 tools/hr_audit.py /path/to/oura.db` where the database resides. It prints aggregate counts. Avoid concurrent BLE operations. Preserve pairing, history and recording modes.
- Test partial, empty and demo states. Cover checks should include both arrows, live acquisition, missing samples, workout conflicts and return to normal navigation.

## Verification

Run the checks relevant to the change from the project root. For new features, update the synthetic fixtures and relevant host and phone checks in the same change. Require expected outputs by release version so missing data cannot silently skip a test.

```sh
(cd backend && cargo test --workspace --locked)
python3 -B -m unittest discover -s tests
node tests/features.cjs
node tests/trends.cjs
node tests/workout.cjs
node tests/stress-periods.cjs
node tests/route-motion.cjs
tests/smoke.sh
```

- Build with `./build.sh` using the configured Podman SDK. Check RPM validation and the aarch64 artifact in dist/.
- Use `tests/phone-ui.sh root@phone dist/<candidate>.rpm` for an isolated candidate run. Substitute the configured SSH target and real package filename. `tests/phone-backend.sh root@phone` exercises the installed helper on synthetic data. Report which build was tested. Physical home-screen taps and real ring recordings need separate verification.

## Release workflow

When a release is requested, align CMakeLists.txt, rpm/harbour-oura.spec, its changelog and README.md. Check the diff and staged files for private data. Push the intended commit and publish a GitHub release tagged `vX.Y.Z` at that commit with the tested RPM and SHA256SUMS generated from inside dist/. Verify the published tag and asset hashes. For a requested installation, verify the transferred checksum, installed RPM version and application startup. Avoid interrupting an active workout or sync.
