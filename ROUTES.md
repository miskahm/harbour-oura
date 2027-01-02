# Matching a Routes workout to ring movement

In [Routes](https://github.com/miskahm/harbour-routes), choose **Oura → Share workouts**. Sync the ring, open **Routes** in Oura and tap **Refresh**. The list shows distance, active duration, pace or cycling speed and how much movement data overlaps each workout. Share again after editing or deleting a workout.

A record with **Ring coverage 9/9 min · 9 active** means the ring reported usable data throughout nine interior minutes and all nine had movement of at least 2.5 MET. A gap means insufficient information. When available, **Est. steps/min** is a rough estimate from movement intensity. The ring does not count individual footfalls in this calculation.

## How matching works

- The v1 snapshot contains sport, local date, time to the minute, active milliseconds and distance in meters. Routes supplies the GPS distance. Pace uses active time divided by distance for a walk, hike or run. Rides show average speed. Below five meters or without positive duration, neither is shown.
- Oura compares the start at phone local time with a private index of UTC minutes from the last ten days of dated ring history. A minute contributes once. Missing minutes, values below 0.5 MET, multiple ring sources and demo mode cannot supply an estimate. An older sync may need refreshing.
- Routes rounds down the start to a minute and excludes pauses from duration. Oura skips the first minute and stops at the last full minute of that approximate interval. An active duration of ten minutes yields nine interior minutes. Pauses can shift the match away from the actual movement. Trips over 24 hours and starts near offset transitions are skipped. Share again after a time zone change.
- Walks, hikes and runs require at least five interior minutes with complete coverage and at least 80% active. Each observed minute contributes the same estimate as the daily summary, zero below 2.5 MET, 105 steps at 2.5 to below 7 MET and 150 at 7 MET or higher. These rules can mistake hand motion for steps. GPS speed divided by estimated cadence must imply 0.3 to 1.5 meters per step, or up to 2.5 for a run. Incompatible values hide the estimate. Rides never show step cadence.
- These local thresholds are engineering choices tested on synthetic data. Distance stays unchanged. No GPS positions, pause timestamps, heart rate or movement index are exchanged. No workout gets added back into daily steps or calories. Sharing writes unencrypted summaries in Documents/Routes that other apps with Documents access can read. Live HR recording uses the existing separate session-bus signal.

## Reference

Reviewed [Oura App Features](https://support.ouraring.com/hc/en-us/sections/4415723869331-App-Features). [Location Services for Activities](https://support.ouraring.com/hc/en-us/articles/4408888572179-Location-Services-for-Activities) (December 18, 2026) describes phone GPS during activities and estimates without GPS for some sports. [Steps and Activity](https://support.ouraring.com/hc/en-us/articles/360025576833-How-Oura-Measures-Steps-Activity) (December 14, 2026) describes accelerometer-based step patterns. Both cover Gen2 and require active membership for Gen3 or later. [Activity Heart Rate](https://support.ouraring.com/hc/en-us/articles/6321008135699-Activity-Heart-Rate) (December 18, 2026) requires Gen3 or later with membership. The local comparison needs shared Routes summaries and synced motion only. It cannot infer a missing GPS route or reproduce Oura's cadence model.

Host checks use `node tests/route-motion.cjs`, `tests/exchange.sh` and `tests/smoke.sh`. The phone UI harness also checks a temporary workout and demo isolation.
