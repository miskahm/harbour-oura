#!/usr/bin/env bash
# Host-side smoke test for oura-sailfish-helper and the bundled demo fixtures.
# Usage: tests/smoke.sh [path-to-helper-binary]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/backend"
export CARGO_TERM_COLOR=never

if [ "${1:-}" != "" ]; then
    HELPER="$1"
else
    cargo build -q --release -p oura-sailfish-helper
    HELPER="$ROOT/backend/target/release/oura-sailfish-helper"
fi

TMP="$(mktemp -d /tmp/oura-smoke.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

# Seed a synthetic DB and regenerate fixtures into a temp dir.
cargo run -q -p oura-sailfish-helper --example seed_demo -- "$TMP/oura.db" "$TMP/fixtures" >/dev/null 2>"$TMP/seed.err" || {
    cat "$TMP/seed.err" >&2
    echo "FAIL: seed_demo failed" >&2
    exit 1
}

run_ok() {
    local name="$1"; shift
    # A full summary can exceed the kernel's single-argument limit.
    local out="$TMP/$name.json"
    "$HELPER" "$@" >"$out" 2>"$TMP/stderr" || {
        echo "FAIL: $name exited non-zero" >&2
        cat "$TMP/stderr" >&2
        exit 1
    }
    python3 - "$name" "$out" <<'PY'
import json, sys
name, out = sys.argv[1], open(sys.argv[2]).read()
try:
    doc = json.loads(out)
except Exception as e:
    print(f"FAIL: {name}: stdout is not valid JSON: {e}\n{out[:500]}", file=sys.stderr)
    sys.exit(1)
if doc.get("ok") is not True:
    print(f"FAIL: {name}: ok != true: {out[:500]}", file=sys.stderr)
    sys.exit(1)
PY
    echo "ok   $name"
}

run_err() {
    local name="$1"; expected_code="$2"; shift 2
    local out
    set +e
    out="$("$HELPER" "$@" 2>"$TMP/stderr")"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        echo "FAIL: $name expected non-zero exit, got 0: $out" >&2
        exit 1
    fi
    python3 - "$name" "$expected_code" "$out" <<'PY'
import json, sys
name, expected, out = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    doc = json.loads(out)
except Exception as e:
    print(f"FAIL: {name}: stdout is not valid JSON: {e}\n{out[:500]}", file=sys.stderr)
    sys.exit(1)
if doc.get("ok") is not False:
    print(f"FAIL: {name}: ok != false: {out[:500]}", file=sys.stderr)
    sys.exit(1)
err = doc.get("error") or {}
if not err.get("message"):
    print(f"FAIL: {name}: missing error.message", file=sys.stderr)
    sys.exit(1)
if expected and err.get("code") != expected:
    print(f"FAIL: {name}: expected code {expected}, got {err.get('code')}", file=sys.stderr)
    sys.exit(1)
PY
    echo "ok   $name"
}

run_ok version version
run_ok summary summary --db "$TMP/oura.db" --tz-offset 2
run_ok hourly-hr hourly-hr --db "$TMP/oura.db" --tz-offset 2 --days 7
run_err unknown-command bad_args frobnicate
run_err summary-missing-db "" summary --db "$TMP/does-not-exist.db"
run_err sync-missing-key "" sync --address aa:bb --key-file "$TMP/no.key" --db "$TMP/x.db"

# Verify the important shape of summary and hourly HR output.
python3 - "$TMP/summary.json" "$TMP/hourly-hr.json" "$HELPER" <<'PY'
import json, sys
summary = json.load(open(sys.argv[1]))["data"]
hourly = json.load(open(sys.argv[2]))["data"]
load = summary["training"]
assert (load["date"],load["minutes"],load["points"]) == ("2026-12-24",1440,100)
assert (load["moderate"], load["vigorous"]) == (40,30)
assert load["weeks"][0]["points"] == 500 and load["weeks"][1]["points"] is None
assert load["history_days"] == 2 and load["usual"] is None
days = summary["stress"]["days"]
assert days[0]["states"] == [1,1,1,1] and days[0]["baseline_days"] == 9
assert days[0]["resilience"] == {"complete":9,"recent":4}
assert len(days[0]["timeline"]) == 96 and days[0]["timeline"].count(None) == 92
assert days[5]["states"] == [0,0,0,0]
pulse = days[0]["quiet_pulse"]
assert (pulse["count"], pulse["baseline"]) == (4, 67)
assert pulse["low"] == {"bpm":59,"start":"10:00"}
assert pulse["high"] == {"bpm":79,"start":"16:00"}
assert days[5]["quiet_pulse"]["baseline"] is None
print("ok   dated quiet pulse and previous baseline")
assert len(summary["nights"]) == 10, len(summary["nights"])
n = summary["nights"][0]
for k in ("ymd", "hrv_ms", "rhr", "deep_pct", "rem_pct", "sleep_score"):
    assert k in n, k
