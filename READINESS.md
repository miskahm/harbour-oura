# Local Readiness and activity detection

These experimental features run on the phone after sync. They need no account, proprietary model, continuous Bluetooth connection or additional firmware settings. Use them to explore trends. The scores are uncalibrated and cannot determine whether exercise is safe.

## What Oura documents

Oura's [Readiness Score](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) and [contributor guide](https://support.ouraring.com/hc/en-us/articles/360057791533-Readiness-Contributors) describe a December 2026 update. Recovery, sleep and body balance are the current groups. Previous-day activity, activity balance and sleep balance belong to the older score. The current guide also describes baselines, sleep after the overnight HR low and breathing disturbances. It does not publish an exact scoring formula.

Oura's [automatic activity detection guide](https://support.ouraring.com/hc/en-us/articles/360063022993-Automatic-Activity-Detection) describes motion classification, a ten-minute minimum and user review. It also mentions Readiness. We follow the more specific current contributor guide for scoring and keep movement suggestions separate.

## Using Today

Open **Readiness → Show contributors** to inspect the points behind each group. **Earlier** and **Later** browse scored nights by wake date. Check that date after a missed sync. Dashes indicate missing inputs or an unfinished baseline. A preliminary score can change as new contributors become available.

Under **Detected movement**, review the date, estimated start time, duration and intensity of each suggestion. Select an optional activity label before confirming. The options are walking, running, cycling, strength training, other and unspecified. The label is your own classification. Use **Confirm** or **Dismiss**, then **Show reviewed** to inspect or undo decisions. Change a confirmed label and tap **Save activity** to correct it. **Next** cycles through the list. A review labels an existing stretch of recorded movement. It never writes a second workout, adds calories, changes Readiness or starts live HR.

## Scoring rules in version 1

The [local implementation](backend/third_party/open_health/crates/oura-summary/src/readiness.rs) uses the longest dated sleep window of at least three hours per local wake date. It computes the baseline before inserting that date. Earlier dates are recomputed after late syncs. Missing days stay missing. A baseline is the median of available values for that particular metric in the **preceding 90 calendar days**.

Each contributor is clipped to 0–100. Contributors within a group have equal weight. Available groups are averaged using weights of 40 for recovery, 40 for sleep and 20 for body balance. Missing groups drop out of the denominator. The displayed score rounds only after averaging. A score needs at least two contributors, including one from recovery or sleep. It stays preliminary until all three groups and at least seven contributors are available.

These weights, penalties and minimums are our design choices. A point value for an individual contributor is a score, not the measurement in its original units.

