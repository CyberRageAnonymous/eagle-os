#!/usr/bin/env bash
# Eagle OS - build the custom Linux kernel and emit Debian packages.
#
# The kernel is vanilla upstream source from kernel.org, built with a
# Debian-derived configuration (so hardware coverage matches Debian), then
# rebranded and slimmed down for the live image.
#
# Environment:
#   KERNEL_SERIES   upstream series to build              (default: 6.12)
#   KERNEL_VERSION  exact version, e.g. 6.12.48           (default: latest of series)
#   JOBS            parallel build jobs                   (default: nproc)
#   OUT             output directory for .deb packages    (default: <repo>/out/kernel)
#   WORK            scratch directory                     (default: <repo>/work-kernel)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SERIES="${KERNEL_SERIES:-6.12}"
VERSION="${KERNEL_VERSION:-}"
JOBS="${JOBS:-$(nproc)}"
OUT="${OUT:-$ROOT/out/kernel}"
WORK="${WORK:-$ROOT/work-kernel}"
BRAND_VERSION="$(sed -n 's/^VERSION_ID="\(.*\)"/\1/p' \
    "$ROOT/config/branding/os-release" 2>/dev/null | head -n1)"
PKGVER="${KDEB_PKGVERSION:-${BRAND_VERSION:-1.0.2}-1}"
FRAGMENT="$ROOT/config/kernel/fragment.config"

log()  { printf '\033[1;33m[kernel]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;35m[kernel:warn]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[kernel:error]\033[0m %s\n' "$*" >&2; exit 1; }

for tool in curl tar xz sha256sum make dpkg-deb objdump python3; do
    command -v "$tool" >/dev/null 2>&1 || die "required tool missing: $tool"
done

mkdir -p "$OUT" "$WORK"
cd "$WORK"

# ---------------------------------------------------------------------------
# 1. Resolve and download the upstream tarball
# ---------------------------------------------------------------------------
vdir="v${SERIES%%.*}.x"

if [ -z "$VERSION" ]; then
    log "Resolving latest ${SERIES}.y release from kernel.org"
    listing="$(curl -fsSL "https://cdn.kernel.org/pub/linux/kernel/${vdir}/")" \
        || die "cannot list https://cdn.kernel.org/pub/linux/kernel/${vdir}/"
    VERSION="$(printf '%s\n' "$listing" \
        | grep -oE "linux-${SERIES//./\\.}\.[0-9]+\.tar\.xz" \
        | sed -e 's/^linux-//' -e 's/\.tar\.xz$//' \
        | sort -V | tail -n1)"
    [ -n "$VERSION" ] || die "could not resolve a ${SERIES}.y release"
fi
log "Kernel version: $VERSION"

TARBALL="linux-${VERSION}.tar.xz"
if [ ! -s "$TARBALL" ]; then
    log "Downloading $TARBALL"
    curl -fSL --retry 5 --retry-delay 3 -o "$TARBALL.part" \
        "https://cdn.kernel.org/pub/linux/kernel/${vdir}/${TARBALL}"
    mv "$TARBALL.part" "$TARBALL"
fi
sha256sum "$TARBALL" | tee "$OUT/${TARBALL}.sha256"

SRC="$WORK/linux-$VERSION"
if [ ! -d "$SRC" ]; then
    log "Extracting $TARBALL"
    tar -xf "$TARBALL"
fi
[ -d "$SRC" ] || die "source tree missing after extraction: $SRC"
cd "$SRC"

# Ubuntu 25.10's GCC 15 defaults to x86-64-v3.  CONFIG_GENERIC_CPU only adds
# -mtune=generic, and both early-boot makefiles reset or discard KBUILD_CFLAGS
# without inheriting KCFLAGS, so the compressed boot stub and the EFI stub used
# BMI1/BMI2 and crashed on baseline x86-64 CPUs (and on QEMU's qemu64).
# Force the portable ISA for the main kernel (KCFLAGS), the decompressor, and
# the UEFI EFI stub (whose x86 Makefile ignores KCFLAGS).
if ! grep -q -- '-march=x86-64' arch/x86/boot/compressed/Makefile; then
    sed -i '/^KBUILD_CFLAGS := -m/a KBUILD_CFLAGS += -march=x86-64 -mtune=generic' \
        arch/x86/boot/compressed/Makefile
