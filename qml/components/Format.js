.pragma library

// Shared formatting/robustness helpers for harbour-oura QML.
// ES5 only (Qt 5.6 / V4). Pure functions, no QML/Theme dependencies.

// --- safe access -----------------------------------------------------------

function parseJson(s) {
    if (!s) {
        return ({});
    }
    try {
        var o = JSON.parse(s);
        if (o && typeof o === "object") {
            return o;
        }
    } catch (e) {
        console.warn("harbour-oura: JSON parse failed: " + e);
    }
    return ({});
}

function isNum(v) {
    return typeof v === "number" && isFinite(v);
}

function isObj(v) {
    return v !== null && typeof v === "object";
}

// Return v when it is a usable number, otherwise fallback.
function num(v, fallback) {
    if (isNum(v)) {
        return v;
    }
    return (typeof fallback === "number") ? fallback : null;
}

function obj(v) {
    if (isObj(v)) {
        return v;
    }
    return ({});
}

function arr(v) {
    if (v && v.constructor === Array) {
        return v;
    }
    return [];
}

// --- text formatting -------------------------------------------------------

function fmt(v, decimals) {
    if (!isNum(v)) {
        return "\u2014"; // em dash
    }
    var d = (typeof decimals === "number") ? decimals : 1;
    return v.toFixed(d);
}

function fmtInt(v) {
    if (!isNum(v)) {
        return "\u2014";
    }
    return String(Math.round(v));
}

function fmtSigned(v, decimals, suffix) {
    if (!isNum(v)) {
        return "\u2014";
    }
    var d = (typeof decimals === "number") ? decimals : 1;
    var s = (v > 0 ? "+" : "") + v.toFixed(d);
    return s + (suffix || "");
}

// in_bed_h is a float like 7.8 -> "7h 48m"
function fmtDurationHours(hours) {
    if (!isNum(hours) || hours <= 0) {
        return "\u2014";
    }
    var totalMin = Math.round(hours * 60);
    var h = Math.floor(totalMin / 60);
    var m = totalMin % 60;
    return h + "h " + (m < 10 ? "0" : "") + m + "m";
}

// minutes -> "1h 30m"
function fmtDurationMinutes(mins) {
    if (!isNum(mins) || mins <= 0) {
        return "0m";
    }
    var totalMin = Math.round(mins);
    var h = Math.floor(totalMin / 60);
    var m = totalMin % 60;
    if (h <= 0) {
        return m + "m";
    }
    return h + "h " + m + "m";
}

function scoreText(score) {
    if (!isObj(score)) {
        return "\u2014";
    }
    if (!isNum(score.score)) {
        return "\u2014";
    }
    return String(Math.round(score.score));
}

// sleep_debt.state -> short human text
function debtStateText(state, debtMin) {
    if (!state) {
        return "\u2014";
    }
    var s = String(state).toLowerCase();
    if (s === "none") {
        return "Balanced";
    }
    var label = s.charAt(0).toUpperCase() + s.slice(1);
    if (isNum(debtMin) && debtMin > 0) {
        label += " \u00b7 " + fmtDurationMinutes(debtMin);
    }
    return label;
}

// symptoms.status -> { text, colorIndex }
function symptomStatusText(status) {
    if (!status) {
        return "No data";
    }
    var s = String(status);
    if (s === "NO_SIGNS") {
        return "No signs of illness";
    }
    if (s === "MINOR_SIGNS") {
        return "Minor signs";
    }
    if (s === "MAJOR_SIGNS") {
        return "Major signs";
    }
    return s;
}

// --- hourly HR helpers -----------------------------------------------------

// scale [min, max] over hours array lows/highs for bar drawing
function hourScale(hours) {
    var lo = null;
    var hi = null;
    var i;
    var h;
    for (i = 0; i < hours.length; i++) {
        h = hours[i];
        if (!isObj(h)) {
            continue;
        }
        if (isNum(h.low) && (lo === null || h.low < lo)) {
            lo = h.low;
        }
        if (isNum(h.high) && (hi === null || h.high > hi)) {
            hi = h.high;
        }
    }
    if (lo === null) {
        lo = 40;
    }
    if (hi === null) {
        hi = 100;
    }
    if (hi - lo < 20) {
        var mid = (hi + lo) / 2;
        lo = mid - 10;
        hi = mid + 10;
    }
    lo = Math.floor(lo) - 2;
    hi = Math.ceil(hi) + 2;
    return { min: lo, max: hi };
}

