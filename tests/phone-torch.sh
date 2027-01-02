#!/usr/bin/env bash
# Test the public ARM64 wheel against a synthetic model only, outside the app.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${1:?Usage: tests/phone-torch.sh root@phone}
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
uv pip install --no-config --python-version 3.11 --python-platform aarch64-unknown-linux-gnu \
    --target "$work/lib" --only-binary=:all: --index-url https://pypi.org/simple torch==2.8.0
remote=$(target 'runuser -u defaultuser -- mktemp -d /home/defaultuser/oura-runtime.XXXXXXXX')
[[ $remote =~ ^/home/defaultuser/oura-runtime\.[A-Za-z0-9]+$ ]]
tar -C "$work" -cf - lib test.pt torch_runtime.py | gzip -1 |
    target "runuser -u defaultuser -- tar -xzf - -C $remote"
target "cd $remote && runuser -u defaultuser -- env PYTHONPATH=$remote/lib HOME=$remote python3 -B -s torch_runtime.py run test.pt"
