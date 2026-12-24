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
