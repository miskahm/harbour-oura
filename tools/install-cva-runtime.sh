#!/bin/bash
# Private, optional ARM64 runtime. No model or wheel belongs in the application RPM.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tools/install-cva-runtime.sh root@phone}
target() { ssh -o BatchMode=yes "$phone" "$@"; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
case ${2:---cva} in
    --cva)
        payload=cva_1_3_0.pt
        cp "notes/models/$payload" "$work/"
        ;;
    --steps)
        payload=steps
        mkdir "$work/steps"
        cp notes/models/{steps_motion_decoder_2_0_0,step_counter_1_3_0}.pt "$work/steps/"
        ;;
    *) exit 2 ;;
esac
runtime=$(target "payload=$payload;" '
set -eu
dest=/usr/share/harbour-oura/cva
test "$(uname -m)" = aarch64
python3 -c "import sys; assert sys.version_info[:2] == (3, 11)"
if test -L "$dest" || test -e "$dest/$payload" || test -L "$dest/$payload"; then
    echo "Refusing to overwrite an existing model installation" >&2
    exit 1
fi
if test -e "$dest"; then
    test -d "$dest/lib" && test ! -L "$dest/lib" || exit 1
    echo reuse
else
    echo fresh
fi
')
files=("$payload")
case "$runtime" in
    fresh)
        uv pip install --no-config --python-version 3.11 --python-platform aarch64-unknown-linux-gnu \
            --target "$work/lib" --only-binary=:all: --index-url https://pypi.org/simple torch==2.8.0
        files+=(lib)
        ;;
    reuse) ;;
    *) exit 1 ;;
esac
tar -C "$work" -cf - "${files[@]}" | gzip -1 | target "payload=$payload;" '
set -eu
dest=/usr/share/harbour-oura/cva
stage=$(mktemp -d /usr/share/.oura-cva.XXXXXXXX)
trap "rm -rf -- $stage" EXIT
tar --no-same-owner -xzf - -C "$stage"
chgrp -R "$(id -gn defaultuser)" "$stage"
chmod -R u=rwX,g=rX,o= "$stage"
lib=$dest/lib
if test -d "$stage/lib"; then lib=$stage/lib; fi
runuser -u defaultuser -- python3 -I -B -S - "$lib" "$stage/$payload" <<\PY
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import torch
payload = Path(sys.argv[2])
paths = [payload / name for name in ("steps_motion_decoder_2_0_0.pt", "step_counter_1_3_0.pt")] if payload.is_dir() else [payload]
for path in paths:
    torch.jit.load(str(path), map_location="cpu").eval()
    print("Verified", path.name, "with torch", torch.__version__)
PY
# Publish the complete, verified pair together. Leave any other model untouched.
if test -d "$stage/lib"; then
    test ! -e "$dest" && test ! -L "$dest" || exit 1
    mv -T "$stage" "$dest"
else
    test ! -e "$dest/$payload" && test ! -L "$dest/$payload" || exit 1
    mv -T "$stage/$payload" "$dest/$payload"
fi
'
