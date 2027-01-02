const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
process.env.TZ = "Europe/Helsinki"
const R = {}
vm.runInNewContext(fs.readFileSync(__dirname + "/../qml/components/RouteMotion.js", "utf8")
                        .replace(".pragma library", ""), R)
const row = { date: "2026-12-24", time: "23:55", sport: "Run", ms: 600000, meters: 2000 }
const first = Date.UTC(2026, 11, 24, 21, 56) / 60000
assert.equal(R.firstMinute(row), first)
const full = [[first - 1, 1, 0], [first, 9, 150], [first + 9, 30, 0]]
assert.deepEqual({...R.compare(row, full)}, {minutes:9, seen:9, moving:9, cadence:150})
assert.equal(R.pace(row), "5:00 min/km")
assert.equal(R.pace({...row, sport:"Ride"}), "12.0 km/h")
assert.equal(R.pace({...row, meters:0}), "")
for (const override of [{sport:"Ride"}, {meters:0}, {meters:15000}, {ms:300000}])
    assert.equal(R.compare({...row, ...override}, full).cadence, null)
assert.equal(R.compare({...row, sport:"Walk", meters:800}, [[first, 9, 105]]).cadence, 105)
assert.equal(R.compare({...row, sport:"Hike", meters:700}, [[first, 9, 105]]).cadence, 105)
assert.equal(R.compare(row, [[first, 9, 0]]).cadence, null)
assert.equal(R.compare(row, [[first, 9, 0]]).moving, 0)
assert.deepEqual({...R.compare(row, [[first,3,150],[first+4,5,150]])},
                 {minutes:9, seen:8, moving:8, cadence:null})
assert.equal(R.compare(row, [[first-2,2,150]]), null)
assert.equal(R.compare(row, null), null)
assert.equal(R.compare(row, []), null)
assert.equal(R.compare({...row, ms:45000}, full), null)
assert.equal(R.firstMinute({...row,date:"2026-10-25",time:"03:30"}),null)
assert.equal(R.firstMinute({...row,date:"2026-03-29",time:"03:30"}),null)
// A late workout must not scan the preceding ten days for every row.
const history = Array.from({length: 14000}, (_, i) => [first - 14010 + i, 1, i % 2 ? 105 : 0])
history.push([first - 10, 19, 150])
let reads = 0
const indexed = new Proxy(history, {get(target, key) {
    if (key !== "length") ++reads
    return target[key]
}})
assert.equal(R.compare(row, indexed).cadence, 150)
assert.ok(reads < 25, "expected a bounded lookup, got " + reads)
console.log("Routes pace, UTC alignment, coverage, cadence and clock exclusions passed")
