#!/bin/bash
# Overlay only this QA process's QML tree. Keep settings, logs and data temporary.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tests/phone-ui.sh root@phone}
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
source tests/phone-version.sh
minor=$(phone_minor "${2:-}" rpm/harbour-oura.spec)
remote=$(ssh "${options[@]}" "$phone" 'mktemp -d /tmp/oura-ui.XXXXXXXX')
[[ $remote =~ ^/tmp/oura-ui\.[A-Za-z0-9]+$ ]]
trap 'ssh "${options[@]}" "$phone" "rm -rf $remote"' EXIT
# Optional local RPM. Run its executable and QML without replacing the installed build.
if [[ -n ${2:-} ]]; then
    bsdtar -cf - "@$2" |
        ssh "${options[@]}" "$phone" "cd $remote && tar -xf - ./usr/bin/harbour-oura ./usr/share/harbour-oura/qml"
fi
scp -O "${options[@]}" qa/{QaPage,qa-main,qa-forget}.qml tests/forget.py tests/CoverStates.qml "$phone:$remote/"
ssh "${options[@]}" "$phone" "cd $remote && unshare -m --propagation private bash -s -- $minor" <<'REMOTE'
set -eu
if [ -f usr/bin/harbour-oura ]; then
    mount --bind "$PWD/usr/bin/harbour-oura" /usr/bin/harbour-oura
    cp -R usr/share/harbour-oura/qml .
else
    cp -R /usr/share/harbour-oura/qml .
fi
cp QaPage.qml qml/pages/
cp qa-forget.qml qml/harbour-oura.qml
mount --bind "$PWD/qml" /usr/share/harbour-oura/qml
chmod 711 .
mkdir state
chown defaultuser:defaultuser state
run_ui_test() {
    runuser -u defaultuser -- env XDG_RUNTIME_DIR="$runtime" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/dbus/user_bus_socket" \
        WAYLAND_DISPLAY=../../display/wayland-0 QT_QPA_PLATFORM=wayland EGL_PLATFORM=wayland \
        QSG_RENDER_LOOP=basic QT_WAYLAND_COMPOSITOR_NO_THROTTLE=1 \
        QT_WAYLAND_DISABLE_WINDOWDECORATION=1 QT_WAYLAND_FORCE_DPI=96 "$@"
}
runtime=/run/user/$(id -u defaultuser)
run_ui_test env QA_UI_BUS="unix:path=$runtime/dbus/user_bus_socket" \
    dbus-run-session -- python3 -B forget.py --phone
# Expose the real action to the fake controller in this private mount only.
sed -i '/id: root$/a\    property alias pulse: pulseAction; property alias syncButton: syncAction' qml/cover/CoverPage.qml
sed 's|\.\./qml/||g' CoverStates.qml >qml/CoverStates.qml
sed '/id: window$/a\    CoverStates { visible: false }' qa-main.qml >qml/harbour-oura.qml
run_ui_test bash -s -- "$1" <<'USER'
set -eu
for demo in true false; do
    export XDG_DATA_HOME=$PWD/state/$demo
    export HOME=$XDG_DATA_HOME
    data=$XDG_DATA_HOME/harbour-oura/harbour-oura
    mkdir -p "$data"
    echo "{\"demoMode\":$demo}" > "$data/settings.json"
    log=$XDG_DATA_HOME/ui.log
    /usr/bin/harbour-oura >"$log" 2>&1 &
    pid=$!
    for i in $(seq 1 105); do
        if grep -q "QA ALL_DONE" "$log" || ! kill -0 "$pid" 2>/dev/null; then break; fi
        sleep 1
    done
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    grep -E '^W |^C |^F |CoverStates failures|QA ([A-Z_]+_OK|SUMMARY|.*ERROR|.*TIMEOUT|OVERFLOW|BAD_TEXT|TRUNCATED|PAGE .* inspected=)' "$log" | head -60
    grep -q 'QA ALL_DONE' "$log" || { grep "QA " "$log" | tail -12 | cut -c1-180; exit 1; }
    grep -q "SUMMARY overflows=0 truncatedButtons=0 badTexts=0 demoMode=$demo" "$log"
    if grep -Eq '^[WCF] |QA (.*ERROR|.*TIMEOUT|.*FAILED|PAGE_NOT_ACTIVE|TICK_BUDGET_EXCEEDED)' "$log"; then exit 1; fi
    grep -q 'CoverStates failures=0' "$log"
    grep -q 'CoverStates icon ready' "$log"
    grep -q 'CoverStates sync icon ready' "$log"
    grep -q 'QA FEATURES_OK' "$log"
    require_check() {
        if [ "$1" -ge "$2" ] && ! grep -Fq "QA ${3}_OK" "$log"; then
            echo "Missing QA ${3}_OK for 0.$1 (demo=$demo)" >&2
            exit 1
        fi
    }
    if [ "$demo" = true ]; then
        require_check "$1" 9 INSIGHTS
        require_check "$1" 10 WORKOUT
        require_check "$1" 11 STRESS
        require_check "$1" 12 PULSE
        require_check "$1" 12 TREND
        require_check "$1" 13 TRAINING
        require_check "$1" 14 CUMULATIVE
        require_check "$1" 15 STEP_REVIEW
        require_check "$1" 17 MOVEMENT_TIME
        require_check "$1" 18 STEP_SOURCE
    fi
    require_check "$1" 16 ROUTE
    grep -q "QA FORGET_WARNING_OK" "$log"
    for page in MenuPage.qml TrendsPage.qml TagsPage.qml HistoryPage.qml RingPage.qml SettingsPage.qml HeartProfilePage.qml FeaturesPage.qml SyncPage.qml; do
        grep -Fq "QA PAGE $page inspected=" "$log"
    done
    if [ "$demo" = true ]; then
        for view in Today Vitals "My Health 7" "My Health 30" "Previous vitals" "Sleep history"; do
            grep -Fq "QA PAGE $view inspected=" "$log"
        done
        grep -q "QA GESTURES_OK" "$log"
        grep -q 'coverChecks=4$' "$log"
    else
        grep -q 'QA SETUP_SKIP_OK' "$log"
        grep -q 'QA PAGE OverviewPage.qml inspected=' "$log"
        grep -q 'summaryLen=0 hourlyLen=0 coverChecks=1$' "$log"
    fi
done
# Second launch of the non-demo instance. Only the private test directory is reused.
test "$(stat -c %a "$data/tags.json")" = 600
/usr/bin/harbour-oura >"$data/restart.log" 2>&1 &
pid=$!
for i in $(seq 1 15); do
    if grep -q 'QA RESTART_' "$data/restart.log"; then break; fi
    sleep 1
done
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
grep 'QA RESTART_OK' "$data/restart.log"
USER
REMOTE
