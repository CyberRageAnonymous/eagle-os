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
PKGVER="${KDEB_PKGVERSION:-1.0-1}"
FRAGMENT="$ROOT/config/kernel/fragment.config"

log()  { printf '\033[1;33m[kernel]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;35m[kernel:warn]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[kernel:error]\033[0m %s\n' "$*" >&2; exit 1; }

for tool in curl tar xz sha256sum make dpkg-deb; do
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
# -mtune=generic, and the compressed boot stub resets KBUILD_CFLAGS without
# inheriting the architecture choice, so the stub used BMI1 and triple-faulted
# on baseline x86-64 CPUs (and on QEMU's qemu64).  Force the portable ISA for
# both the main kernel and the decompressor.
if ! grep -q -- '-march=x86-64' arch/x86/boot/compressed/Makefile; then
    sed -i '/^KBUILD_CFLAGS := -m/a KBUILD_CFLAGS += -march=x86-64 -mtune=generic' \
        arch/x86/boot/compressed/Makefile
fi
grep -q -- '-march=x86-64' arch/x86/boot/compressed/Makefile \
    || die "could not force the baseline ISA in the compressed boot stub"
export KCFLAGS="${KCFLAGS:-} -march=x86-64 -mtune=generic"
log "Forcing x86-64 baseline code generation for portable boot"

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
            cfg="$(find "$WORK/debconfig/usr/src" -type f -name 'config*' \
                | grep -E 'amd64' | grep -vE '_rt_' | sort -V | tail -n1 || true)"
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

# Hard safety net: settings that make a from-scratch Debian-config build fail
# or bloat the image even if the fragment was skipped.
#
# DEBUG_INFO is a hidden symbol in 6.12: it is selected by the "Debug
# information" choice, so disabling it alone leaves the choice (and the ~1 GB
# -dbg package) enabled.  Select DEBUG_INFO_NONE explicitly and clear every
# DWARF option.
scripts/config --file .config \
    --disable MODULE_SIG \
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

cp .config "$OUT/config-${VERSION}-eagle"
log "Configuration origin: $CONFIG_ORIGIN"
grep -E '^(CONFIG_LOCALVERSION|CONFIG_LOCALVERSION_AUTO|CONFIG_MODULE_SIG|CONFIG_DEBUG_INFO=|CONFIG_DEBUG_INFO_BTF|CONFIG_DEFAULT_HOSTNAME)=' .config || true

# ---------------------------------------------------------------------------
# 4. Build installable packages
# ---------------------------------------------------------------------------
log "Building kernel with $JOBS parallel jobs"
make -j"$JOBS" ARCH=x86_64 bindeb-pkg KDEB_PKGVERSION="$PKGVER"

log "Collecting packages"
found=0
for deb in "$WORK"/*.deb; do
    [ -e "$deb" ] || continue
    case "$deb" in
        *-dbg*)
            # Never ship or upload the debug package; it is ~1 GB and has no
            # bootable kernel image.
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
