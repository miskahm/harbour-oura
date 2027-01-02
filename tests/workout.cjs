const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const W = {};
vm.runInNewContext(fs.readFileSync(__dirname + "/../qml/components/Workout.js", "utf8")
    .replace(".pragma library", ""), W);
assert.equal(W.zone(120, 0), -1);
assert.equal(W.zone(0, 180), -1);
for (let i = 1; i <= 5; i++) {
    const cut = (i + 4) * 20;
    assert.equal(W.zone(cut - 1, 200), i - 1);
    assert.equal(W.zone(cut, 200), i);
}
assert.equal(W.zone(220, 200), 5);
assert.equal(W.zone(91, 183), 0);
assert.deepEqual(Array.from(W.distribution({99:2,100:1,102:3,200:6},200)), [2,4,0,0,0,6]);
assert.equal(W.duration(580), "9m 40s");
console.log("Workout zones and duration passed");
