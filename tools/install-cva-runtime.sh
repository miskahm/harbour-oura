#!/bin/bash
# Private, optional ARM64 runtime. No model or wheel belongs in the application RPM.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tools/install-cva-runtime.sh root@phone}
target() { ssh -o BatchMode=yes "$phone" "$@"; }
target 'test "$(uname -m)" = aarch64 && test ! -e /usr/share/harbour-oura/cva && python3 -c "import sys; assert sys.version_info[:2] == (3, 11)"'
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp notes/models/cva_1_3_0.pt "$work/"
uv pip install --no-config --python-version 3.11 --python-platform aarch64-unknown-linux-gnu \
    --target "$work/lib" --only-binary=:all: --index-url https://pypi.org/simple torch==2.8.0
tar -C "$work" -cf - lib cva_1_3_0.pt | gzip -1 | target '
set -eu
dest=/usr/share/harbour-oura/cva
stage=$(mktemp -d /usr/share/.oura-cva.XXXXXXXX)
trap "rm -rf -- $stage" EXIT
tar --no-same-owner -xzf - -C "$stage"
chgrp -R "$(id -gn defaultuser)" "$stage"
chmod -R u=rwX,g=rX,o= "$stage"
runuser -u defaultuser -- python3 -I -B -S -c "import sys; sys.path.insert(0,sys.argv[1]+\"/lib\"); import torch; torch.jit.load(sys.argv[1]+\"/cva_1_3_0.pt\",map_location=\"cpu\"); print(torch.__version__)" "$stage"
test ! -e "$dest"
mv -T "$stage" "$dest"
'
