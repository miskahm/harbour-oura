#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
qt=Qt5Core
moc src/exchange.h -o "$tmp/moc_exchange.cpp"
c++ -std=c++17 -fPIC -Isrc tests/exchange.cpp "$tmp/moc_exchange.cpp" $(pkg-config --cflags --libs "$qt") -o "$tmp/check"
"$tmp/check"
echo "Routes privacy checks passed"
