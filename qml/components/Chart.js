.pragma library

// Shared chart palette/helpers (ES5 only for Qt 5.6 / V4).
// Palette follows open_health's dark "quiet ink" theme: neutral gray lines,
// semantic green/orange for good/bad, distinct hues for sleep stages.

var colors = {
    bg: "#131110",
    card: "#131110",
    chart: "#A8A195",
    ink: "#EFEBE2",
    ink2: "#CFC9BF",
    muted: "#A8A195",
    rule: "#2C2925",
    good: "#2EC48C",
    bad: "#E07A4A",
    alert: "#E06A4F",
    deep: "#5598E7",
    light: "#9EC5F4",
    rem: "#2EC48C",
    wake: "#EDA100"
};

function isNum(v) {
    return typeof v === "number" && isFinite(v);
}

function isObj(v) {
    return v !== null && typeof v === "object";
}

function numeric(arr) {
    var out = [];
    if (!arr || arr.length === undefined) {
        return out;
    }
    for (var i = 0; i < arr.length; i++) {
        if (isNum(arr[i])) {
            out.push(arr[i]);
        }
    }
    return out;
}

function mean(arr) {
    var vals = numeric(arr);
    if (vals.length === 0) {
        return null;
    }
    var sum = 0;
    for (var i = 0; i < vals.length; i++) {
        sum += vals[i];
    }
    return sum / vals.length;
}

function sum(arr) {
    var vals = numeric(arr);
    var total = 0;
    for (var i = 0; i < vals.length; i++) {
        total += vals[i];
    }
    return total;
}

function minMax(arr) {
    var vals = numeric(arr);
    if (vals.length === 0) {
        return null;
    }
    var lo = vals[0];
    var hi = vals[0];
    for (var i = 1; i < vals.length; i++) {
        if (vals[i] < lo) {
            lo = vals[i];
        }
        if (vals[i] > hi) {
            hi = vals[i];
        }
    }
    return { min: lo, max: hi };
}

function fmtNum(v, decimals) {
    if (!isNum(v)) {
        return "\u2014";
    }
    var d = isNum(decimals) ? decimals : 0;
    return v.toFixed(d);
}

function meanText(arr, decimals, unit) {
    var m = mean(arr);
    if (m === null) {
        return "\u2014";
    }
    return fmtNum(m, decimals) + (unit ? " " + unit : "");
}

function sumText(arr, decimals, unit) {
    var vals = numeric(arr);
    if (vals.length === 0) {
        return "\u2014";
    }
    return fmtNum(sum(vals), decimals) + (unit ? " " + unit : "");
}

function stageColor(code) {
    if (code === 1) {
        return colors.deep;
    }
    if (code === 2) {
        return colors.light;
    }
    if (code === 3) {
        return colors.rem;
    }
    return colors.wake;
}

function downsample(arr, maxPoints) {
    if (!arr || arr.length === undefined) {
        return [];
    }
    if (arr.length <= maxPoints || maxPoints < 2) {
        return arr;
    }
    var out = [];
    var step = (arr.length - 1) / (maxPoints - 1);
    for (var i = 0; i < maxPoints; i++) {
        out.push(arr[Math.round(i * step)]);
    }
    return out;
}

function pickStages(night, mode) {
    if (!isObj(night)) {
        return [];
    }
    if (mode === "steps") {
        if (night.stages_full && night.stages_full.length > 1) {
            return downsample(night.stages_full, 240);
        }
        if (night.stages_5min && night.stages_5min.length > 1) {
            return night.stages_5min;
        }
        if (night.stages && night.stages.length > 1) {
            return night.stages;
        }
    } else {
        if (night.stages_5min && night.stages_5min.length > 1) {
            return night.stages_5min;
        }
        if (night.stages && night.stages.length > 1) {
            return night.stages;
        }
        if (night.stages_full && night.stages_full.length > 1) {
            return downsample(night.stages_full, 192);
        }
    }
    return [];
}

// temp_span is the [start,end] coverage fraction inside the sleep window.
// The fixture sometimes carries [1,1]; treat non-increasing spans as full.
function validSpan(span) {
    if (span && span.length >= 2 && isNum(span[0]) && isNum(span[1])
            && span[0] >= 0 && span[1] <= 1 && span[1] > span[0]) {
        return [span[0], span[1]];
    }
    return [0, 1];
}

// Semantic tone for a delta; large deltas get good/bad colors, small stay neutral.
function tone(delta, goodWhenPositive, threshold) {
    if (!isNum(delta)) {
        return colors.chart;
    }
    var th = isNum(threshold) ? threshold : 8;
    if (Math.abs(delta) < th) {
        return colors.chart;
    }
    var isGood = delta >= 0 ? goodWhenPositive !== false : goodWhenPositive === false;
    return isGood ? colors.good : colors.bad;
}

function debtColor(state) {
    var s = state ? String(state).toLowerCase() : "";
    if (s === "none") {
        return colors.good;
    }
    if (s === "moderate") {
        return colors.bad;
    }
    if (s === "high") {
        return colors.alert;
    }
    return colors.chart;
}

function hmToMin(s) {
    if (!s) {
        return 0;
    }
    var parts = String(s).split(":");
    var h = parseInt(parts[0], 10);
    var m = parts.length > 1 ? parseInt(parts[1], 10) : 0;
    if (!isNum(h)) {
        h = 0;
    }
    if (!isNum(m)) {
        m = 0;
    }
    return h * 60 + m;
}

function pad2(v) {
    return (v < 10 ? "0" : "") + String(v);
}

// Hourly tick marks across a sleep window (handles crossing midnight).
function hourTicks(start, end) {
    var a = hmToMin(start);
    var b = hmToMin(end);
    if (b <= a) {
        b += 1440;
    }
    var span = Math.max(1, b - a);
    var first = Math.ceil(a / 60) * 60;
    var hours = Math.max(1, Math.round(span / 60));
    var step = hours > 9 ? 2 : 1;
    var out = [];
    var idx = 0;
    for (var t = first; t <= b; t += 60) {
        if (idx % step === 0) {
            out.push({
                label: pad2(Math.floor((t % 1440) / 60)),
                frac: (t - a) / span
            });
        }
        idx++;
    }
    return out;
}

// Parse a time-of-day hour (0..24) from "HH:MM".
function hourOf(s) {
    if (!s) {
        return null;
    }
    var h = parseInt(String(s).split(":")[0], 10);
    return isNum(h) ? h : null;
}
