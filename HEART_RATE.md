# Heart rate on Sailfish

## Which clock controls each number?

| Source | Timing | How the app uses it |
| --- | --- | --- |
| Daytime green LED (`0x80`) | The ring schedules measurements. [Oura describes one minute every five minutes under favorable conditions](https://support.ouraring.com/hc/en-us/articles/4410656562579-Heart-Rate-Graph). | Decode the 11-bit interval, require quality 1 and 300–2000 ms, then use integer 60000 / interval. Gaps remain gaps. |
| Overnight (`0x5d`) | Each pair is an average BPM and RMSSD. The [decoder](backend/third_party/open_oura/crates/oura-protocol/src/events.rs) assigns five minutes. The packet body carries no explicit spacing. | Place the last pair at the packet timestamp and work backwards. Use the lowest positive interval average in the sleep window for RHR. |
| Live (`0x2f/0x28`) | Bluetooth notifications during a requested session. | Require validity 1. Hide the last number after ten seconds without a new sample. Save spot checks and workout samples separately. |
| Hourly chart | Local clock hours | Combine accepted daytime estimates, overnight averages and workout samples. The band is the 5th–95th percentile, with a median. Dense streams contribute more samples. |
| Sync | Launch, return after the cooldown, hourly while open or manual | Transfer stored events. No five-minute phone timer drives the LEDs. |

The latest synced BPM on the dashboard and hourly chart comes from the last accepted value in the newest dated green LED packet. The hourly bars omit ring readings when the ring clock cannot establish a date. A sync time alone cannot locate a measurement after an ambiguous reboot. Workout samples use the phone clock and do not replace the latest synced BPM.

[Official RHR reporting](https://support.ouraring.com/hc/en-us/articles/360025588793-Resting-Heart-Rate) describes ten-minute values. That alone cannot establish the ring packet cadence. The Sailfish [Vitals baseline](backend/third_party/open_health/crates/oura-summary/src/lib.rs) uses an exponential moving average of prior available values. The [sleep score](backend/third_party/open_health/crates/oura-summary/src/sleep_score.rs) separately compares RHR with the mean and spread of at least three earlier main sleep windows of three hours or longer. Neither implementation establishes equivalence to Oura Readiness.

## Quiet daytime windows

[Daytime stress and Resilience](STRESS.md) use a separate aggregate of adjacent quality-filtered green LED intervals within each packet. The calculation drops bad pairs and never connects packet boundaries. It does not replace displayed heart rate or overnight HRV.

## Workout recordings and zones

[Oura's Activity Heart Rate guide](https://support.ouraring.com/hc/en-us/articles/6321008135699-Activity-Heart-Rate) describes six zones and a default maximum based on age. Sailfish uses the six percentage bands. It requires a maximum entered in Settings and never infers one from the heart profile. Clear the maximum to hide zone information. Changing the maximum recalculates past zone times immediately.

| Zone | Percentage of the configured maximum |
| --- | --- |
| 0 | Below 50% |
| 1 | 50% to below 60% |
| 2 | 60% to below 70% |
| 3 | 70% to below 80% |
| 4 | 80% to below 90% |
| 5 | 90% or higher, including readings above the configured maximum |

Today shows up to 12 recent recordings within the hourly history period. Each recording covers the time between its first and last accepted readings. Average BPM is the arithmetic mean of the readings and peak BPM is the highest. The app counts each interval of 1–10 seconds toward the zone of the earlier sample. Longer intervals contribute no time. A single reading can show a BPM but cannot establish a duration. For example, a ten-minute span with one 20-second gap and otherwise continuous readings has 9 minutes 40 seconds of coverage.

Workout samples come from the Routes-triggered live stream. The app records a start marker on the first sample of each new stream. A pause, reconnection or hourly stream renewal may therefore produce several recordings for one outing. Device changes, backward timestamps and gaps over 60 seconds also split recordings. Older histories lack start markers, so brief pauses may be grouped together. A stop during a spot check or an empty recording adds no zone time.

[Oura's activity detection](https://support.ouraring.com/hc/en-us/articles/360063022993-Automatic-Activity-Detection) can include HR using its native recording support. The Sailfish [movement detector](READINESS.md#movement-detection-limits) estimates intensity from movement. It never fabricates workout BPM from motion, spot checks or raw beat packets. No new firmware modes are enabled. The Routes session bus contract and manual sharing format are unchanged.

## Overnight low timing

Vitals uses dated overnight averages from `0x5d`. For sleep windows of at least three hours, it requires at least 75% of the expected five-minute samples and rejects gaps of 30 minutes or more, including either edge. A sliding median uses three consecutive readings spaced five minutes apart with 30 seconds of tolerance. The first lowest median wins, timed at the middle sample. Flat or insufficient traces show no timing. This local heuristic leaves resting heart rate unchanged and does not produce a Readiness score.

The packet audit counts `0x86` samples and quality codes separately. Their interpretation remains unvalidated. Neither these packets nor `0x60` contribute to displayed heart rate.

## Raw interval validation

The `0x60` payload packs six 11-bit intervals and amplitudes into fourteen bytes. The decoder test exercises all 2,048 interval patterns in each slot using a separate encoder. This proves internal consistency only. Changing the bottom three bits moves the interval by at most 7 ms. For a 1000 ms interval that is less than half a BPM. A 1000 ms interval cannot become a 500 ms interval from that uncertainty alone. Packet alignment, high bits, signal artifacts and invalid beats still need independent checks.

Raw intervals have no per-beat quality bit. They stay out of displayed BPM and nightly RHR. The existing sleep staging and sleep-window logic can still use them as supporting evidence. Separate bit extraction can verify storage consistency. Validating timing and physiological accuracy requires independent evidence.

After overnight data is available, run `python3 tools/hr_audit.py /path/to/oura.db` where the database resides. It opens SQLite read-only and prints aggregates across all saved sessions. Compare counts before and after a sync to isolate new recordings. A zero count means the database has no matching packets. Check current modes separately with **Read from ring**.

| Recording | Audit output |
|---|---|
| Daytime pulse | `0x80` accepted intervals after quality and range filtering |
| Nightly HR and HRV | `0x5d` average pairs |
| Step motion | `gait_pairs` matches decoded `0x7e` and `0x7f` halves for the same ring one tick apart. Daily steps are estimated separately. |
| Exercise | `0x73` spectral peaks and `0x74` motion intensity. Routes uses the live stream. |
| Blood oxygen | `0x6f` oxygen percentages and `0x8b` optical ratios counted separately |
| PPG sampler | `0x81` raw optical samples |

For the exercise, oxygen, gait and PPG tags, `decoded` counts packets with the expected nonempty array. This does not validate physiological accuracy.

For raw packets it compares summed intervals with adjacent timestamp deltas under an end-stamp hypothesis. Gaps and packet boundaries can invalidate that assumption. Check uninterrupted windows against synchronized green estimates, overnight averages and an independently timed reference before promoting raw BPM. Compare `0x5d` packet spacing against the number of packed pairs across several complete nights before changing the five-minute assumption.

## Workout behavior

[Oura distinguishes live checks](https://support.ouraring.com/hc/en-us/articles/4410651298963-Live-Heart-Rate) from [activity measurements](https://support.ouraring.com/hc/en-us/articles/6321008135699-Activity-Heart-Rate). The [upstream feature notes](https://github.com/Th0rgal/open_oura/blob/main/docs/ring-features.md) describe the step-motion dependency. Check both modes on your own ring before changing them. The library has start/stop commands, but the exercise traces are inferred frequency peaks. We do not present those peaks as verified BPM. Only an explicit change from Ring features or the CLI alters the exercise setting.

Routes requests [D-Bus activation](https://docs.sailfishos.org/Reference/Core_Areas_and_APIs/Apps_and_MW/Lipstick/Launchers/). Oura watches ownership of the Routes session name. A manual stop suppresses retries until Routes drops and reacquires the name. The controller checks every ten seconds while recording, defers during other ring work, and retries on failure. After 75 seconds without a first result or 45 seconds without another result it ends the helper. Before streaming, the helper reads the current daytime mode. Normal termination requests that same mode and unsubscribes. A hung helper has a three-second shutdown deadline. The live protocol can miss beats during motion, acquisition and reconnection. Workout monitoring requires a running Oura process and Bluetooth range. Phone-free native exercise recording remains unverified.

## Quiet waking pulse

On Today, the Heart rate card shows the latest qualifying date, low and high sampled averages and the start time of each 15-minute window. Open **Quiet pulse history** to see earlier qualifying dates in the last 14 days of data. The personal comparison, when available, uses the median of daily quiet heart rates from the [daytime stress baseline](STRESS.md) over at least five qualifying earlier days in the previous 21. These are experimental observations after sync. They cannot establish a sustained high or low heart rate and provide no clinical alerts.

[Oura's Heart Rate Graph](https://support.ouraring.com/hc/en-us/articles/4410656562579-Heart-Rate-Graph) (October 14, 2026) describes Gen3 or later with membership, low movement, temperature constraints, one minute of daytime recording every five minutes and possible half-hour gaps. The following coverage rules are local choices.

- Require a trusted single-ring history, a dated main sleep, waking readings and a finished quarter without recorded sleep or workout HR. All 15 minutes must have movement data and all recorded METs must be between 0.5 and 1.5.
- Within each five-minute bin, use distinct dated green LED packet timestamps. At least 80% of intervals must pass the quality and range filter, with 20–120 seconds of accepted intervals and packet timestamps spanning at least 15 seconds. Divide 60,000 by the mean accepted interval in milliseconds.
- Average the rates of at least two such bins equally, requiring their combined packet times to span four minutes or more. At least two qualifying quarters on the same day are required for a range. Sparse observations stay missing. Synthetic tests exercise these gates. Real-world measurement accuracy remains unverified.

## Weekly change and daily activity

[Using Trends](https://support.ouraring.com/hc/en-us/articles/360055983614-Using-Trends) (December 15, 2026) and [How Oura Measures Steps and Activity](https://support.ouraring.com/hc/en-us/articles/360025576833-How-Oura-Measures-Steps-Activity) (December 14, 2026) cover Gen2 and Gen3 or later with membership. The local estimates work offline.

- In **Browse trends**, fitted weekly change is seven times the least-squares daily slope. The selected period must have at least five observations, at least half the days recorded and observations spanning two thirds of the period. Gaps retain their calendar spacing. Clock times are excluded to avoid midnight artifacts. This describes the selected history without forecasting.
- Oura describes 1–1.5 MET as sedentary. The local daily active calorie estimate now counts only minutes above 1.5 MET, using excess over 1 MET multiplied by weight in kilograms and divided by 60. Total calories add the daily resting estimate. Session estimates keep separate accounting for lighter intervals, with no second addition to daily totals.
