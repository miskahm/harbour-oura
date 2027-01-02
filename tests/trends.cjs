const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const T = {};
vm.runInNewContext(fs.readFileSync(__dirname + "/../qml/components/Trends.js", "utf8")
    .replace(".pragma library", ""), T);

const demo = require("../qml/fixtures/demo_summary.json");
const data = T.calendar(demo.nights, demo.activity_daily);
assert.equal(T.dateLabel(data.last), "2026-12-24");
const steps = T.period(data, data.last, 7, "steps", 10000);
assert.equal(steps.count, 7);
assert.equal(steps.hits, 5);
assert.equal(steps.mean, 64500 / 7);
assert.equal(T.period(data, data.last - 7, 7, "steps", 10000).count, 3);
assert.equal(T.period(data, data.last, 30, "sleep", 0).count, 10);

const sparse = T.calendar([
    {wake_ymd: "2024-03-01", metrics: {asleep_min: 445}, hrv_ms: 54},
    {wake_ymd: "2024-03-01", metrics: {asleep_min: 20}, hrv_ms: 63},
    {wake_ymd: "2024-02-30", hrv_ms: 1},
    {wake_ymd: "unknown", hrv_ms: 2}
], {"2024-02-28": {steps: 0}, "2024-03-01": {steps: 500}});
assert.equal(T.dateLabel(sparse.last - 1), "2024-02-29");
assert.equal(T.period(sparse, sparse.last, 7, "hrv", 0).mean, 54);
const period = T.period(sparse, sparse.last, 3, "steps", 500);
assert.deepEqual(Array.from(period.values), [0, null, 500]);
assert.equal(period.mean, 250);
assert.equal(period.hits, 1);
assert.equal(T.period(sparse, sparse.last, 3, "oxygen", 0).mean, null);
assert.equal(T.calendar([], null).last, null);
const timing = T.sleepTiming(T.calendar([
    {wake_ymd:"2026-03-30", start:"00:05", end:"07:30"},
    {wake_ymd:"2026-03-29", start:"23:55", end:"07:00"},
    {wake_ymd:"2026-03-27", start:"21:30", end:"06:30"},
    {wake_ymd:"2026-03-26", start:"24:30", end:"06:30"},
    {wake_ymd:"2026-03-16", start:"21:30", end:"06:30"}
], {}));
assert.equal(timing.nights, 3);
assert.equal(timing.pairs, 1);
assert.equal(timing.bedtime, 10);
assert.equal(timing.wake, 30);
assert.equal(T.sleepTiming(T.calendar([], {})).bedtime, null);
assert.equal(T.sleepTiming(data).pairs, 9);
assert.equal(T.clockMean([1435, null, 5]), 0);
assert.equal(T.clockMean([0, 720]), null);
assert.equal(T.clockLabel(5), "00:05");
const date = "2026-02-01";
const full = T.calendar([{wake_ymd: date, start:"23:50", end:"07:30",
    metrics:{asleep_min:430, sol_min:10, waso_min:20, frag_index:2, awakenings:3},
    sleep_score:{score:80}, hrv_ms:40, rhr:55, breath_rate:14, skin_temp:33,
    spo2_mean:98, efficiency:93, deep_pct:20, rem_pct:25, light_pct:55, in_bed_h:7.5
}], {[date]:{steps:5000, active_kcal:190, total_kcal:1800, distance_m:3500}});
const expected = {start:1430, end:450, sleep:430, latency:10, awake:20, fragmentation:2,
    awakenings:3, score:80, hrv:40, rhr:55, breath:14, temp:33, oxygen:98, efficiency:93,
    deep:20, rem:25, light:55, inBed:450, steps:5000, energy:190, total:1800, distance:3.5};
for (const [key, value] of Object.entries(expected)) {
    const year = T.period(full, full.last, 365, key, 10000);
    assert.equal(year.count, 1, key);
    assert.equal(year.mean, value, key);
}
assert.equal(T.weeklyChange([0, 1, null, 3, null, 5, 6], "steps"), 7);
assert.equal(T.weeklyChange([7, 6, 5, 4, 3, 2, 1], "hrv"), -7);
assert.equal(T.weeklyChange([2, 2, 2, 2, 2, 2, 2], "rhr"), 0);
assert.equal(T.weeklyChange([0, 1, 2, 3, 4, 5, 6], "start"), null);
assert.equal(T.weeklyChange([0, 1, null, null, null, 5, 6], "steps"), null);
assert.equal(T.weeklyChange([0, 1, 2, 3, 4, null, null, null, null], "steps"), null);
assert.equal(T.weeklyChange(Array(30).fill(null), "steps"), null);
console.log("Trend tests passed");
