#!/usr/bin/env bash
# Check the standalone ARM64 runtime on synthetic inputs, outside the app.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tests/phone-torch.sh root@phone [--cva]}
case "${2:-}" in
    "") ;;
    --cva) test -r notes/models/cva_1_3_0.pt && test -r notes/models/cva_2_1_5.pt || exit 1 ;;
    *) echo "Expected --cva or no option" >&2; exit 2 ;;
esac
options=(-o BatchMode=yes -i "${SSH_KEY:-$HOME/.ssh/id_ed25519}")
target() { ssh "${options[@]}" "$phone" "$@"; }
target 'test "$(uname -m)" = aarch64 && runuser -u defaultuser -- python3 -c "import sys; assert sys.version_info[:2] == (3, 11)"'
work=$(mktemp -d)
remote=
cleanup() {
    rm -rf -- "$work"
    if [[ $remote =~ ^/home/defaultuser/oura-runtime\.[A-Za-z0-9]+$ ]]; then
        target "runuser -u defaultuser -- rm -rf -- $remote"
    fi
}
trap cleanup EXIT
"${PYTHON:-python3}" -B tests/torch_runtime.py create "$work/test.pt"
cp tests/torch_runtime.py "$work/"
files=(lib test.pt torch_runtime.py)
if [[ ${2:-} == --cva ]]; then
    cp notes/models/cva_{1_3_0,2_1_5}.pt tests/cva_v2.py tools/local_cva.py "$work/"
    files+=(cva_1_3_0.pt cva_2_1_5.pt cva_v2.py local_cva.py)
fi
uv pip install --no-config --python-version 3.11 --python-platform aarch64-unknown-linux-gnu \
    --target "$work/lib" --only-binary=:all: --index-url https://pypi.org/simple torch==2.8.0
remote=$(target 'runuser -u defaultuser -- mktemp -d /home/defaultuser/oura-runtime.XXXXXXXX')
[[ $remote =~ ^/home/defaultuser/oura-runtime\.[A-Za-z0-9]+$ ]]
tar -C "$work" -cf - "${files[@]}" | gzip -1 |
    target "runuser -u defaultuser -- tar -xzf - -C $remote"
target "cd $remote && runuser -u defaultuser -- env PYTHONPATH=$remote/lib HOME=$remote python3 -B -s torch_runtime.py run test.pt"
if [[ ${2:-} == --cva ]]; then
    target "cd $remote && runuser -u defaultuser -- env PYTHONPATH=$remote/lib HOME=$remote python3 -B -s cva_v2.py cva_2_1_5.pt"
fi
