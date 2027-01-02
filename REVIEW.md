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
