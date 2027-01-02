const assert = require("node:assert/strict");
const fs = require("node:fs");
const features = {};
require("node:vm").runInNewContext(fs.readFileSync(__dirname + "/../qml/components/Features.js", "utf8")
    .replace(".pragma library", ""), features);

function toggle(modes, changes, id) {
    return { ...features.toggle(modes, changes, id) };
}
const off = {3:0, 11:0, 4:0};
const on = {3:1, 11:1};
assert.deepEqual(toggle(off, {}, 3), on);
assert.deepEqual(toggle(on, {}, 11), {3:0, 11:0});
assert.deepEqual(toggle(off, on, 11), {});
assert.deepEqual(toggle(off, {4:1}, 3), {...on, 4:1});
assert.deepEqual(toggle(on, {}, 3), {3:0});
assert.deepEqual(toggle({3:0, 11:null}, {}, 3), {});
assert.deepEqual(toggle({3:2, 11:1}, {}, 11), {});
assert.deepEqual(toggle({4:null}, {}, 4), {});
assert.deepEqual(toggle({4:0}, {4:1}, 4), {});
console.log("Ring feature draft and dependency checks passed");
