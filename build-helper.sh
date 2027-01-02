#!/usr/bin/env bash
# Build the Rust helper binary `oura-sailfish-helper`.
#
# Default: cross-build for Sailfish OS aarch64 inside the `sfbuild` podman
# container and install the static library into prebuilt/liboura_sailfish_helper.a.
#
# Usage:
#   ./build-helper.sh                # cross-build in sfbuild -> prebuilt/
#   ./build-helper.sh --host         # build for the host (x86_64) -> backend/target/release/
#   ./build-helper.sh --out PATH     # override output path (cross mode)
#
# Environment overrides:
#   SFBUILD_CONTAINER  podman container name        (default: sfbuild)
#   SFBUILD_TARGET     Sailfish SDK target name     (default: SailfishOS-5.2.0.15-aarch64)
#   SFBUILD_SYSROOT    target sysroot inside container
#                      (default: /srv/mer/targets/$SFBUILD_TARGET)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTAINER="${SFBUILD_CONTAINER:-sfbuild}"
TARGET="${SFBUILD_TARGET:-SailfishOS-5.2.0.15-aarch64}"
SYSROOT="${SFBUILD_SYSROOT:-/srv/mer/targets/${TARGET}}"
OUT="${ROOT}/prebuilt/liboura_sailfish_helper.a"
MODE="cross"

while [ $# -gt 0 ]; do
    case "$1" in
        --host) MODE="host"; shift ;;
        --out) OUT="$2"; shift 2 ;;
        -h|--help)
            sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

if [ "$MODE" = "host" ]; then
    cd "$ROOT/backend"
    cargo build --locked --release -p oura-sailfish-helper
    BIN="$ROOT/backend/target/release/oura-sailfish-helper"
    echo "built host helper: $BIN"
    if [ "$OUT" != "$ROOT/prebuilt/liboura_sailfish_helper.a" ]; then
        mkdir -p "$(dirname "$OUT")"
        cp "$BIN" "$OUT"
        echo "copied to: $OUT"
    fi
    exit 0
fi

if ! command -v podman >/dev/null 2>&1; then
    echo "error: podman not found" >&2
    exit 1
fi
if ! podman container exists "$CONTAINER"; then
    echo "error: podman container '$CONTAINER' does not exist (start it with: podman start $CONTAINER)" >&2
    exit 1
fi
if [ "$(podman inspect -f '{{.State.Running}}' "$CONTAINER")" != "true" ]; then
    echo "error: podman container '$CONTAINER' is not running (podman start $CONTAINER)" >&2
    exit 1
fi

WORK="/home/mersdk/build/oura_sailfish"

echo "==> syncing backend sources into $CONTAINER:$WORK"
# Clear the workspace copy (keep the target/ cache directory to speed rebuilds).
podman exec -u 100000:100000 "$CONTAINER" bash -c "
    mkdir -p '$WORK/backend'
    find '$WORK/backend' -mindepth 1 -maxdepth 1 ! -name target -exec rm -rf {} +
"
tar -C "$ROOT/backend" \
    --exclude='./target' --exclude='./.git' \
    -cf - . | podman exec -u 100000:100000 -i "$CONTAINER" tar -C "$WORK/backend" --touch -xf -

echo "==> building helper for ${TARGET} (rust target aarch64-unknown-linux-gnu)"
podman exec -u 100000:100000 -w "$WORK/backend" "$CONTAINER" bash -c "
set -euo pipefail
export LD_LIBRARY_PATH=/opt/cross/lib:/lib
export PATH=/home/mersdk/.cargo/bin:\$PATH
if [ ! -x /home/mersdk/.cargo/bin/cargo ]; then
    echo 'error: Rust toolchain missing in container; install 32-bit (i686-unknown-linux-gnu) rustup in $CONTAINER' >&2
    exit 1
fi
if ! rustup target list --installed | grep -qx aarch64-unknown-linux-gnu; then
    rustup target add aarch64-unknown-linux-gnu
fi
SYSROOT='$SYSROOT'
CROSS='/opt/cross/bin/aarch64-meego-linux-gnu-gcc'
if [ ! -x \"\$CROSS\" ]; then
    echo \"error: cross compiler \$CROSS not found\" >&2
    exit 1
fi
# The Mer cross gcc looks up bare 'as'/'ld' in its compiler search path;
# expose the target binutils prefix through a -B directory.
BINDIR=/tmp/oura-cross-bin
mkdir -p \"\$BINDIR\"
ln -sf /opt/cross/bin/aarch64-meego-linux-gnu-as \"\$BINDIR/as\"
ln -sf /opt/cross/bin/aarch64-meego-linux-gnu-ld \"\$BINDIR/ld\"
ln -sf /opt/cross/bin/aarch64-meego-linux-gnu-ar \"\$BINDIR/ar\"
export CC_aarch64_unknown_linux_gnu=\"\$CROSS\"
export CXX_aarch64_unknown_linux_gnu='/opt/cross/bin/aarch64-meego-linux-gnu-g++'
export AR_aarch64_unknown_linux_gnu='/opt/cross/bin/aarch64-meego-linux-gnu-ar'
export CFLAGS_aarch64_unknown_linux_gnu=\"-B\$BINDIR --sysroot=\$SYSROOT -O2 -fPIC\"
export CXXFLAGS_aarch64_unknown_linux_gnu=\"-B\$BINDIR --sysroot=\$SYSROOT -O2 -fPIC\"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=\"\$CROSS\"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_RUSTFLAGS=\"-C link-arg=-B\$BINDIR -C link-arg=--sysroot=\$SYSROOT -C link-arg=-Wl,-rpath-link,\$SYSROOT/usr/lib64 -C link-arg=-Wl,-rpath-link,\$SYSROOT/lib64\"
export PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_PATH=\"\$SYSROOT/usr/lib64/pkgconfig:\$SYSROOT/usr/share/pkgconfig\"
export PKG_CONFIG_LIBDIR=\"\$SYSROOT/usr/lib64/pkgconfig:\$SYSROOT/usr/share/pkgconfig\"
rustc --version | grep -q '^rustc 1[.]101[.]0 ' || { echo 'Expected Rust 1.101.0 in the SDK' >&2; exit 1; }
cargo build --release --locked --lib --target aarch64-unknown-linux-gnu -p oura-sailfish-helper
file target/aarch64-unknown-linux-gnu/release/liboura_sailfish_helper.a
"

mkdir -p "$(dirname "$OUT")"
podman cp "$CONTAINER:$WORK/backend/target/aarch64-unknown-linux-gnu/release/liboura_sailfish_helper.a" "$OUT"
chmod 0644 "$OUT"
echo "==> installed: $OUT"
file "$OUT"
