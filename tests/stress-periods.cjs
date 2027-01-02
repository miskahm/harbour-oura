const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const format = {Array};
vm.runInNewContext(fs.readFileSync(__dirname + "/../qml/components/Format.js", "utf8")
    .replace(".pragma library", ""), format);
const periods = timeline => Array.from(format.stressPeriods(timeline), x => [x.state, x.start, x.end]);
assert.deepEqual(periods(null), []);
assert.deepEqual(periods([null,1,2,null]), []);
assert.deepEqual(periods([0,0,null,0,3,3,2,3,1,3]), [
    [0,0,2], [0,3,4], [3,4,6], [3,7,8], [3,9,10]
]);
assert.deepEqual(periods(Array(97).fill(0)), [[0,0,96]]);
console.log("Stress and recovery period boundaries passed");
