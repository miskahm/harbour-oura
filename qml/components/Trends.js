.pragma library

// Calendar arithmetic in UTC keeps local date labels intact across DST.
var dayMs = 86400000;

function dayNumber(date) {
    if (typeof date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return NaN;
    var parts = date.split("-");
    var time = Date.UTC(+parts[0], +parts[1] - 1, +parts[2]);
    return new Date(time).toISOString().slice(0, 10) === date ? time / dayMs : NaN;
}

function dateLabel(day) {
    return new Date(day * dayMs).toISOString().slice(0, 10);
}

function number(value) {
    return typeof value === "number" && isFinite(value);
}

// One main sleep per wake date. Prefer the longest measured sleep over naps.
function calendar(nights, activity) {
    var rows = {};
    var last = null;
    function row(date) {
        var day = dayNumber(date);
        if (!number(day)) return null;
        if (last === null || day > last) last = day;
        if (!rows[day]) rows[day] = {};
        return rows[day];
    }
    for (var i = 0; i < nights.length; ++i) {
        var night = nights[i];
        if (!night) continue;
        var entry = row(night.wake_ymd);
        if (!entry) continue;
        var minutes = night.metrics && night.metrics.asleep_min;
        if (entry.night && (!number(minutes) || minutes <= entry.duration)) continue;
        entry.night = true;
        entry.start = clockMinutes(night.start);
        entry.end = clockMinutes(night.end);
        entry.duration = number(minutes) ? minutes : -1;
        entry.sleep = minutes;
        entry.score = night.sleep_score && night.sleep_score.score;
        entry.hrv = night.hrv_ms;
        entry.rhr = night.rhr;
        entry.breath = night.breath_rate;
        entry.temp = night.skin_temp;
        entry.oxygen = night.spo2_mean;
        entry.efficiency = night.efficiency;
        entry.deep = night.deep_pct;
        entry.rem = night.rem_pct;
        entry.light = night.light_pct;
        entry.inBed = number(night.in_bed_h) ? night.in_bed_h * 60 : null;
        var metrics = night.metrics || {};
        entry.latency = metrics.sol_min;
        entry.awake = metrics.waso_min;
        entry.fragmentation = metrics.frag_index;
        entry.awakenings = metrics.awakenings;
    }
    Object.keys(activity || {}).forEach(function(date) {
        var entry = row(date);
        if (!entry || !activity[date]) return;
        entry.steps = activity[date].steps;
        entry.energy = activity[date].active_kcal;
        entry.total = activity[date].total_kcal;
        var distance = activity[date].distance_m;
        entry.distance = number(distance) ? distance / 1000 : null;
    });
    var keys = Object.keys(rows).map(Number);
    return { rows: rows, last: last, first: keys.length ? Math.min.apply(null, keys) : null };
}

function period(data, end, days, key, goal) {
    var values = [], total = 0, count = 0, hits = 0;
    for (var day = end - days + 1; day <= end; ++day) {
        var entry = data.rows[day];
        var value = entry && entry[key];
        values.push(number(value) ? value : null);
        if (!number(value)) continue;
        total += value;
        ++count;
        if (key === "steps" && value >= goal) ++hits;
    }
    var mean = count ? total / count : null;
    if (key === "start" || key === "end") mean = clockMean(values);
    return { values: values, count: count, hits: hits, mean: mean };
}

// A linear average would put 23:55 and 00:05 at noon.
function clockMean(values) {
    var x = 0, y = 0;
    for (var i = 0; i < values.length; i++) {
        if (!number(values[i])) continue;
        var angle = values[i] * Math.PI / 720;
        x += Math.cos(angle);
        y += Math.sin(angle);
    }
    if (Math.abs(x) + Math.abs(y) < 1e-8) return null;
    return (Math.round(Math.atan2(y, x) * 720 / Math.PI) + 1440) % 1440;
}

function clockLabel(minutes) {
    return ("0" + Math.floor(minutes / 60)).slice(-2) + ":" + ("0" + minutes % 60).slice(-2);
}

function barValue(key, value) {
    // Bedtime chart begins at noon to keep the midnight crossing continuous.
    return key === "start" && number(value) ? (value + 720) % 1440 : value;

}

// Compare consecutive main nights only. A 23:55 to 00:05 change is ten minutes.
function clockMinutes(time) {
    if (typeof time !== "string" || !/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) return null;
    return Number(time.slice(0, 2)) * 60 + Number(time.slice(3));
}

function clockDifference(a, b) {
    var diff = Math.abs(a - b);
    return Math.min(diff, 1440 - diff);
}

function sleepTiming(data) {
    var nights = 0, pairs = 0, start = 0, end = 0, prev = null;
    for (var day = data.last - 13; day <= data.last; day++) {
        var row = data.rows[day];
        if (!row || !number(row.start) || !number(row.end)) {
            prev = null;
            continue;
        }
        nights++;
        if (prev) {
            start += clockDifference(prev.start, row.start);
            end += clockDifference(prev.end, row.end);
            pairs++;
        }
        prev = row;
    }
    return { nights: nights, pairs: pairs, bedtime: pairs ? Math.round(start / pairs) : null,
             wake: pairs ? Math.round(end / pairs) : null };
}

// Least-squares change per week. Keep calendar distance across gaps and
// require observations near both ends, excluding circular clock readings.
function weeklyChange(values, key) {
    if (key === "start" || key === "end" || values.length < 7) return null;
    var n = 0, x = 0, y = 0, xx = 0, xy = 0, first = -1, last = -1;
    for (var i = 0; i < values.length; i++) {
        if (!number(values[i])) continue;
        if (first < 0) first = i;
        last = i;
        n++;
        x += i;
        y += values[i];
        xx += i * i;
        xy += i * values[i];
    }
    if (n < 5 || 2 * n < values.length || 3 * (last - first) < 2 * (values.length - 1))
        return null;
    return 7 * (n * xy - x * y) / (n * xx - x * x);
}
