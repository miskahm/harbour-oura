#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
moc src/ouracontroller.h -o "$tmp/moc.cpp"
c++ -std=c++17 -fPIC -Isrc tests/forget.cpp src/ouracontroller.cpp "$tmp/moc.cpp" \
    $(pkg-config --cflags --libs Qt5Core Qt5DBus) -o "$tmp/check"
XDG_RUNTIME_DIR="$tmp" dbus-run-session -- /usr/bin/python3 tests/forget.py "$tmp/check"