assert summary["vitals"]["hrv"]["latest"] is not None
assert summary["device"]["serial"] == "DEMO0001"
assert summary["symptoms"]["available"] is True
assert len(hourly["hours"]) > 0
hr = summary["vitals"]["hr"]
assert hourly["latest"] == {"bpm":hr["latest"], "unix":hr["at_unix"]}
assert hr["latest"] == 67
w = hourly["workouts"][0]
assert (w["avg"], w["peak"], w["samples"]) == (130, 174, 118)
assert sum(w["seconds_by_bpm"].values()) == w["covered_s"] == 580
assert w["elapsed_s"] == 600
assert n["readiness"]["preliminary"] and 0 <= n["readiness"]["score"] <= 100
assert "hrv" not in n["readiness"]["parts"]
latest = summary["activity_suggestions"][0]
assert (latest["day"], latest["start"], latest["duration_min"]) == ("2026-12-24", "17:30", 30)
assert all(s["duration_min"] >= s["active_min"] >= 10 for s in summary["activity_suggestions"])
assert latest["active_kcal"] > 0
assert summary["activity_daily"][latest["day"]]["step_windows"][latest["id"]] == 4500
assert summary["workout_energy"][str(w["start_unix"])]["covered_s"] == 600
assert "profile" not in summary
assert n["spo2_source"] == "firmware" and n["skin_temp_source"] == "window"
assert any(n["hr_low_before_wake_min"] is not None for n in summary["nights"])
# December 24 synthetic run, 17:30 UTC+02. The private match uses UTC.
start = (1797206400 + 10 * 86400) // 60 + 15 * 60 + 30
assert any(a <= start and a + n >= start + 30 and rate == 150
           for a, n, rate in summary["route_motion"])
print("ok   summary/hourly shape and matched route minutes")

import sqlite3, subprocess
from pathlib import Path
root = Path(sys.argv[1]).parent
settings = root / "settings.json"
profile = dict(sex="F", age=42, weightKg=63.5, heightCm=162, ringSize=8)

def recalculate():
    data = json.loads(subprocess.check_output([
        sys.argv[3], "summary", "--db", str(root / "oura.db"), "--tz-offset", "2"
    ]))["data"]
    assert "profile" not in data
    return data

def estimate(**changes):
    settings.write_text(json.dumps(dict(ringName="QA DEMO0001", cvaProfile=dict(profile, **changes))))
    return recalculate()["fitness"]["vo2max"]

default = estimate()
profile["useForEstimates"] = True
custom = estimate()
assert custom != default
assert estimate(age=60) < custom
assert estimate(sex="M") > custom
assert estimate(weightKg=80) < custom
assert estimate(weightKg=None) == default
assert estimate(useForEstimates=False) == default
settings.unlink()
print("ok   profile opt-in and recalculation")

# A single qualifying minute remains visible at its full estimated value.
with sqlite3.connect(root / "oura.db") as db:
    packets = db.execute("SELECT id,decoded_json FROM events WHERE tag=80 ORDER BY ring_timestamp DESC").fetchall()
    db.execute("UPDATE events SET decoded_json='{}' WHERE tag=80")
    db.execute("UPDATE events SET decoded_json=? WHERE id=?", (json.dumps({"met":[2.4,2.5]}), packets[0][0]))
single = recalculate()["activity_daily"]
assert len(single) == 1
day = next(iter(single.values()))
assert day["step_source"] == "intensity" and day["gait_minutes"] == 0 and day["gait_through"] is None
assert day["steps"] == 105 and day["distance_m"] == 80 and day["movement_through"] == "23:59", day
with sqlite3.connect(root / "oura.db") as db:
    db.executemany("UPDATE events SET decoded_json=? WHERE id=?", [(raw,i) for i,raw in packets])
print("ok   unrounded steps and movement time")

# Sync and live recording can be from different rings.
with sqlite3.connect(root / "oura.db") as db:
    db.execute("UPDATE readings SET serial='OTHER' WHERE kind IN ('workout_start','heart_rate_workout')")
foreign = recalculate()
assert foreign["workout_energy"] == {}
for key in ("training", "route_motion"):
    assert foreign[key] == summary[key], key
with sqlite3.connect(root / "oura.db") as db:
    db.execute("UPDATE readings SET serial=(SELECT serial FROM events LIMIT 1) WHERE serial='OTHER'")
assert recalculate()["workout_energy"] == summary["workout_energy"]
print("ok   workout energy requires matching ring")

# Quiet evening: distinct short markers and continuous telemetry must
# not grow into a night, even if they span several hours in total.
with sqlite3.connect(root / "oura.db") as db:
    serial, base, captured = db.execute("SELECT serial,max(ring_timestamp),captured_unix FROM events WHERE tag=118").fetchone()
    def insert_marker(tag, stamp, body):
        db.execute("""INSERT INTO events(serial,tag,name,ring_timestamp,body,decoded_json,captured_unix)
            VALUES(?,?,?,?,?,?,?)""",(serial,tag,"bedtime_period" if tag==118 else "sleep_acm_period",
            base+stamp*600, bytes([tag])+stamp.to_bytes(2,"little"),json.dumps(body),captured+14400))
    for a,b in [(10,22),(98,116),(132,159)]:
        insert_marker(118,b,dict(bedtime_start_ds=base+a*600,bedtime_end_ds=base+b*600))
    for m in range(10,211,5):
        insert_marker(114,m,dict(acm_mad=[1]))