function hourLabel(h) {
    if (!isObj(h)) {
        return "";
    }
    var hh = isNum(h.hour) ? h.hour : -1;
    var mm = isNum(h.minute) ? h.minute : 0;
    if (hh < 0) {
        return "";
    }
    var s = String(hh);
    if (s.length < 2) {
        s = "0" + s;
    }
    var m = String(mm);
    if (m.length < 2) {
        m = "0" + m;
    }
    return s + ":" + m;
}

function hourTicks(list, limit) {
    var out = [];
    if (!list || list.length === 0) {
        return out;
    }
    var count = Math.min(limit, list.length);
    for (var i = 0; i < count; i++) {
        var idx = count > 1 ? Math.round(i * (list.length - 1) / (count - 1)) : 0;
        if (!isObj(list[idx])) {
            continue;
        }
        out.push({
            label: hourLabel(list[idx]),
            frac: (idx + 0.5) / list.length
        });
    }
    return out;
}

// Evenly spaced clock ticks across a start/end minute window, e.g. ["07","11","15","19","23"].
function clockTicks(startMin, endMin, count) {
    var out = [];
    if (!isNum(startMin) || !isNum(endMin) || endMin <= startMin) {
        return out;
    }
    var n = (isNum(count) && count >= 2) ? count : 5;
    for (var i = 0; i < n; i++) {
        var frac = n > 1 ? i / (n - 1) : 0;
        var total = Math.round(startMin + (endMin - startMin) * frac);
        var h = Math.floor(total / 60) % 24;
        var m = total % 60;
        var hs = (h < 10 ? "0" : "") + h;
        var label = m === 0 ? hs : hs + ":" + (m < 10 ? "0" : "") + m;
        out.push({ label: label, frac: frac });
    }
    return out;
}

// --- overview/history helpers ---------------------------------------------

// Sorted keys of a plain object map; newest first when desc is true.
function sortedKeys(map, desc) {
    if (!isObj(map)) {
        return [];
    }
    var out = [];
    for (var k in map) {
        if (Object.prototype.hasOwnProperty.call(map, k)) {
            out.push(k);
        }
    }
    out.sort();
    if (desc) {
        out.reverse();
    }
    return out;
}

// Clamp an integer index into [0, max].
function clampIndex(i, max) {
    if (!isNum(i) || max < 0) {
        return 0;
    }
    if (i < 0) {
        return 0;
    }
    if (i > max) {
        return max;
    }
    return i;
}

// Oldest-to-newest series from the newest-first summary.nights array.
function nightSeries(nights, key) {
    var out = [];
    if (!nights || nights.length === undefined) {
        return out;
    }
    for (var i = nights.length - 1; i >= 0; i--) {
        var n = nights[i];
        if (isObj(n) && isNum(n[key])) {
            out.push(n[key]);
        }
    }
    return out;
}

// Find the night whose morning (wake_ymd) matches an activity day key.
function nightForWake(nights, ymd) {
    if (!nights || nights.length === undefined || !ymd) {
        return null;
    }
    for (var i = 0; i < nights.length; i++) {
        var n = nights[i];
        if (isObj(n) && (n.wake_ymd === ymd || n.ymd === ymd)) {
            return n;
        }
    }
    return null;
}

function symptomCopy(status) {
    if (!status) {
        return "No sleep recorded yet, so there is nothing to compare.";
    }
    var s = String(status);
    if (s === "NO_SIGNS") {
        return "Nothing unusual in last night's biomarkers.";
    }
    if (s === "MINOR_SIGNS") {
        return "A biomarker or two is drifting from your normal range.";
    }
    if (s === "MAJOR_SIGNS") {
        return "Several biomarkers are outside your normal range.";
    }
    return s;
}

function biomarkerValue(b) {
    if (!isObj(b) || !isNum(b.value)) {
        return "\u2014";
    }
    var d = (b.type === "TemperatureDeviation") ? 2 : (b.type === "AverageBreath" ? 2 : 0);
    return fmt(b.value, d);
}

function biomarkerReason(b) {
    if (!isObj(b) || !b.reason) {
        return "";
    }
    var s = String(b.reason).toLowerCase();
    return s;
}

// latest activity day key ("YYYY-MM-DD") from the activity_daily map
function latestActivityKey(dailyMap) {
    if (!isObj(dailyMap)) {
        return "";
    }
    var latest = "";
    for (var k in dailyMap) {
        if (Object.prototype.hasOwnProperty.call(dailyMap, k)) {
            if (k > latest) {
                latest = k;
            }
        }
    }
    return latest;
}

