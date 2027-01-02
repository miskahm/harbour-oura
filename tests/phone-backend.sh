#!/bin/bash
# Exercise the packaged CLI against a fresh synthetic database only.
set -euo pipefail
rpm=${2:-}
if [[ -n $rpm ]]; then rpm=$(realpath "$rpm"); fi
cd "$(dirname "$0")/../backend"
phone=${1:?Usage: tests/phone-backend.sh root@phone [candidate.rpm]}
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
remote=$(ssh "${options[@]}" "$phone" 'mktemp -d /tmp/oura-test.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-test\.[A-Za-z0-9]+$ ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; ssh "${options[@]}" "$phone" "rm -rf $remote"' EXIT
cargo run --locked -q -p oura-sailfish-helper --example seed_demo -- "$tmp/oura.db" "$tmp/fixtures" >/dev/null
scp -O "${options[@]}" "$tmp/oura.db" "$phone:$remote/"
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
REMOTE
python3 - "$tmp/results" "${2:-}" <<'PY'
import json, sys
version, summary, hourly = [json.loads(row)["data"] for row in open(sys.argv[1])]
assert version["name"] == "oura-sailfish-helper"
assert len(summary["nights"]) == 10 and summary["device"]["serial"] == "DEMO0001"
for night in summary["nights"]:
    assert night["rhr"] > 0 and night["hrv_ms"] > 0
    assert 0 < night["spo2_mean"] <= 100
assert any(day["steps"] > 0 for day in summary["activity_daily"].values())
assert hourly["hours"] and hourly["latest"] is not None
if sys.argv[2]:
    if "stress" in summary:
        days = summary["stress"]["days"]
        if "training" in summary:
            assert summary["training"]["weeks"][0]["points"] == 500
            assert summary["training"]["points"] == 100
        if "cumulative" in days[0]:
            assert days[0]["cumulative"] == {"through":"2026-12-20","pairs":0,"temperature_pairs":0}
        pulse = days[0]["quiet_pulse"]
        assert (pulse["low"]["bpm"], pulse["high"]["bpm"], pulse["baseline"]) == (59, 79, 67)
        assert days[0]["states"] == [1, 1, 1, 1] and days[0]["timeline"].count(None) == 92
        assert days[0]["resilience"] == {"complete":9, "recent":4}
        assert days[5]["baseline_days"] == 4 and not any(days[5]["states"])
        print("Stress calibration and missing coverage passed")
    if "workouts" in hourly:
        recording = hourly["workouts"][0]
        if "route_motion" in summary:
            assert any(n >= 30 and rate == 150 for _, n, rate in summary["route_motion"])
        if "workout_energy" in summary:
            assert summary["workout_energy"][str(recording["start_unix"])]["covered_s"] == 600
        assert recording["covered_s"] == 580 and recording["elapsed_s"] == 600
        assert recording["peak"] == 174 and recording["samples"] == 118
        print("Workout HR coverage and gaps passed")
    if "activity_suggestions" in summary:
        latest = summary["activity_suggestions"][0]
        assert (latest["start"], latest["duration_min"]) == ("17:30", 30)
        assert summary["nights"][0]["readiness"]["count"] == 6
        assert summary["nights"][0]["readiness"]["preliminary"]
        print("Readiness and packet-spanning movement passed")
    assert "profile" not in summary
    assert all(n["spo2_source"] == "firmware" for n in summary["nights"])
    assert any(n["hr_low_before_wake_min"] is not None for n in summary["nights"])
print("Candidate" if sys.argv[2] else "Installed", "backend, demo summaries and hourly heart rate passed")
PY
