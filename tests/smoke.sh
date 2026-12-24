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
    local out
    out="$("$HELPER" "$@" 2>"$TMP/stderr")" || {
        echo "FAIL: $name exited non-zero: $out" >&2
        cat "$TMP/stderr" >&2
        exit 1
    }
    python3 - "$name" "$out" <<'PY'
import json, sys
name, out = sys.argv[1], sys.argv[2]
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
"$HELPER" summary --db "$TMP/oura.db" --tz-offset 2 > "$TMP/summary.json"
"$HELPER" hourly-hr --db "$TMP/oura.db" --tz-offset 2 --days 7 > "$TMP/hourly.json"
python3 - "$TMP/summary.json" "$TMP/hourly.json" <<'PY'
import json, sys
summary = json.load(open(sys.argv[1]))["data"]
hourly = json.load(open(sys.argv[2]))["data"]
assert len(summary["nights"]) == 10, len(summary["nights"])
n = summary["nights"][0]
for k in ("ymd", "hrv_ms", "rhr", "deep_pct", "rem_pct", "sleep_score"):
    assert k in n, k
assert summary["vitals"]["hrv"]["latest"] is not None
assert summary["device"]["serial"] == "DEMO0001"
assert summary["symptoms"]["available"] is True
assert len(hourly["hours"]) > 0
assert hourly["latest"] is not None
print("ok   summary/hourly shape")
PY

# Fixtures committed in the repo must be valid JSON with expected shape.
python3 - "$ROOT/qml/fixtures/demo_summary.json" "$ROOT/qml/fixtures/demo_hourly_hr.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
h = json.load(open(sys.argv[2]))
assert len(s["nights"]) >= 5
assert "vitals" in s and "activity_daily" in s
assert len(h["hours"]) > 0 and h["latest"]
print("ok   bundled fixtures shape")
PY

echo "all smoke tests passed"
