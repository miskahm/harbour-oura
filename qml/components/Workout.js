.pragma library

// Keep the exact ratio for classification. Rounding before comparison could
// move a sample just under a threshold into the next zone.
function zone(bpm, maximum) {
    if (!(maximum > 0) || !(bpm > 0)) return -1;
    return Math.max(0, Math.min(5, Math.floor(10 * bpm / maximum) - 4));
}

function distribution(seconds, maximum) {
    var result = [0, 0, 0, 0, 0, 0];
    if (!seconds || !(maximum > 0)) return result;
    Object.keys(seconds).forEach(function(key) {
        var index = zone(Number(key), maximum);
        if (index >= 0 && seconds[key] > 0) result[index] += seconds[key];
    });
    return result;
}

function duration(seconds) {
    var s = Math.max(0, Math.round(seconds || 0));
    return Math.floor(s / 60) + "m " + (s % 60) + "s";
}
