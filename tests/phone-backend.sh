#!/bin/bash
# Exercise the packaged CLI against a fresh synthetic database only.
set -euo pipefail
rpm=${2:-}
if [[ -n $rpm ]]; then rpm=$(realpath "$rpm"); fi
cd "$(dirname "$0")/../backend"
phone=${1:?Usage: tests/phone-backend.sh root@phone [candidate.rpm]}
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
source ../tests/phone-version.sh
release=$(phone_version "$rpm" ../rpm/harbour-oura.spec)
remote=$(ssh "${options[@]}" "$phone" 'mktemp -d /tmp/oura-test.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-test\.[A-Za-z0-9]+$ ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; ssh "${options[@]}" "$phone" "rm -rf $remote"' EXIT
cargo run --locked -q -p oura-sailfish-helper --example seed_demo -- "$tmp/oura.db" "$tmp/fixtures" >/dev/null
python3 - "$tmp" <<'PYTHON'
import shutil, sqlite3, sys, json
from pathlib import Path
root = Path(sys.argv[1])
shutil.copyfile(root / "oura.db", root / "awake.db")
with sqlite3.connect(root / "awake.db") as db:
    serial, base, captured = db.execute("SELECT serial,max(ring_timestamp),captured_unix FROM events WHERE tag=118").fetchone()
    db.execute("DELETE FROM events WHERE tag NOT IN (66,80,128)")
    for a,b in [(0,13),(88,106),(122,149)]:
        db.execute("""INSERT INTO events(serial,tag,name,ring_timestamp,body,decoded_json,captured_unix)
            VALUES(?,118,'bedtime_period',?,?,?,?)""",
            (serial,base+b*600,bytes([b]),json.dumps(dict(bedtime_start_ds=base+a*600,bedtime_end_ds=base+b*600)),captured+b*60))
PYTHON
scp -O "${options[@]}" "$tmp/oura.db" "$tmp/awake.db" "$phone:$remote/"
if [[ -n $rpm ]]; then
    bsdtar -xOf "$rpm" ./usr/bin/harbour-oura >"$tmp/candidate"
    chmod 755 "$tmp/candidate"
    scp -O "${options[@]}" "$tmp/candidate" "$phone:$remote/"
fi
# The client validates the generated remote path above before interpolation.
# shellcheck disable=SC2029
ssh "${options[@]}" "$phone" "cd $remote && chown -R defaultuser:defaultuser . && runuser -u defaultuser -- bash -s" >"$tmp/results" <<'REMOTE'
set -eu
app=/usr/bin/harbour-oura
if [ -x ./candidate ]; then app=./candidate; fi
"$app" --oura-helper version
"$app" --oura-helper summary --db "$PWD/oura.db" --tz-offset 2
"$app" --oura-helper hourly-hr --db "$PWD/oura.db" --tz-offset 2 --days 7
"$app" --oura-helper summary --db "$PWD/awake.db" --tz-offset 2
REMOTE
python3 - "$tmp/results" "$release" "${2:-}" <<'PY'
import json, sys
version, summary, hourly, awake = [json.loads(row)["data"] for row in open(sys.argv[1])]
assert version["name"] == "oura-sailfish-helper"
assert len(summary["nights"]) == 10 and summary["device"]["serial"] == "DEMO0001"
for night in summary["nights"]:
    assert night["rhr"] > 0 and night["hrv_ms"] > 0
    assert 0 < night["spo2_mean"] <= 100
assert any(day["steps"] > 0 for day in summary["activity_daily"].values())
assert hourly["hours"] and hourly["latest"] is not None
release = tuple(map(int, sys.argv[2].split(".")))
minor = release[1]
if release >= (0, 17, 1):
    assert awake["unconfirmed_bedtimes"] == 3 and not awake["nights"]
    assert awake["activity_daily"] and awake["vitals"]["hr"]["latest"] == 67
    print("Quiet evening excluded with activity and pulse retained")
if minor >= 9:
    latest = summary["activity_suggestions"][0]
    assert (latest["start"], latest["duration_min"]) == ("17:30", 30)
    assert summary["nights"][0]["readiness"]["count"] == 6
    assert summary["nights"][0]["readiness"]["preliminary"]
    print("Readiness and packet-spanning movement passed")
if minor >= 10:
    recording = hourly["workouts"][0]
    assert recording["covered_s"] == 580 and recording["elapsed_s"] == 600
    assert recording["peak"] == 174 and recording["samples"] == 118
    print("Workout HR coverage and gaps passed")
if minor >= 11:
    days = summary["stress"]["days"]
    assert days[0]["states"] == [1, 1, 1, 1] and days[0]["timeline"].count(None) == 92
    assert days[0]["resilience"] == {"complete":9, "recent":4}
    assert days[5]["baseline_days"] == 4 and not any(days[5]["states"])
    print("Stress calibration and missing coverage passed")
if minor >= 12:
    pulse = days[0]["quiet_pulse"]
    assert (pulse["low"]["bpm"], pulse["high"]["bpm"], pulse["baseline"]) == (59, 79, 67)
    assert days[5]["quiet_pulse"]["baseline"] is None
    print("Quiet pulse and baseline passed")
if minor >= 13:
    training = summary["training"]
    assert training["points"] == 100 and training["weeks"][0]["points"] == 500
    assert training["weeks"][1]["points"] is None and training["usual"] is None
    print("Training load and incomplete weeks passed")
if minor >= 14:
    assert days[0]["cumulative"] == {"through":"2026-12-20","pairs":0,"temperature_pairs":0}
    print("Weekly calibration passed")
if minor >= 15:
    energy = summary["workout_energy"][str(recording["start_unix"])]
    assert energy == {"covered_s":600, "elapsed_s":600, "active_kcal":0}
    assert latest["active_min"] == 30 and latest["active_kcal"] > 0
    assert summary["activity_daily"][latest["day"]]["step_windows"][latest["id"]] == 4500
    print("Step attribution and workout energy passed")
if minor >= 16:
    start = int(latest["id"]) // 60
    assert any(a <= start and a + n >= start + 30 and rate == 150
               for a, n, rate in summary["route_motion"])
    print("Routes movement aligned with detected activity")
if minor >= 18:
    assert all(day["step_source"] == "intensity" and day["gait_minutes"] == 0
               and day["gait_through"] is None for day in summary["activity_daily"].values())
    print("Intensity fallback without gait data passed")
if minor >= 17:
    hr = summary["vitals"]["hr"]
    assert hourly["latest"] == {"bpm":hr["latest"], "unix":hr["at_unix"]} and hr["latest"] == 67
    assert summary["activity_daily"][latest["day"]]["movement_through"] == "23:59"
    print("Dated pulse and movement freshness passed")
if minor >= 9:
    assert "profile" not in summary
    assert all(n["spo2_source"] == "firmware" for n in summary["nights"])
    assert any(n["hr_low_before_wake_min"] is not None for n in summary["nights"])
print("Candidate" if sys.argv[3] else "Installed", "backend, demo summaries and hourly heart rate passed")
PY