fi
grep -q -- '-march=x86-64' arch/x86/boot/compressed/Makefile \
    || die "could not force the baseline ISA in the compressed boot stub"
if ! grep -q -- '-march=x86-64' drivers/firmware/efi/libstub/Makefile; then
    sed -i '/^cflags-\$(CONFIG_X86_64)[[:space:]]*:= -mcmodel=small/a cflags-$(CONFIG_X86_64)\t+= -march=x86-64 -mtune=generic' \
        drivers/firmware/efi/libstub/Makefile
fi
grep -q -- '-march=x86-64' drivers/firmware/efi/libstub/Makefile \
    || die "could not force the baseline ISA in the EFI stub"
export KCFLAGS="${KCFLAGS:-} -march=x86-64 -mtune=generic"
log "Forcing x86-64 baseline code generation for portable boot"

# The kernel image package bundles the kernel and its modules. Declare the
# wireguard-modules virtual package it provides (CONFIG_WIREGUARD=m is built
# in the fragment) and its runtime dependencies. Without this, apt satisfies
# the wireguard package's wireguard-modules dependency with Debian's stock
# kernel, pulling linux-image-rt-amd64 into the image next to our kernel.
python3 - "$SRC/scripts/package/mkdebian" <<'PY'
import sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as handle:
    text = handle.read()
needle = "Package: $packagename-$version\nArchitecture: $debarch\n"
addition = (
    "Provides: wireguard-modules (= 1.0.0)\n"
    "Depends: kmod, initramfs-tools (>= 0.120+deb8u2) | linux-initramfs-tool\n"
)
if "Provides: wireguard-modules" not in text:
    if needle not in text:
        sys.exit("mkdebian image package stanza not found")
    text = text.replace(needle, needle + addition, 1)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)
PY
grep -q '^Provides: wireguard-modules' "$SRC/scripts/package/mkdebian" ||
    die "could not patch mkdebian with the wireguard-modules Provides"
log "Declaring wireguard-modules and runtime dependencies in the kernel package"

# ---------------------------------------------------------------------------
# 2. Prepare the base configuration (Debian's config when available)
# ---------------------------------------------------------------------------
BASE="$WORK/config-base"
if [ ! -s "$BASE" ]; then
    log "Looking for the Debian ${SERIES} kernel configuration"
    pool="$(curl -fsSL https://deb.debian.org/debian/pool/main/l/linux/ || true)"
    deb="$(printf '%s\n' "$pool" \
        | grep -oE "linux-config-${SERIES//./\\.}_[0-9][^\"]*_amd64\.deb" \
        | sort -V | tail -n1 || true)"
    if [ -n "$deb" ]; then
        log "Downloading $deb"
        if curl -fsSL -o "$WORK/linux-config.deb" \
            "https://deb.debian.org/debian/pool/main/l/linux/$deb"; then
            rm -rf "$WORK/debconfig"
            mkdir -p "$WORK/debconfig"
            dpkg-deb -x "$WORK/linux-config.deb" "$WORK/debconfig"
            # Prefer the generic amd64 config.  The linux-config package also
            # ships cloud-amd64 (no USB/input stack) and RT configs; a naive
            # sort picks cloud-amd64 because "cloud" sorts after "amd64".
            cfg="$(find "$WORK/debconfig/usr/src" -type f \
                -name 'config.amd64_none_amd64*' | sort -V | tail -n1 || true)"
            if [ -z "$cfg" ]; then
                cfg="$(find "$WORK/debconfig/usr/src" -type f -name 'config*' \
                    | grep -E 'amd64' | grep -vE 'cloud|_rt_|debug' \
                    | sort -V | tail -n1 || true)"
            fi
            if [ -z "$cfg" ]; then
                cfg="$(find "$WORK/debconfig/usr/src" -type f -name 'config*' \
                    | grep -E 'amd64' | sort -V | tail -n1 || true)"
            fi
            if [ -n "$cfg" ]; then
                case "$cfg" in
                    *.xz) xz -dc "$cfg" > "$WORK/config-base" ;;
                    *.gz) gzip -dc "$cfg" > "$WORK/config-base" ;;
                    *)    cp "$cfg" "$WORK/config-base" ;;
                esac
                log "Using Debian config: ${cfg#"$WORK/debconfig/"}"
            fi
        else
            warn "download failed: $deb"
        fi
    else
        warn "no linux-config-${SERIES} package found in the Debian pool"
    fi
