#!/usr/bin/env bash
# Eagle OS - build the ISO locally inside a Debian trixie container.
#
# This is the same code path CI uses. Requires Docker; the host user needs
# membership in the docker group.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

command -v docker >/dev/null 2>&1 || {
    echo "docker is required" >&2
    exit 1
}

shopt -s nullglob
all_debs=(out/kernel/linux-image-*.deb)
debs=()
for deb in "${all_debs[@]}"; do
    case "$deb" in
        *-dbg*) continue ;; # debug-info packages are not bootable kernel images
    esac
    debs+=("$deb")
done
if [ "${#debs[@]}" -eq 0 ]; then
    if [ "${#all_debs[@]}" -eq 0 ]; then
        echo "No kernel packages found. Build them first: ./scripts/build-kernel.sh" >&2
    else
        echo "No usable kernel packages in out/kernel (only *-dbg* debs: ${all_debs[*]##*/})." >&2
        echo "Rebuild without debug packages: ./scripts/build-kernel.sh" >&2
    fi
    exit 1
fi
echo "Staged kernel packages:"
for deb in "${debs[@]}"; do
    printf '  %s\n' "${deb##*/}"
done

# Compile the Rust helper binaries in a clean trixie container first; build.sh
# stages out/helpers over the script fallbacks and gates the squashfs.
bash scripts/build-helpers.sh

docker run --privileged --rm \
    -v "$ROOT":/build \
    -w /build \
    -e KERNEL_DEBS=/build/out/kernel \
    -e WORK=/build/work/iso \
    debian:trixie \
    bash -euxo pipefail -c '
        apt-get update
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            live-build debootstrap xorriso squashfs-tools rsync ca-certificates \
            librsvg2-bin imagemagick isolinux syslinux-common syslinux-efi \
            grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed \
            mtools dosfstools apt-utils file
        bash config/live-build/build.sh
    '

sudo chown -R "$(id -u):$(id -g)" out work 2>/dev/null || true
echo "ISO available in: $ROOT/out"
ls -lh "$ROOT"/out/*.iso 2>/dev/null || true