checked = recalculate()
assert checked["unconfirmed_bedtimes"] == 3 and len(checked["nights"]) == 10
with sqlite3.connect(root / "oura.db") as db:
    db.execute("DELETE FROM events WHERE tag IN (118,114) AND ring_timestamp>?",(base,))
print("ok   unconfirmed bedtime fragments cannot become a night")

# One ratio-only night and nine with both sources, all on the same demo ring.
with sqlite3.connect(root / "oura.db") as db:
    db.execute("""INSERT INTO events(serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
        SELECT serial, 139, 'spo2_r_pi_event', ring_timestamp, body, ?, captured_unix
        FROM events WHERE tag=111""", (json.dumps({"r":[0.6]}),))
    db.execute("UPDATE events SET decoded_json=? WHERE id=(SELECT min(id) FROM events WHERE tag=111)",
               (json.dumps({"spo2_percent":[0,101]}),))
mixed = recalculate()["nights"]
assert sum(n["spo2_source"] == "estimated" for n in mixed) == 1
assert sum(n["spo2_source"] == "firmware" for n in mixed) == 9
for prev, new in zip(summary["nights"], mixed):
    if new["spo2_source"] == "firmware":
        assert prev["series_t"]["spo2"] == new["series_t"]["spo2"]
print("ok   mixed nightly oxygen sources")

# Append the following main sleep. Only the new morning can count pair ten.
with sqlite3.connect(root / "oura.db") as db:
    rows = db.execute("""SELECT serial,tag,name,ring_timestamp,body,decoded_json,captured_unix
        FROM events WHERE tag IN (118,90,93) AND ring_timestamp =
        (SELECT max(ring_timestamp) FROM events WHERE tag=118) ORDER BY id""").fetchall()
    for serial, tag, name, stamp, body, payload, captured in rows:
        if tag == 118:
            period = json.loads(payload)
            for key in ("bedtime_start_ds", "bedtime_end_ds"):
                period[key] += 864000
            payload = json.dumps(period)
        db.execute("""INSERT INTO events(serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
            VALUES(?,?,?,?,?,?,?)""", (serial,tag,name,stamp+864000,body,payload,captured+86400))
updated = recalculate()["stress"]["days"]
assert updated[1] == days[0]
# Each recorded day looks back to its own Sunday. Ten demo nights cannot
# support the long-term HRV and sleep-fragmentation baselines yet.
from datetime import date, timedelta
for day in updated:
    dt = date.fromisoformat(day["date"])
    sunday = dt - timedelta(days=(dt.weekday()+1) % 7)
    assert day["cumulative"] == {"through":str(sunday),"pairs":0,"temperature_pairs":0}
r = updated[0]["resilience"]
assert (r["complete"], r["recent"]) == (10, 5)
assert 0 <= r["level"] <= 4 and all(0 <= r[k] <= 100 for k in ("load","rest","night"))
print("ok   tenth pair unlocks resilience without changing earlier dates")
with sqlite3.connect(root / "oura.db") as db:
    db.execute("DELETE FROM events WHERE tag=80")
depleted = recalculate()
assert depleted["route_motion"] == []
sparse = depleted["stress"]["days"][0]
assert sparse["quiet_pulse"] is None
assert sparse["windows"] == 0 and not any(sparse["states"])
assert "level" not in sparse["resilience"]
assert "level" not in sparse["cumulative"]
with sqlite3.connect(root / "oura.db") as db:
    db.execute("UPDATE events SET serial='SECOND' WHERE tag=128")
assert recalculate()["stress"] == {"status":"history"}
print("ok   missing activity and mixed-ring stress gates")
PY

# Compare deterministic demo fields. Device freshness and generation time vary.
python3 - "$ROOT/qml/fixtures/demo_summary.json" "$ROOT/qml/fixtures/demo_hourly_hr.json" "$TMP/fixtures" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
h = json.load(open(sys.argv[2]))
assert len(s["nights"]) >= 5
assert "vitals" in s and "activity_daily" in s
assert len(h["hours"]) > 0 and h["latest"]
from pathlib import Path
fresh = Path(sys.argv[3])
expected = json.loads((fresh / "demo_summary.json").read_text())
for key in ("training", "stress", "activity_suggestions", "activity_daily", "workout_energy", "route_motion"):
    assert s[key] == expected[key], f"Stale demo_summary.json section: {key}"
expected_hourly = json.loads((fresh / "demo_hourly_hr.json").read_text())
for key in ("workouts", "latest", "hours"):
    assert h[key] == expected_hourly[key], f"Stale demo_hourly_hr.json section: {key}"
print("ok   bundled demo matches generated feature data")
PY

echo "all smoke tests passed"