fi

if [ -s "$BASE" ]; then
    cp "$BASE" .config
    CONFIG_ORIGIN="debian"
else
    warn "falling back to x86_64 defconfig (reduced hardware coverage)"
    make -s ARCH=x86_64 defconfig
    cp .config "$BASE"
    CONFIG_ORIGIN="defconfig"
fi

# ---------------------------------------------------------------------------
# 3. Apply the Eagle OS configuration fragment
# ---------------------------------------------------------------------------
if [ -f "$FRAGMENT" ]; then
    log "Applying config fragment: $FRAGMENT"
    while IFS= read -r raw || [ -n "$raw" ]; do
        line="${raw%%#*}"
        # trim surrounding whitespace
        line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        [ -z "$line" ] && continue
        case "$line" in
            CONFIG_*=*) ;;
            *) warn "ignoring malformed fragment line: $line"; continue ;;
        esac
        key="${line%%=*}"
        val="${line#*=}"
        sym="${key#CONFIG_}"
        case "$val" in
            y) scripts/config --file .config --enable  "$sym" ;;
            n) scripts/config --file .config --disable "$sym" ;;
            m) scripts/config --file .config --module  "$sym" ;;
            \"*)
                val="${val#\"}"; val="${val%\"}"
                scripts/config --file .config --set-str "$sym" "$val"
                ;;
            *) scripts/config --file .config --set-val "$sym" "$val" ;;
        esac
    done < "$FRAGMENT"
else
    warn "config fragment not found at $FRAGMENT"
fi

log "Resolving configuration (olddefconfig)"
make -s ARCH=x86_64 olddefconfig

# Extra checks: settings that make a from-scratch Debian-config build fail
# or bloat the image even if the fragment was skipped.
#
# DEBUG_INFO is a hidden symbol in 6.12: it is selected by the "Debug
# information" choice, so disabling it alone leaves the choice (and the ~1 GB
# -dbg package) enabled. Select DEBUG_INFO_NONE and clear every DWARF option.
scripts/config --file .config \
    --enable MODULE_SIG \
    --disable MODULE_SIG_FORCE \
    --disable MODULE_SIG_ALL \
    --set-str SYSTEM_TRUSTED_KEYS "" \
    --set-str SYSTEM_REVOCATION_KEYS "" \
    --enable DEBUG_INFO_NONE \
    --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT \
    --disable DEBUG_INFO_DWARF4 \
    --disable DEBUG_INFO_DWARF5 \
    --disable DEBUG_INFO_BTF \
    --disable DEBUG_INFO_BTF_MODULES \
    --disable GDB_SCRIPTS \
    --disable GCC_PLUGINS \
    --disable WERROR
make -s ARCH=x86_64 olddefconfig

if grep -q '^CONFIG_DEBUG_INFO=y' .config; then
    die "debug info is still enabled after the safety net"
fi

# Input/USB checks. A kernel with no USB mouse, PS/2 touchpad or USB
# stick cannot ship. USB_SUPPORT is a hidden gate: if it is missing,
# olddefconfig drops every CONFIG_USB_* line.
input_required=(
    USB_SUPPORT USB USB_XHCI_HCD USB_EHCI_HCD USB_OHCI_HCD USB_UHCI_HCD
    USB_STORAGE USB_HID HID HID_GENERIC INPUT_EVDEV INPUT_MOUSE MOUSE_PS2
    MOUSE_PS2_SYNAPTICS MOUSE_PS2_ELANTECH MOUSE_PS2_VMMOUSE
    I2C_HID I2C_HID_ACPI
)
for sym in "${input_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required input/USB symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
log "OK: USB, HID, PS/2 and I2C input drivers are built in"

