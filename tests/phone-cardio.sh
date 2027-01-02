#!/bin/bash
# Installed-build test. Bind disposable data and the QA view in a private mount
# namespace before launching under the ordinary application Sailjail profile.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tests/phone-cardio.sh root@phone [--steps]}
target() { ssh -o BatchMode=yes "$phone" "$@"; }
work=$(mktemp -d)
remote=$(target 'mktemp -d /tmp/oura-cva-ui.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-cva-ui\.[A-Za-z0-9]+$ ]]
trap 'rm -rf -- "$work"; target "rm -rf -- $remote"' EXIT
(cd backend && cargo run --locked --offline -q -p oura-sailfish-helper --example seed_demo -- "$work/oura.db" "$work/fixtures")
case ${2:---cardio} in
    --steps)
        python3 tests/step_fixture.py "$work/oura.db" "$work/harbour-oura"
        cp qa/qa-steps.qml "$work/qa.qml"
        echo STEPS >"$work/check" ;;
    --cardio)
        python3 tests/cva_baseline.py "$work/oura.db" --seed "$work/harbour-oura"
        cp qa/qa-cardio.qml "$work/qa.qml"
        echo CVA >"$work/check" ;;
    *) exit 2 ;;
esac
tar -cf - -C "$work" qa.qml check harbour-oura | target "cd $remote && tar -xf -"
target "cd $remote && unshare -m --propagation private bash -s" <<'REMOTE'
set -eu
mkdir data
mv harbour-oura data/
chown -R defaultuser:defaultuser data
mount --bind "$PWD/data" /home/defaultuser/.local/share/harbour-oura
mount --bind "$PWD/qa.qml" /usr/share/harbour-oura/qml/harbour-oura.qml
work=$PWD
cd /
runtime=/run/user/$(id -u defaultuser)
python3 -c 'import os,signal,sys; signal.alarm(65); os.execvp(sys.argv[1],sys.argv[1:])' runuser -u defaultuser -- env XDG_RUNTIME_DIR="$runtime" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/dbus/user_bus_socket" \
    WAYLAND_DISPLAY=../../display/wayland-0 QT_QPA_PLATFORM=wayland EGL_PLATFORM=wayland \
    sailjail -p harbour-oura -- /usr/bin/harbour-oura >"$work/qa.log" 2>&1 || { echo "Worker UI exit $?"; tail -18 "$work/qa.log"; }
cd "$work"
check=$(cat check)
grep -E "QA ${check}_|^W |^C " data/harbour-oura/debug.log |tail -8
grep -q "QA ${check}_READY_OK" data/harbour-oura/debug.log
REMOTE
