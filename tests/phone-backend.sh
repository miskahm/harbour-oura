#!/bin/bash
# Exercise the packaged CLI against a fresh synthetic database only.
set -euo pipefail
cd "$(dirname "$0")/../backend"
phone=${1:?Usage: tests/phone-backend.sh root@phone}
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
remote=$(ssh "${options[@]}" "$phone" 'mktemp -d /tmp/oura-test.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-test\.[A-Za-z0-9]+$ ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; ssh "${options[@]}" "$phone" "rm -rf $remote"' EXIT
cargo run --locked -q -p oura-sailfish-helper --example seed_demo -- "$tmp/oura.db" "$tmp/fixtures" >/dev/null
scp -O "${options[@]}" "$tmp/oura.db" "$phone:$remote/"
# The client validates the generated remote path above before interpolation.
# shellcheck disable=SC2029
ssh "${options[@]}" "$phone" "cd $remote && chown -R defaultuser:defaultuser . && runuser -u defaultuser -- bash -s" >"$tmp/results" <<'REMOTE'
set -eu
/usr/bin/harbour-oura --oura-helper version
/usr/bin/harbour-oura --oura-helper summary --db "$PWD/oura.db" --tz-offset 2
/usr/bin/harbour-oura --oura-helper hourly-hr --db "$PWD/oura.db" --tz-offset 2 --days 7
REMOTE
python3 - "$tmp/results" <<'PY'
import json, sys
version, summary, hourly = [json.loads(row)["data"] for row in open(sys.argv[1])]
assert version["name"] == "oura-sailfish-helper"
assert len(summary["nights"]) == 10 and summary["device"]["serial"] == "DEMO0001"
for night in summary["nights"]:
    assert night["rhr"] > 0 and night["hrv_ms"] > 0
    assert 0 < night["spo2_mean"] <= 100
assert any(day["steps"] > 0 for day in summary["activity_daily"].values())
assert hourly["hours"] and hourly["latest"] is not None
print("Installed Rust backend, demo summaries and hourly heart rate passed")
PY