# UEFI firmware support and the live-image filesystems.  These can be absent
# from a minimal/cloud config while the kernel still compiles, which produces
# an ISO that cannot hand off under OVMF or mount its squashfs root.
firmware_required=(
    EFI EFI_STUB EFI_PARTITION EFIVAR_FS FB_EFI FRAMEBUFFER_CONSOLE VT
)
for sym in "${firmware_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required UEFI/framebuffer symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
live_required=(SQUASHFS SQUASHFS_XZ SQUASHFS_ZSTD OVERLAY_FS BLK_DEV_LOOP ISO9660_FS)
for sym in "${live_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required live-image symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
storage_required=(
    SATA_AHCI ATA_PIIX ATA_GENERIC BLK_DEV_SD BLK_DEV_SR CDROM NVME_CORE BLK_DEV_NVME
)
for sym in "${storage_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required storage symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
log "OK: UEFI handoff, framebuffer console, live-image filesystems and storage drivers are built in"

# Performance and size tuning must survive olddefconfig as well.  These
# options are what keep the live initramfs small and the desktop responsive.
performance_required=(
    PREEMPT PREEMPT_DYNAMIC TRANSPARENT_HUGEPAGE TRANSPARENT_HUGEPAGE_MADVISE
    KALLSYMS MODULE_COMPRESS MODULE_COMPRESS_ZSTD
)
for sym in "${performance_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required performance symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
performance_disabled=(
    PREEMPT_VOLUNTARY PREEMPT_NONE TRANSPARENT_HUGEPAGE_ALWAYS KALLSYMS_ALL
    SLUB_DEBUG MAXSMP INIT_ON_ALLOC_DEFAULT_ON MODULE_COMPRESS_XZ
    MODULE_COMPRESS_GZIP
)
for sym in "${performance_disabled[@]}"; do
    if grep -q "^CONFIG_${sym}=y$" .config; then
        die "performance symbol CONFIG_${sym}=y must stay disabled in the final kernel config"
    fi
done
if ! grep -qx 'CONFIG_NR_CPUS=64' .config; then
    die "CONFIG_NR_CPUS must stay 64 (MAXSMP is disabled)"
fi
log "OK: preemption, THP, module compression and size tuning are configured"

# AppArmor and the hardening options must survive olddefconfig as well.
security_required=(
    SECURITY SECURITY_APPARMOR SECURITY_YAMA SECURITY_LANDLOCK
    HARDENED_USERCOPY FORTIFY_SOURCE STACKPROTECTOR_STRONG RANDOMIZE_BASE
    STRICT_KERNEL_RWX STRICT_MODULE_RWX SLAB_FREELIST_RANDOM
    SLAB_FREELIST_HARDENED SECCOMP SECCOMP_FILTER
)
for sym in "${security_required[@]}"; do
    if ! grep -q "^CONFIG_${sym}=y$" .config; then
        die "required hardening symbol CONFIG_${sym}=y is missing from the final kernel config"
    fi
done
# SECURITY_APPARMOR_BOOTPARAM_VALUE was removed in 6.12: AppArmor defaults to
# enabled (apparmor_enabled = 1) and only needs to be present in the LSM list.
if ! grep -qiE '^CONFIG_LSM="[^"]*apparmor' .config; then
    die "AppArmor is missing from the CONFIG_LSM order"
fi
# SECURITY_LOCKDOWN_LSM selects MODULE_SIG, so signature support is built in.
# Enforcement is what would block unsigned DKMS/out-of-tree modules.
if grep -q '^CONFIG_MODULE_SIG_FORCE=y$' .config; then
    die "MODULE_SIG_FORCE is enabled; unsigned out-of-tree modules would not load"
fi
log "OK: AppArmor and kernel hardening options are built in (module signing not enforced)"

