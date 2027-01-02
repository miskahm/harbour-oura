# Oura review after 0.16.0

The dashboard and hourly chart now use the last valid BPM in a dated green LED packet. A demo packet previously displayed 67 BPM on the dashboard and 66 BPM on the chart. The smoke test checks that both the value and timestamp agree. Raw 0x60 intervals remain excluded.

Workout energy requires a known ring serial matching the single synced event source. Two recent recordings starting in the same second cannot share an energy estimate because the UI looks up calories by start time. The helper omits that estimate. Only matching recordings contribute workout exclusions to stress and movement analysis.

The controller applies saved step corrections before serializing a summary and skips recalculation when a review leaves step exclusions unchanged. Routes uses binary search to locate the first overlapping movement interval. The helper also searches sorted clock anchors and reboot times and resolves each green packet once.

## Reproducing the clock benchmark

Build both host helpers in release mode and run the following from the project root.

```sh
python3 -B tests/hourly-benchmark.py --clock-history /path/to/before /path/to/after
```

The synthetic database contains 90,001 events including 751 clock anchors. Each command runs once to warm up and five times for measurement. The test compares results after removing generation time and device freshness. The first and last BPM in each packet agree to isolate lookup performance.

| Host command | 0.16.0 median | Revised median |
|---|---:|---:|
| Seven-day hourly HR | 418.8 ms | 79.9 ms |
| Summary | 422.7 ms | 96.5 ms |

These are host measurements. Phone tests check functionality with synthetic data.

# Oura 0.7.0 review

## Findings and fixes

| Area | Finding | Change |
|---|---|---|
| Native recording | The app could read ring modes but offered no settings. | Added an authenticated read and apply path with six allowed feature IDs. It checks the complete batch before writing and reads back each change. |
| Exercise sensing | Disabling step motion first could leave exercise sensing without its prerequisite. | Stage both changes visibly. Enable step motion first and disable exercise first. Stop on a missing acknowledgement or a readback mismatch. |
| Bluetooth | The first matching response type could belong to another feature. Each query also waited out a quiet window. | Match the response type and feature ID and finish as soon as the correct response arrives. |
| Live readings | Ending a session always requested automatic daytime monitoring. | Read the prior mode and restore it during cleanup, including cancellation. Reject an unknown or busy starting mode. |
| Process lifecycle | A failed child launch could leave the queue busy. Repeated history-window taps could queue redundant work. | Release failed tasks, cap buffered output and keep only the latest pending history window. |
| Storage and privacy | Helper diagnostics could enter the persistent log. Re-pairing rewrote an existing key. | Drop raw helper diagnostics, limit the log to roughly 512 KiB, restrict local file permissions, mask imported keys and reuse existing key files. |
| Chart memory | Each hourly refresh loaded all decoded JSON and every workout reading. | Build the clock from ordered timestamps and anchors, keep only HR packets and stream workout rows into the histogram. Preserve reboot boundaries and anchor order. |
| UI | Silica switch highlights crossed the left edge in the first phone test. | Inset all six switches. The final phone layout run reported zero overflows, truncated buttons or invalid text. |

## Performance

The Linux host test uses the demo history plus 200,000 motion events and 50,000 workout readings. A warmup precedes five timed runs per release. The seven-day chart output matched byte for byte. One run measured 87.6 ms before and 68.0 ms after, with sampled process high-water marks of 39.3 and 10.8 MiB. These numbers describe the host helper only. Full sleep analysis still reads the complete decoded history.

Run `python3 tests/hourly-benchmark.py BEFORE_HELPER AFTER_HELPER` with release binaries from the same host. The benchmark requires Linux procfs and cached Cargo dependencies.

## Verification and limits

- The Rust workspace passed 310 tests. Two optional reference tests were ignored. Clippy completed with warnings in vendored code, largely numerical precision and style. Reference-model coefficients were left intact.
- The helper smoke tests, controller tests on a private D-Bus session, Routes privacy checks, trend and feature switch tests, and three optional CVA input tests passed.
- The aarch64 RPM build and package checks passed. The isolated phone harness exercised demo and empty data, settings persistence, pairing recovery, the cover and the new page. The real ring supplied six modes. Staging exercise HR selected step motion too. Discard cleared both pending changes.
- Hardware writes were tested with a simulated transport. Different firmware may reject a supported ID. Multiple settings are separate writes, so a failed batch can leave earlier changes applied. Read the ring again after a failure.
- The review covered the app, helper, storage and analysis paths, packaging, and companion integration. It did not independently validate the bundled physiological models, overnight packet cadence, or phone-free exercise sensing.
