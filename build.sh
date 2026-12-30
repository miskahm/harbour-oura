#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
project=.
container=${SFBUILD_CONTAINER:-sfbuild}
target=${SFBUILD_TARGET:-SailfishOS-5.2.0.15-aarch64}
arch=${target##*-}
[[ $arch == aarch64 ]] || { echo "The Rust backend targets aarch64" >&2; exit 1; }
name=$(basename "$project"/*.desktop .desktop)
podman start "$container" >/dev/null
dir=$(podman exec "$container" mktemp -d /home/mersdk/oura.XXXXXXXX)
trap 'podman exec "$container" rm -rf "$dir"' EXIT
files=(src qml rpm icons CMakeLists.txt "$name.desktop" LICENSE)
./build-helper.sh
files+=(prebuilt/liboura_sailfish_helper.a)
tar -C "$project" -cf - "${files[@]}" | podman exec -i "$container" tar -C "$dir" -xf -
podman exec "$container" chown -R mersdk:mersdk "$dir"
podman exec -w "$dir" -e SUDO_USER=mersdk -e HOME=/home/mersdk "$container" mb2 -t "$target" build
mkdir -p dist
podman exec "$container" sh -c "cd $dir/RPMS && tar -cf - $name-[0-9]*.$arch.rpm" | tar -C dist -xf -