cp .config "$OUT/config-${VERSION}-eagle"
log "Configuration origin: $CONFIG_ORIGIN"
grep -E '^(CONFIG_LOCALVERSION|CONFIG_LOCALVERSION_AUTO|CONFIG_MODULE_SIG|CONFIG_DEBUG_INFO=|CONFIG_DEBUG_INFO_BTF|CONFIG_DEFAULT_HOSTNAME)=' .config || true

# ---------------------------------------------------------------------------
# 4. Build installable packages
# ---------------------------------------------------------------------------
log "Building kernel with $JOBS parallel jobs"
make -j"$JOBS" ARCH=x86_64 bindeb-pkg KDEB_PKGVERSION="$PKGVER"

# A compiler can still be configured with an x86-64-v3 default (Ubuntu 25.10's
# GCC 15 was), and both early-boot makefiles drop KBUILD_CFLAGS/KCFLAGS.
# Fail the build if the decompressor or EFI stub contains one: it faults
# before the kernel banner on baseline x86-64 CPUs. Only those two are checked.
#
# zstd ships runtime-dispatched *_bmi2 functions built with
# __attribute__((target("bmi2"))) and selected through ZSTD_cpuSupportsBmi2(),
# so BMI instructions inside those functions are safe and expected.  Every
# other early-boot function must stay baseline.
log "Checking early-boot objects for unsupported x86-64-v3 instructions"
early_objects=()
for dir in arch/x86/boot/compressed drivers/firmware/efi/libstub; do
    mapfile -d '' -t dir_objects < <(find "$dir" -maxdepth 1 -name '*.o' ! -name 'piggy.o' -print0 2>/dev/null)
    [ "${#dir_objects[@]}" -gt 0 ] || die "no compiled objects found in $dir; cannot verify the baseline ISA"
    early_objects+=("${dir_objects[@]}")
done
disasm="$WORK/early-boot-disassembly.txt"
objdump -d "${early_objects[@]}" >"$disasm" 2>/dev/null \
    || die "objdump failed on the early-boot objects; cannot verify the baseline ISA"
isa_filter="$ROOT/scripts/early-boot-isa-check.awk"
[ -r "$isa_filter" ] || die "missing early-boot ISA filter: $isa_filter"
bmi_hits="$(awk -f "$isa_filter" "$disasm")"
rm -f "$disasm"
if [ -n "$bmi_hits" ]; then
    printf '%s\n' "$bmi_hits" | head -n 20 >&2
    die "early-boot code contains BMI/ADX instructions; baseline x86-64 boot would fail"
fi
log "OK: early-boot code targets baseline x86-64"

log "Collecting packages"
found=0
for deb in "$WORK"/*.deb; do
    [ -e "$deb" ] || continue
    case "$deb" in
        *-dbg*)
            # Skip the debug package (~1 GB, no bootable image).
            log "skipping debug package: $(basename "$deb")"
            continue
            ;;
    esac
    cp -f "$deb" "$OUT/"
    found=1
done
[ "$found" -eq 1 ] || die "no .deb files produced by bindeb-pkg"

image_deb="$(find "$OUT" -maxdepth 1 -name 'linux-image-*.deb' ! -name '*-dbg*' | head -n1 || true)"
[ -n "$image_deb" ] || die "linux-image package not produced"
if ! dpkg-deb -f "$image_deb" Provides 2>/dev/null | grep -q 'wireguard-modules'; then
    die "kernel package is missing Provides: wireguard-modules"
fi
if ! dpkg-deb -f "$image_deb" Depends 2>/dev/null | grep -q 'initramfs-tools'; then
    die "kernel package is missing its initramfs-tools dependency"
fi
log "OK: kernel package declares wireguard-modules and initramfs-tools"

{
    echo "kernel_version=$VERSION"
    echo "series=$SERIES"
    echo "config_origin=$CONFIG_ORIGIN"
    echo "built_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "compiler=$(make -s ARCH=x86_64 kernelrelease 2>/dev/null || true)"
    echo "image_package=$(basename "$image_deb")"
    echo "tarball_sha256=$(sha256sum "$TARBALL" | cut -d' ' -f1)"
} > "$OUT/kernel-build-info.txt"

log "Done. Packages in $OUT:"
ls -lh "$OUT"/*.deb