| Contributor | Prior nights | Local calculation |
|---|---:|---|
| Resting HR | 7 | From 100, subtract 5 points per bpm more than 2 above baseline or 4 per bpm more than 8 below baseline. |
| HRV balance | 14 | Compare a weighted 14-day mean including this night with baseline. Today has weight 14, yesterday 13 and so on. Require seven measurements in that window. Subtract two points per percent below baseline. |
| Sleep after HR low | 0 | Count staged sleep after the [smoothed HR low](HEART_RATE.md#overnight-low-timing), excluding awake epochs. Six hours earns 100, with a linear scale below that. |
| Total sleep | 0 | Use the existing sleep duration score. After seven prior nights, average it with sleep minutes as a percentage of baseline, capped at 100. |
| Deep and REM sleep | 0 | Reuse the local sleep architecture score based on stage proportions. This is a proxy for restorative sleep. |
| Time awake | 0 | Reuse the sleep score for awake time after falling asleep. |
| Fragmentation | 14 | Count transitions from sleep to awake or from deep or REM to light per hour asleep. Subtract 15 points per extra transition per hour above baseline. |
| Skin temperature | 7 | Exclude sparse means. Subtract 60 points per °C of absolute deviation beyond 0.2 °C. |
| Breathing rate | 14 | Subtract 20 points per breath/min of absolute deviation beyond 0.5 breaths/min. |

Staging-dependent inputs need complete stages. The [sleep score implementation](backend/third_party/open_health/crates/oura-summary/src/sleep_score.rs) documents its sources. We do not infer breathing disturbances from mean oxygen saturation. Cycle, pregnancy and clinical adjustments are unsupported.

## Movement detection limits

The [detector](backend/third_party/open_health/crates/oura-summary/src/movement.rs) uses dated activity packets (0x50) from roughly the last ten days of ring history. Each bin represents an estimated minute. We place the final bin at the packet timestamp and work backward. Partial packet timing supports this assumption. Exact start times still need comparison with timed workouts.

A suggestion requires at least ten minutes at 3 metabolic equivalents (MET) or higher. Two shorter runs of three to nine minutes each can qualify together when separated by exactly one recorded minute above 1.5 MET. That lighter minute counts toward elapsed time and energy, never toward the minimum. Already qualifying runs keep their original start time. Missing minutes break a run. Repeated readings in a minute use the maximum for detection and daily activity totals. Only anchored or projected clock dates qualify. Mixed-device histories and failed workout lookups disable suggestions and workout estimates. An average of at least 6 MET labels the run vigorous. A run can cross midnight. Sleep overlap or any recorded workout HR minute in that interval suppresses the suggestion. A Routes session without HR samples may still overlap.

This approach may miss low-motion activities, split sessions with pauses or flag sustained everyday movement. It cannot reliably identify the sport. Reviews are keyed by UTC start time and kept in private settings, bounded to 256 entries. A changed start time after resync may produce a new suggestion. Reviewed items are visible while the corresponding interval remains in the detection window. Forgetting the ring clears decisions. Demo decisions remain in memory.

For validation, compare independent start and stop times with multiple walks, runs, rides, household tasks and sedentary periods. Record missed sessions, false suggestions and timing error separately. No equivalence to Oura's classifier or score is claimed.

## Steps and energy after a sync

Oura’s [Steps and Activity guide](https://support.ouraring.com/hc/en-us/articles/360025576833-How-Oura-Measures-Steps-Activity) was updated December 14, 2026. Its [Automatic Activity Detection](https://support.ouraring.com/hc/en-us/articles/360063022993-Automatic-Activity-Detection) and [Activity Heart Rate](https://support.ouraring.com/hc/en-us/articles/6321008135699-Activity-Heart-Rate) guides were updated December 18. Oura lists Gen2 for step tracking and activity detection. Gen3 or later with active membership also supports activity heart rate. Automatic activity HR depends on ten minutes of activity and at least 5% ring battery. Sailfish relies on synced movement and separately recorded Routes sessions and never starts live HR for an inferred bout.

**Step estimates.** Today shows the duration and most recent minute of synced movement data. The Activity cover shows its date and time. The ring batches activity minutes, so this time can lag a successful sync. If the timestamp stops advancing, keep the ring nearby, disconnect other phones and choose **Sync now**. If the timestamp advances while the estimate stays flat, the new minutes may all be below the intensity threshold. Short walks within a mostly stationary minute can be missed.

**Optional gait model.** With [both private files installed](README.md#experimental-step-counter), the app pairs 0x7e and 0x7f packets one ring tick apart and checks their resolved dates. The decoder expands each pair into three roughly ten-second windows. The counter combines reordered gait features with 0x47 motion. Each supported window contributes to the UTC minute containing its midpoint. Rounding carries fractions within a local day. The app considers the last ten calendar days of movement history, limited to 100,000 recent input packets. This local algorithm has not been validated against Oura’s app.

**One source per minute.** A minute with any usable gait window takes the sum of those windows, even when the sum is zero. Partial minutes are not extrapolated. Missing minutes, older history, unavailable workers and unmatched or mixed ring histories use the 0x50 intensity estimate where available. A day with both sources is marked mixed. Gait packets can arrive ahead of the intensity batch. Calories and training remain based on intensity. Routes cadence uses the selected step rate during minutes with intensity coverage.

**Intensity estimate.** The local heuristic credits 105 steps per minute from 2.5 to below 7 MET and 150 from 7 MET up. Cycling and swimming can produce false steps. Confirm either label under **Detected movement** to remove those estimated steps from the corresponding dates. Change the label or undo to restore them. Adjustments depend on matching the saved UTC start with a detected interval, including after the ten-day review window. A shifted interval or expired review can remove an adjustment. The app displays the sum after exclusions without rounding to hundreds. Distance assumes 0.762 m per step. These are rough proxies for steps and distance. Share a fresh snapshot to update Routes.

**Energy.** The app estimates active energy for each detected bout from observed minutes above 1.5 MET, multiplying the excess over 1 MET by body weight in kg and duration in hours. Weight comes from the same optional profile or default as the daily summary. For each of the latest twelve workout HR recordings lasting one minute to 24 hours, it counts movement data only during the recorded interval, including partial minutes. Movement coverage must reach 80% to display calories. Values below 0.5 MET are treated as unavailable for coverage. Missing minutes are never extrapolated. Movement coverage and heart rate coverage can differ. The app does not add either estimate to daily totals. Hide calories in Settings to suppress both.
