# Training load and quiet periods

After syncing, open **Today → Training load**. The first date is the latest dated ring record. It can be earlier than today. A partial day shows the minutes observed. **Compare weeks** shows four seven-day periods in reverse order ending the day before that date. Dates use the current dashboard time offset, including for earlier weeks.

## How to read the points

A moderate minute (3 to below 6 MET) adds one point. A vigorous minute (6 MET or more) adds two. For example, 40 moderate minutes and 30 vigorous minutes add up to 100 points. This includes movement outside recorded workouts. The estimate uses the ring's minute-level metabolic equivalent (MET) series, so a recorded Routes workout never adds another copy. It can miss exercise with little hand movement. Use the points to compare your own recorded movement over time. They cannot establish fitness or readiness to exercise.

The helper uses dated activity packets from one ring. It ignores readings outside 0.5–38.2 MET, keeps the higher intensity when readings overlap in one minute, and counts a light minute toward coverage only. No observation gives a blank result. Zero points means that no recorded minute reached moderate intensity. Coverage measures data availability and does not prove wear.

- Each day needs at least 600 distinct recorded minutes to count toward a week. Each week needs all seven days to show its total. Missing minutes can still lower the total.
- Your usual week is seven times your mean daily points, rounded to the nearest point. It requires 14 qualifying days in the 21 days before the most recent seven-day period. That period and the latest date never influence their own reference. The card shows progress until the reference is available.

## Stress and recovery periods

Open **Today → Daytime stress → Details and history**. **Quiet periods** lists the start, exclusive end and duration of each Stressed or Restored period. Consecutive 15-minute intervals in the same state form one period. Another state, a gap or midnight ends it. Earlier dates use their own timeline. See [Daytime stress and Resilience](STRESS.md) for the quiet measurement, sleep, workout and personal baseline requirements.

## Scope and sources

The [Oura App Features index](https://support.ouraring.com/hc/en-us/sections/4415723869331-App-Features) links the following features for Gen3 or later with active membership.

- [Cardio Effort](https://support.ouraring.com/hc/en-us/articles/56501216764819-Cardio-Effort), updated October 28, 2026, describes personalized weekly workout intensity and duration based on heart rate, a 14-day calibration and an estimated fallback for poor or absent heart rate.
- [Daytime Stress](https://support.ouraring.com/hc/en-us/articles/21205822135315-Daytime-Stress), updated October 14, 2026, describes a personal baseline after at least five days of wear and quarter-hour updates during quiet waking periods. Sleep and movement can leave gaps.

Sailfish computes these experimental summaries locally without an account or proprietary model. The activity points, coverage rules and grouping algorithm are independent choices. No equivalence to Oura scores or validation against personal recordings is established.

Run the Rust training tests with `(cd backend && cargo test --locked -p oura-summary training)` and the grouping tests with `node tests/stress-periods.cjs`. The smoke test checks synthetic week totals. The isolated phone harness expands both cards in demo mode.
