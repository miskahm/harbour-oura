#!/bin/bash
# Capture the installed QML pages, never the desktop or the user's own window.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tests/phone-screenshots.sh root@phone}
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
remote=$(ssh "${options[@]}" "$phone" 'mktemp -d /tmp/oura-shots.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-shots\.[A-Za-z0-9]+$ ]]
trap 'ssh "${options[@]}" "$phone" "rm -rf $remote"' EXIT
scp -O "${options[@]}" qa/qa-screenshots.qml "$phone:$remote/"
ssh "${options[@]}" "$phone" "cd $remote && unshare -m --propagation private bash -s" <<'REMOTE'
set -eu
cp -R /usr/share/harbour-oura/qml .
cp qa-screenshots.qml qml/harbour-oura.qml
mount --bind "$PWD/qml" /usr/share/harbour-oura/qml
chmod 711 .
mkdir state
chown defaultuser:defaultuser state
runuser -u defaultuser -- bash -s <<'USER'
set -eu
export HOME=$PWD/state XDG_DATA_HOME=$PWD/state XDG_CONFIG_HOME=$PWD/state/config
export XDG_RUNTIME_DIR=/run/user/$(id -u)
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/dbus/user_bus_socket
export WAYLAND_DISPLAY=../../display/wayland-0 QT_QPA_PLATFORM=wayland EGL_PLATFORM=wayland
export QSG_RENDER_LOOP=basic QT_WAYLAND_COMPOSITOR_NO_THROTTLE=1
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1 QT_WAYLAND_FORCE_DPI=96
mkdir -p "$HOME/harbour-oura/harbour-oura" "$HOME/Documents/Routes" "$XDG_CONFIG_HOME"
echo '{"demoMode":true}' >"$HOME/harbour-oura/harbour-oura/settings.json"
cat > "$HOME/Documents/Routes/workouts-v1.json" <<'JSON'
{"source":"workouts","version":1,"updated":1798117200000,"rows":[
{"date":"2026-12-24","time":"09:15","sport":"Run","meters":5400,"ms":1800000},
{"date":"2026-12-22","time":"17:30","sport":"Walk","meters":3200,"ms":2400000},
{"date":"2026-12-20","time":"11:20","sport":"Ride","meters":18200,"ms":3600000}]}
JSON
/usr/bin/harbour-oura >state/shots.log 2>&1 &
pid=$!
for i in $(seq 1 60); do
    if grep -Eq 'SHOTS_DONE|SHOT_ERROR' state/shots.log || ! kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 1
done
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
grep -E 'SHOT|^W |^C |^F ' state/shots.log | head -30
grep -q SHOTS_DONE state/shots.log
USER
REMOTE
out=$(mktemp -d /tmp/oura-demo.XXXXXXXX)
scp -O "${options[@]}" "$phone:$remote/state/*.png" "$out/"
echo "Review the demo captures in $out before copying into screenshots/"
