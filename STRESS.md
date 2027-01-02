# Daytime stress and Resilience

These experimental features run locally after sync. They describe patterns in recorded pulse and movement. They cannot identify emotional stress, diagnose illness or establish whether it is safe to exercise. No account, proprietary model, extra firmware switch or background Bluetooth session is required.

## Using Today

Wear the ring during the day and at night. In **Settings → Ring features**, check that daytime heart rate recording is available and enabled. Sync after sleep and during the day. The card displays the latest **recorded date**, which may be earlier than today. Tap a quarter-hour on the chart to inspect its state. Bar height and color distinguish Restored, Relaxed, Engaged and Stressed. A blank interval has no estimate. Totals represent classified intervals only.

Choose **Details and history** for all four durations, calibration progress and earlier dates with usable data in the last 14 calendar days. Resilience on each date uses only pairs completed by that morning. If there are insufficient observations, the app displays progress instead of a level. Missing dates do not count as zero stress.

## Reference and scope

The [Oura App Features index](https://support.ouraring.com/hc/en-us/sections/4415723869331-App-Features) links the following articles, each dated October 14, 2026 when reviewed.

- [Stress Management Hub](https://support.ouraring.com/hc/en-us/articles/45981884263571-Stress-Management-Hub) describes calibration and rolling data requirements.
- [Daytime Stress](https://support.ouraring.com/hc/en-us/articles/21205822135315-Daytime-Stress) describes awake, relatively inactive periods, personal baselines and quarter-hour updates using pulse, variability, motion and temperature.
- [Resilience](https://support.ouraring.com/hc/en-us/articles/25358829055251-Resilience) compares daytime load, daytime recovery and overnight recovery over two weeks. It describes an initial ten-day calibration and a minimum of five complete days in the recent window.

Oura describes these features for Gen3 or later with an active membership. The local implementation depends on the available ring streams. It does not include continuous updates, post-exercise attribution, a validated daytime skin temperature channel or Oura's proprietary classifiers. The following thresholds and formulas are local design choices. They have been tested with synthetic histories and have not been calibrated against Oura results.

## Daytime calculation

The [Rust implementation](backend/third_party/open_health/crates/oura-summary/src/stress.rs) uses the newest trusted event as its time reference and the current UTC offset for the entire history. A timezone change can shift historical calendar boundaries. The calculation is withheld for mixed ring histories or unreadable workout history.

1. Use the longest sleep window of at least three hours ending that day with an anchored or projected clock. Only complete quarter-hours after waking qualify. Recorded sleep, naps and minutes containing workout HR exclude the whole quarter-hour. Wakefulness is inferred, so an unrecorded nap can still affect estimates.
2. Require at least ten distinct minutes with positive recorded MET in the interval and no reading above 1.8 MET. Missing movement data never establishes inactivity.
3. For green LED packets (0x80), both neighboring intervals must have quality 1 and be 300–2000 ms. Skip duplicate packet timestamps. Never bridge bad beats or packet boundaries. At least 20 adjacent pairs and nonzero variability are required. The pulse estimate uses 60,000 divided by the mean pair midpoint in milliseconds. Variability is the root mean square of the within-packet differences. This is a short pulse-variability estimate. Overnight HRV, raw 0x60 intervals and 0x86 values do not enter it.
4. A baseline day needs four eligible windows with the first and last starts at least three hours apart. Compare each window against the medians of the daily medians from the preceding 21 calendar days. At least five earlier qualifying days are required. Today's data never enters today's baseline.
5. For pulse and variability ratios relative to their baselines, calculate `0.5 × ((pulseRatio − 1) / 0.10 + (1 − variabilityRatio) / 0.25)`. Values up to −0.65 are Restored, those above −0.65 and below 0.25 are Relaxed, those from 0.25 to below 1 are Engaged, and those at least 1 are Stressed. One sample window represents 15 estimated minutes, even though pulse recording covers only part of that time.

## Resilience calculation

Each qualifying day pairs with the main sleep ending the next calendar day. Sleep must start after the observed windows and have a local [Readiness sleep group](READINESS.md). Require ten such pairs in 35 days for calibration. In the most recent 14 days require five pairs that also have classified daytime windows and a Readiness recovery group. Longer gaps can trigger recalibration.

Each scored day carries equal weight. Stress load is the percentage of Stressed intervals plus half the Engaged percentage. Daytime recovery uses Restored plus half of Relaxed. Overnight recovery averages the following morning's sleep and recovery groups. The card shows these three means on a 0–100 scale. The local index is the rounded value of `(100 − load + daytimeRecovery + 2 × overnightRecovery) / 4`. Its five bands start at 0, 45, 60, 75 and 85 for Limited, Adequate, Solid, Strong and Exceptional respectively.

## Verification

Run the workspace tests and `tests/smoke.sh`. With a Jolla connected, pass the candidate RPM to `tests/phone-backend.sh` and `tests/phone-ui.sh`. The ten-night demo includes four states on the latest day and nine completed pairs. It intentionally shows Resilience calibration. Rust tests exercise the tenth pair, earlier-day isolation, expiration, sleep and workout exclusions, quality breaks, sparse motion and duplicate timestamps.
