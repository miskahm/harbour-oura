.pragma library

// Routes v1 exports minute precision in local time and active duration.
// Refuse ambiguous clock changes and use interior minutes only.
function firstMinute(row) {
    var date = row.date.split("-"), clock = row.time.split(":")
    var stamp = new Date(+date[0], +date[1] - 1, +date[2], +clock[0], +clock[1])
    if (!isFinite(stamp.getTime()) || stamp.getHours() !== +clock[0] ||
            stamp.getMinutes() !== +clock[1] || stamp.getDate() !== +date[2]) return null
    var ms = stamp.getTime()
    var before = new Date(ms - 86400000).getTimezoneOffset()
    var after = new Date(ms + row.ms + 86400000).getTimezoneOffset()
    if (before !== after) return null
    return Math.floor(ms / 60000) + 1
}

function compare(row, runs) {
    if (!runs || runs.length === 0 || !isFinite(row.ms) || row.ms < 60000 ||
            row.ms > 86400000) return null
    var start = firstMinute(row)
    if (start === null) return null
    var length = Math.floor(row.ms / 60000) - 1
    if (length < 1) return null
    var end = start + length
    var seen = 0, moving = 0, steps = 0
    // The helper emits sorted, non-overlapping UTC runs. Find the first
    // run ending after the start, including one spanning the boundary.
    var lo = 0, hi = runs.length
    while (lo < hi) {
        var mid = Math.floor((lo + hi) / 2)
        var candidate = runs[mid]
        if (candidate[0] + candidate[1] <= start) lo = mid + 1
        else hi = mid
    }
    for (var i = lo; i < runs.length; ++i) {
        var run = runs[i]
        if (run[0] >= end) break
        var count = Math.min(end, run[0] + run[1]) - Math.max(start, run[0])
        if (count <= 0) continue
        seen += count
        if (run[2] > 0) moving += count
        steps += count * run[2]
    }
    if (!seen) return null
    var out = { seen: seen, moving: moving, minutes: length, cadence: null }
    // A broad GPS plausibility gate suppresses incompatible motion estimates.
    // No steps are inferred for a ride or extrapolated across gaps.
    if (["Walk", "Hike", "Run"].indexOf(row.sport) < 0 ||
            length < 5 || seen !== length || moving < 0.8 * length) return out
    var cadence = steps / length
    var metersPerStep = row.meters * 60000 / row.ms / cadence
    if (metersPerStep >= 0.3 && metersPerStep <= (row.sport === "Run" ? 2.5 : 1.5))
        out.cadence = Math.round(cadence)
    return out
}

function pace(row) {
    if (!(row.meters >= 5 && row.ms > 0)) return ""
    if (row.sport === "Ride") return (row.meters * 3600 / row.ms).toFixed(1) + " km/h"
    var seconds = Math.round(row.ms / row.meters)
    return Math.floor(seconds / 60) + ":" + ("0" + seconds % 60).slice(-2) + " min/km"
}