// Oldest-to-newest day keys of the activity_daily map.
function activityKeys(dailyMap) {
    return sortedKeys(dailyMap, false);
}

// One day's 15-min activity_profile array, or [] when absent.
function profileFor(summary, key) {
    if (!isObj(summary) || !isObj(summary.activity_profile) || !key) {
        return [];
    }
    return arr(summary.activity_profile[key]);
}

// Daily-value series from the activity_daily map (oldest first).
function dailySeries(dailyMap, field) {
    var out = [];
    var keys = activityKeys(dailyMap);
    for (var i = 0; i < keys.length; i++) {
        var day = dailyMap[keys[i]];
        if (isObj(day) && isNum(day[field])) {
            out.push(day[field]);
        }
    }
    return out;
}

// Numeric cumulative sleep-debt series from sleep_debt.days.
function debtSeries(sleepDebt) {
    var out = [];
    if (!isObj(sleepDebt)) {
        return out;
    }
    var days = arr(sleepDebt.days);
    for (var i = 0; i < days.length; i++) {
        if (isObj(days[i]) && isNum(days[i].cumulative_debt_min)) {
            out.push(days[i].cumulative_debt_min);
        }
    }
    return out;
}

// Median HR per hour across the hourly-HR history (for a sparkline).
function hourlyMedianSeries(hours) {
    var out = [];
    var list = arr(hours);
    for (var i = 0; i < list.length; i++) {
        if (isObj(list[i]) && isNum(list[i].median)) {
            out.push(list[i].median);
        }
    }
    return out;
}

// --- chart-friendly text/numbers ------------------------------------------

function fmtCount(v) {
    if (!isNum(v)) {
        return "\u2014";
    }
    var s = String(Math.round(v));
    var out = "";
    var count = 0;
    for (var i = s.length - 1; i >= 0; i--) {
        if (count > 0 && count % 3 === 0 && s.charAt(i) !== "-") {
            out = "," + out;
        }
        out = s.charAt(i) + out;
        count++;
    }
    return out;
}

// Steps for a compact stat block: "12.9" + "K" when >= 1000.
function stepsValue(v) {
    if (!isNum(v)) {
        return "\u2014";
    }
    if (v >= 1000) {
        return (v / 1000).toFixed(1);
    }
    return String(Math.round(v));
}

function stepsUnit(v) {
    return (isNum(v) && v >= 1000) ? "K" : "";
}

function kmOf(meters) {
    if (!isNum(meters)) {
        return null;
    }
    return meters / 1000;
}

function minutesToHours(mins) {
    if (!isNum(mins)) {
        return null;
    }
    return mins / 60;
}

// Summary stats for a 96-bucket MET-above-rest day profile.
function profileStats(profile) {
    var vals = [];
    var list = arr(profile);
    for (var i = 0; i < list.length; i++) {
        if (isNum(list[i])) {
            vals.push(list[i]);
        }
    }
    var out = {
        activeMin: 0,
        lightMin: 0,
        peak: null,
        average: null
    };
    if (vals.length === 0) {
        return out;
    }
    var total = 0;
    var peak = vals[0];
    for (var j = 0; j < vals.length; j++) {
        var v = vals[j];
        total += v;
        if (v > peak) {
            peak = v;
        }
        if (v >= 3.0) {
            out.activeMin += 15;
        } else if (v >= 1.0) {
            out.lightMin += 15;
        }
    }
    out.peak = peak;
    out.average = total / vals.length;
    return out;
}

function stageName(code) {
    if (code === 1) {
        return "Deep";
    }
    if (code === 2) {
        return "Light";
    }
    if (code === 3) {
        return "REM";
    }
    return "Awake";
}

// Group adjacent Stressed (3) and Restored (0) quarters. A gap, even a
// single null, ends the period. End is exclusive and may equal midnight.
function stressPeriods(timeline) {
    var periods = [];
    var slots = arr(timeline);
    for (var i = 0; i < Math.min(96, slots.length); ++i) {
        var state = slots[i];
        if (state !== 0 && state !== 3) continue;
        var last = periods[periods.length - 1];
        if (last && last.state === state && last.end === i) {
            last.end++;
        } else {
            periods.push({state:state, start:i, end:i + 1});
        }
    }
    return periods;
}
