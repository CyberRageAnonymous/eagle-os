#!/usr/bin/env bash
# Eagle OS - assemble the live ISO with live-build.
#
# Intended to run as root inside a Debian trixie container:
#   docker run --privileged -v "$PWD":/build -w /build debian:trixie \
#       bash config/live-build/build.sh
#
# Environment:
#   WORK         build directory            (default: <repo>/work/iso)
#   OUT          output directory           (default: <repo>/out)
#   KERNEL_DEBS  directory with kernel .debs (default: <repo>/out/kernel)
#   HELPERS_DIR  directory with Rust helper binaries (default: <repo>/out/helpers)
#   VERSION      image version string       (default: VERSION_ID from branding)
#   COMPRESSION  squashfs compression xz|zstd (default: zstd; xz is a manual override)
#   SQUASHFS_LEVEL  optional mksquashfs compression level (default: 19 for zstd)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
WORK="${WORK:-$ROOT/work/iso}"
OUT="${OUT:-$ROOT/out}"
KERNEL_DEBS="${KERNEL_DEBS:-$ROOT/out/kernel}"
HELPERS_DIR="${HELPERS_DIR:-$ROOT/out/helpers}"

log()  { printf '\033[1;36m[iso]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;35m[iso:warn]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[iso:error]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "must run as root (debootstrap needs it)"

BRAND_VERSION="$(sed -n 's/^VERSION_ID="\(.*\)"/\1/p' \
    "$ROOT/config/branding/os-release" 2>/dev/null | head -n1)"
VERSION="${VERSION:-${BRAND_VERSION:-1.0.2}}"
IMAGE_NAME="eagle-os"
DISTRIBUTION="trixie"
SQUASHFS_COMPRESSION="${COMPRESSION:-zstd}"
case "$SQUASHFS_COMPRESSION" in
    xz|zstd) ;;
    *) die "unsupported COMPRESSION '$SQUASHFS_COMPRESSION' (expected xz or zstd)" ;;
esac
SQUASHFS_LEVEL="${SQUASHFS_LEVEL:-}"
if [ -z "$SQUASHFS_LEVEL" ] && [ "$SQUASHFS_COMPRESSION" = "zstd" ]; then
    SQUASHFS_LEVEL=19
fi
if [ -n "$SQUASHFS_LEVEL" ] && ! [[ "$SQUASHFS_LEVEL" =~ ^[0-9]+$ ]]; then
    die "SQUASHFS_LEVEL must be a number"
fi

for tool in lb debootstrap mksquashfs xorriso file; do
    command -v "$tool" >/dev/null 2>&1 || die "missing tool: $tool"
done

# ---------------------------------------------------------------------------
# 1. Fresh build directory with the live-build configuration
# ---------------------------------------------------------------------------
log "Preparing build tree: $WORK"
rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
cp -a "$ROOT/config" "$WORK/config"

# Stage the Rust helper binaries over the Bash/Python fallbacks copied from
# config/. scripts/build-helpers.sh builds them in a trixie container so they
# link against the target glibc.
HELPER_BINS=(eagle-info eagle-wallpaper-init eagle-xfdesktop eagle-trust-launchers)
[ -d "$HELPERS_DIR" ] || die "helper directory not found: $HELPERS_DIR (run scripts/build-helpers.sh)"
for helper in "${HELPER_BINS[@]}"; do
    src="$HELPERS_DIR/$helper"
    [ -f "$src" ] && [ -x "$src" ] || die "missing executable helper binary: $src"
    desc="$(file -b "$src" 2>/dev/null || true)"
    case "$desc" in
        "ELF 64-bit LSB "*"x86-64"*) ;;
        *) die "helper $src is not an x86-64 ELF binary ($desc)" ;;
    esac
    install -m 0755 "$src" "$WORK/config/includes.chroot/usr/local/bin/$helper"
done
log "Staged Rust helper binaries: ${HELPER_BINS[*]}"

# The kernel ships as local packages, not from the archive. The debug
# package (~1 GB) is not the kernel image.
shopt -s nullglob
kernel_debs=()
for deb in "$KERNEL_DEBS"/linux-image-*.deb; do
    case "$deb" in
        *-dbg*) continue ;;
    esac
    kernel_debs+=("$deb")
done
[ "${#kernel_debs[@]}" -gt 0 ] || die "no usable linux-image-*.deb in $KERNEL_DEBS"

# live-build installs and copies ${KERNEL_PACKAGE}-${KERNEL_FLAVOUR}; derive both
# from the actual package filename so the custom kernel is picked up.
mapfile -t sorted_debs < <(printf '%s\n' "${kernel_debs[@]}" | sort -V)
KERNEL_DEB="$(basename "${sorted_debs[${#sorted_debs[@]}-1]}")"
KREL="${KERNEL_DEB#linux-image-}"
KREL="${KREL%%_*}"
case "$KREL" in
    *-eagle) KERNEL_FLAVOUR="eagle" ;;
    *) die "unexpected kernel release '$KREL' (expected a -eagle suffix)" ;;
esac
KERNEL_PACKAGE="linux-image-${KREL%-"$KERNEL_FLAVOUR"}"
KERNEL_DEB_VERSION="${KERNEL_DEB#*_}"
KERNEL_DEB_VERSION="${KERNEL_DEB_VERSION%%_*}"
case "$KERNEL_DEB_VERSION" in
    "${VERSION}-"*) ;;
    *) die "kernel package version '$KERNEL_DEB_VERSION' does not match image version '$VERSION' (stale kernel .deb in $KERNEL_DEBS?)" ;;
esac
log "Kernel package: ${KERNEL_PACKAGE}-${KERNEL_FLAVOUR} ${KERNEL_DEB_VERSION} (${KERNEL_DEB})"

# Stage only the image package; debug, headers and linux-libc-dev stay out.
mkdir -p "$WORK/config/packages.chroot"
staged=0
for deb in "$KERNEL_DEBS/${KERNEL_PACKAGE}-${KERNEL_FLAVOUR}"_*.deb; do
    cp -f "$deb" "$WORK/config/packages.chroot/"
    staged=$((staged + 1))
done
[ "$staged" -gt 0 ] || die "no ${KERNEL_PACKAGE}-${KERNEL_FLAVOUR} package in $KERNEL_DEBS"
log "Staged ${staged} kernel image package(s)"

# Package lists -> live-build package-lists format. Extra lists are optional.
mkdir -p "$WORK/config/package-lists"
shopt -s nullglob
package_lists=("$ROOT"/config/live-build/packages*.list.chroot)
[ "${#package_lists[@]}" -gt 0 ] || die "no package lists in $ROOT/config/live-build"
for list in "${package_lists[@]}"; do
    cp -f "$list" "$WORK/config/package-lists/$(basename "$list")"
done
log "Staged ${#package_lists[@]} package list(s)"

# ---------------------------------------------------------------------------
# 2. Branding staging area + rendered raster assets
# ---------------------------------------------------------------------------
STAGE="$WORK/config/includes.chroot/usr/share/eagle/branding-staging"
mkdir -p "$STAGE"
if [ -d "$ROOT/config/branding" ]; then
    cp -a "$ROOT/config/branding/." "$STAGE/"
fi

render() { # render <svg> <width> <height> <out.png>
    local svg="$1" w="$2" h="$3" out="$4"
    mkdir -p "$(dirname "$out")"
    if command -v rsvg-convert >/dev/null 2>&1; then
        rsvg-convert -w "$w" -h "$h" -o "$out" "$svg"
    elif command -v convert >/dev/null 2>&1; then
        convert -background none -density 192 "$svg" -resize "${w}x${h}!" "$out"
    else
        die "no SVG renderer (install librsvg2-bin or imagemagick)"
    fi
}

WALL_DIR="$ROOT/config/branding/wallpapers"
BG="$WORK/config/includes.chroot/usr/share/backgrounds/eagle"
GRUB_THEME="$WORK/config/includes.chroot/boot/grub/themes/eagle"
mkdir -p "$BG" "$GRUB_THEME"
if [ -d "$WALL_DIR" ]; then
    log "Installing wallpapers and boot art"
    # Ship every wallpaper PNG except the alias names generated below, which
    # would otherwise be copied over themselves.
    while IFS= read -r -d '' png; do
        name="$(basename "$png")"
        case "$name" in
            eagle-wallpaper.png|eagle-wallpaper-1440p.png|eagle-wallpaper-4k.png)
                continue
                ;;
        esac
        cp -f "$png" "$BG/$name"
    done < <(find "$WALL_DIR" -maxdepth 2 -type f -name '*.png' -print0)

    # Default wallpaper: the cobalt crest artwork, centre-cropped to 16:9.
    DEFAULT_SRC=""
    for candidate in \
        "$WALL_DIR/source/cobalt-halo.png" \
        "$WALL_DIR/eagle-wallpaper.png" \
        "$WALL_DIR/cobalt-waves.png"; do
        if [ -f "$candidate" ]; then
            DEFAULT_SRC="$candidate"
            break
        fi
    done
    if [ -n "$DEFAULT_SRC" ]; then
        if command -v convert >/dev/null 2>&1; then
            convert "$DEFAULT_SRC" -resize '1920x1080^' -gravity center \
                -extent 1920x1080 "$BG/eagle-wallpaper.png"
        else
            warn "ImageMagick convert not found; shipping uncropped default wallpaper"
            cp -f "$DEFAULT_SRC" "$BG/eagle-wallpaper.png"
        fi
        cp -f "$BG/eagle-wallpaper.png" "$GRUB_THEME/background.png"
        log "installed default wallpaper and GRUB background"
    else
        warn "no default wallpaper source found"
    fi
    if [ -f "$ROOT/config/branding/grub/theme.txt" ]; then
        cp -f "$ROOT/config/branding/grub/theme.txt" "$GRUB_THEME/theme.txt"
    fi
    # The staging copy is only used by hooks; source art is already shipped as
    # final PNGs, so keep it out of the image to save space.
    rm -rf "$STAGE/wallpapers/source"
else
    warn "branding wallpapers directory missing"
fi

# Bootloader splash: live-build renders config/bootloaders/splash.svg itself
# (800x600 GRUB) using rsvg-convert inside the chroot.
mkdir -p "$WORK/config/bootloaders"
if [ -f "$ROOT/config/branding/syslinux/splash.svg" ]; then
    cp -f "$ROOT/config/branding/syslinux/splash.svg" \
        "$WORK/config/bootloaders/splash.svg"
else
    warn "splash SVG missing; live-build will use its default splash"
fi

# ---------------------------------------------------------------------------
# 3. Configure and build
# ---------------------------------------------------------------------------
cd "$WORK"

HELP="$(lb config --help 2>&1 || true)"
has_opt() { printf '%s\n' "$HELP" | grep -q -- "$1"; }

ARGS=(
    --distribution "$DISTRIBUTION"
    --architecture amd64
    --binary-images iso-hybrid
    --archive-areas "main contrib non-free non-free-firmware"
    --mirror-bootstrap "https://deb.debian.org/debian/"
    --mirror-chroot "https://deb.debian.org/debian/"
    --mirror-binary "https://deb.debian.org/debian/"
    --image-name "$IMAGE_NAME"
    --iso-application "Eagle OS"
    --iso-publisher "Eagle OS Project - https://github.com/CyberRageAnonymous/eagle-os"
    --iso-volume "EAGLE_OS"
    --linux-packages "$KERNEL_PACKAGE"
    --linux-flavours "$KERNEL_FLAVOUR"
    --debian-installer none
    # Use GRUB for both firmware paths so the same marker search and
    # installed-system default work on BIOS and UEFI.
    --bootloaders "grub-pc,grub-efi"
    # The preferred console (the last console= option) must be the local VGA
    # console, not the serial port. The installer writes its smoke-test
    # marker to /dev/ttyS0, and kernel messages reach both.
    # Plymouth stays off on the install-only medium: a graphical splash that
    # exits while the text installer starts can leave the VM display black.
    # The installed system keeps its branded Plymouth splash. consoleblank=0
    # keeps long installer questions visible instead of blanking tty1.
    --bootappend-live "boot=live components live-config.noautologin quiet plymouth.enable=0 loglevel=3 systemd.show_status=0 hostname=eagle-os locales=en_US.UTF-8 timezone=UTC keyboard-layouts=us console=ttyS0,115200n8 console=tty0 consoleblank=0"
    --bootappend-live-failsafe "boot=live components plymouth.enable=0 loglevel=3 systemd.show_status=0 hostname=eagle-os locales=en_US.UTF-8 timezone=UTC keyboard-layouts=us noswap noapic noapm nodma nomce nolapic nomodeset nosmp vga=normal console=tty0 consoleblank=0"
    --memtest none
    --apt-indices false
    --checksums sha256
    --chroot-squashfs-compression-type "$SQUASHFS_COMPRESSION"
    --debootstrap-options "--variant=minbase"
)

if [ -n "$SQUASHFS_LEVEL" ]; then
    ARGS+=(--chroot-squashfs-compression-level "$SQUASHFS_LEVEL")
fi
if has_opt "--apt-recommends"; then
    ARGS+=(--apt-recommends false)
fi
log "Squashfs compression: ${SQUASHFS_COMPRESSION}${SQUASHFS_LEVEL:+ (level $SQUASHFS_LEVEL)}"
# Secure Boot: live-build ships shim + signed GRUB, but our custom kernel is
# unsigned, so firmware would reject it. Boot with Secure Boot disabled.
log "UEFI Secure Boot: shim present, custom kernel unsigned (disable Secure Boot to boot)"

log "lb config (${#ARGS[@]} options)"
lb config "${ARGS[@]}"

log "lb build (this takes a while)"
lb build

# ---------------------------------------------------------------------------
# 4. Collect and verify the image
# ---------------------------------------------------------------------------
shopt -s nullglob
isos=("$WORK"/*.iso "$WORK"/binary/*.iso)
[ "${#isos[@]}" -gt 0 ] || die "live-build did not produce an ISO"
SRC_ISO="${isos[0]}"
for candidate in "${isos[@]}"; do
    if [ "$(stat -c%s "$candidate")" -gt "$(stat -c%s "$SRC_ISO")" ]; then
        SRC_ISO="$candidate"
    fi
done

FINAL_ISO="$OUT/${IMAGE_NAME}-${VERSION}-amd64.hybrid.iso"
cp -f "$SRC_ISO" "$FINAL_ISO"
log "ISO written: $FINAL_ISO ($(du -h "$FINAL_ISO" | cut -f1))"
( cd "$OUT" && sha256sum "$(basename "$FINAL_ISO")" | tee "$(basename "$FINAL_ISO").sha256" )

# Verify the squashfs really contains our identity.
SQUASH="$WORK/binary/live/filesystem.squashfs"
if [ -f "$SQUASH" ] && command -v unsquashfs >/dev/null 2>&1; then
    log "Verifying image contents"
    if unsquashfs -cat "$SQUASH" etc/os-release 2>/dev/null | grep -q 'NAME="Eagle OS"'; then
        log "OK: /etc/os-release is branded"
    else
        warn "could not confirm branded /etc/os-release in squashfs"
    fi
    if unsquashfs -cat "$SQUASH" etc/os-release 2>/dev/null |
        grep -qxF "VERSION_ID=\"${VERSION}\""; then
        log "OK: /etc/os-release VERSION_ID matches ${VERSION}"
    else
        die "/etc/os-release VERSION_ID does not match image version ${VERSION}"
    fi
    if unsquashfs -cat "$SQUASH" etc/os-release 2>/dev/null |
        grep -qxF 'VERSION_CODENAME=genesis'; then
        log "OK: /etc/os-release codename is genesis"
    else
        die "/etc/os-release VERSION_CODENAME is not genesis"
    fi
    # The custom kernel package Provides wireguard-modules, so apt must not
    # pull a stock Debian kernel alongside it. Only the Eagle kernel package,
    # its /boot files and its module tree may exist in the image.
    image_kernel_pkgs="$(unsquashfs -cat "$SQUASH" var/lib/dpkg/status 2>/dev/null |
        awk '/^Package: linux-image/ { print $2 }' | sort)"
    if [ "$image_kernel_pkgs" = "${KERNEL_PACKAGE}-${KERNEL_FLAVOUR}" ]; then
        log "OK: only the Eagle kernel package is installed"
    else
        printf '%s\n' "$image_kernel_pkgs" >&2
        die "unexpected kernel packages in image (expected only ${KERNEL_PACKAGE}-${KERNEL_FLAVOUR})"
    fi
    if unsquashfs -cat "$SQUASH" var/lib/dpkg/status 2>/dev/null |
        awk -v pkg="${KERNEL_PACKAGE}-${KERNEL_FLAVOUR}" '
            BEGIN { RS = ""; FS = "\n"; found = 0 }
            {
                is_pkg = 0
                has_provides = 0
                for (i = 1; i <= NF; i++) {
                    if ($i == "Package: " pkg) is_pkg = 1
                    if ($i ~ /^Provides: .*wireguard-modules/) has_provides = 1
                }
                if (is_pkg && has_provides) found = 1
            }
            END { exit !found }
        '; then
        log "OK: Eagle kernel package provides wireguard-modules"
    else
        die "Eagle kernel package does not declare Provides: wireguard-modules"
    fi
    boot_kernel_files="$(unsquashfs -ll "$SQUASH" boot 2>/dev/null |
        grep -oE 'squashfs-root/boot/(vmlinuz|initrd\.img|config|System\.map)-[^/[:space:]]+' |
        sed 's#.*/##' | sort -u)"
    expected_boot_files="$(printf 'System.map-%s\nconfig-%s\ninitrd.img-%s\nvmlinuz-%s\n' \
        "$KREL" "$KREL" "$KREL" "$KREL")"
    if [ "$boot_kernel_files" = "$expected_boot_files" ]; then
        log "OK: /boot contains only the ${KREL} kernel and initramfs"
    else
        printf '%s\n' "$boot_kernel_files" >&2
        die "/boot contains unexpected or missing kernel artifacts (expected only ${KREL})"
    fi
    module_dirs="$(unsquashfs -ll "$SQUASH" usr/lib/modules 2>/dev/null |
        grep -oE 'squashfs-root/usr/lib/modules/[^/[:space:]]+$' |
        sed 's#.*/##' | sort -u)"
    if [ "$module_dirs" = "$KREL" ]; then
        log "OK: /usr/lib/modules contains only the ${KREL} module tree"
    else
        printf '%s\n' "$module_dirs" >&2
        die "/usr/lib/modules contains unexpected kernel module trees"
    fi
    # Boot-time services, timers and sockets: only intentional units may be
    # enabled. Package postinst scripts in the chroot otherwise enable mail,
    # proxy, flow, DNS, integrity and optional security daemons on a live ISO.
    unit_links="$(unsquashfs -ll "$SQUASH" etc/systemd/system 2>/dev/null |
        awk '/ -> / {
            for (i = 1; i <= NF; i++)
                if ($i == "->") { print $(i - 1); break }
        }')"
    forbidden_units=(
        certmonger.service certspotter.service
        exim4.service exim4-base.service exim4-base.timer
        ffproxy.service fwlogwatch.service gnunet.service mosquitto.service
        nfdump.service notus-scanner.service openvpn.service
        proxsmtp.service proxsmtp.target samhain.service
        shadowsocks-libev.service softflowd.service stunnel.target
        xinetd.service dnscrypt-proxy-resolvconf.service
        dnss.service dnss.socket rsyslog.service
        lm-sensors.service smartmontools.service uuidd.service uuidd.socket
        cron.service acpi-support.service
        nvmefc-boot-connections.service nvmf-autoconnect.service
        blueman-mechanism.service
        clamav-freshclam-once.service clamav-freshclam-once.timer
        chkrootkit.service chkrootkit.timer lynis.service lynis.timer
        privoxy-cleanup.service privoxy-cleanup.timer
        xfs_scrub_all.service xfs_scrub_all.timer
        dpkg-db-backup.service dpkg-db-backup.timer
        logrotate.service logrotate.timer fstrim.service fstrim.timer
        avahi-daemon.service avahi-daemon.socket iodined.service
        usbguard.service usbguard-dbus.service
    )
    still_enabled=()
    for unit in "${forbidden_units[@]}"; do
        if printf '%s\n' "$unit_links" |
            grep -qE "\\.wants/${unit//./\\.}\$"; then
            still_enabled+=("$unit")
        fi
    done
    if [ "${#still_enabled[@]}" -eq 0 ]; then
        log "OK: unintended daemons, timers and sockets are not enabled"
    else
        printf '%s\n' "${still_enabled[@]}" >&2
        die "unintended units are still enabled in the image"
    fi
    stale_aliases=()
    for alias in dbus-org.freedesktop.Avahi.service syslog.service smartd.service; do
        if printf '%s\n' "$unit_links" |
            grep -qE "/etc/systemd/system/${alias//./\\.}\$"; then
            stale_aliases+=("$alias")
        fi
    done
    if [ "${#stale_aliases[@]}" -eq 0 ]; then
        log "OK: stale masked-unit and syslog aliases are absent"
    else
        printf '%s\n' "${stale_aliases[@]}" >&2
        die "stale unit aliases remain in the image"
    fi
    for required_link in \
        multi-user.target.wants/NetworkManager.service \
        bluetooth.target.wants/bluetooth.service \
        sockets.target.wants/cups.socket \
        multi-user.target.wants/ufw.service \
        multi-user.target.wants/auditd.service \
        sysinit.target.wants/apparmor.service; do
        if printf '%s\n' "$unit_links" |
            grep -qxF "squashfs-root/etc/systemd/system/$required_link"; then
            continue
        fi
        die "required enablement link is missing: $required_link"
    done
    log "OK: networking, Bluetooth, CUPS socket, firewall, auditd and AppArmor stay enabled"
    autostart_paths="$(unsquashfs -ll "$SQUASH" etc/xdg/autostart 2>/dev/null |
        grep -oE 'squashfs-root/etc/xdg/autostart/[^[:space:]]+' | sort -u)"
    pruned_autostart=(blueman.desktop solaar.desktop print-applet.desktop
        opensnitch_ui.desktop usbauth-notifier.desktop kglobalacceld.desktop
        org.gnome.SettingsDaemon.DiskUtilityNotify.desktop
        eagle-wallpaper.desktop)
    leaked_autostart=()
    for entry in "${pruned_autostart[@]}"; do
        if printf '%s\n' "$autostart_paths" |
            grep -qxF "squashfs-root/etc/xdg/autostart/$entry"; then
            leaked_autostart+=("$entry")
        fi
    done
    if [ "${#leaked_autostart[@]}" -eq 0 ]; then
        log "OK: optional tray applets and the duplicate wallpaper entry are not auto-started"
    else
        printf '%s\n' "${leaked_autostart[@]}" >&2
        die "pruned XDG autostart entries are still present"
    fi
    for entry in eagle-trust-launchers.desktop \
        nm-applet.desktop lxpolkit.desktop light-locker.desktop \
        xfsettingsd.desktop xfce4-power-manager.desktop xfce4-notifyd.desktop; do
        if printf '%s\n' "$autostart_paths" |
            grep -qxF "squashfs-root/etc/xdg/autostart/$entry"; then
            continue
        fi
        die "required XDG autostart entry is missing: $entry"
    done
    log "OK: required Xfce and Eagle autostart entries remain"
    # The Rust helpers must be the x86-64 ELF binaries staged at build time,
    # not the readable script fallbacks. eagle-trust-launchers calls gio, so
    # its package must be in the image.
    rm -rf "$WORK/helpers-check"
    if unsquashfs -no-progress -d "$WORK/helpers-check" "$SQUASH" \
        "${HELPER_BINS[@]/#/usr/local/bin/}" >/dev/null 2>&1; then
        for helper in "${HELPER_BINS[@]}"; do
            staged="$WORK/helpers-check/usr/local/bin/$helper"
            [ -f "$staged" ] && [ -x "$staged" ] ||
                die "image helper is missing or not executable: /usr/local/bin/$helper"
            desc="$(file -b "$staged" 2>/dev/null || true)"
            case "$desc" in
                "ELF 64-bit LSB "*"x86-64"*) ;;
                *) die "image helper is not an x86-64 ELF binary: /usr/local/bin/$helper ($desc)" ;;
            esac
            cmp -s "$staged" "$HELPERS_DIR/$helper" ||
                die "image helper differs from the staged Rust binary: /usr/local/bin/$helper"
        done
        log "OK: Rust helpers are installed as x86-64 ELF binaries"
    else
        die "could not extract the helper binaries from the squashfs image"
    fi
    if unsquashfs -ll "$SQUASH" usr/bin/gio 2>/dev/null |
        grep -q 'squashfs-root/usr/bin/gio$'; then
        log "OK: gio is installed for eagle-trust-launchers"
    else
        die "gio (/usr/bin/gio from libglib2.0-bin) is missing from the image"
    fi
    if unsquashfs -cat "$SQUASH" etc/hostname 2>/dev/null | grep -qx 'eagle-os'; then
        log "OK: hostname is eagle-os"
    else
        warn "could not confirm hostname in squashfs"
    fi
    if unsquashfs -cat "$SQUASH" usr/share/plymouth/themes/eagle/eagle.plymouth 2>/dev/null | grep -q 'Eagle OS'; then
        log "OK: plymouth theme installed"
    else
        warn "plymouth theme missing from image"
    fi
    grub_defaults="$(unsquashfs -cat "$SQUASH" etc/default/grub 2>/dev/null || true)"
    if grep -q '^GRUB_TIMEOUT=2$' <<<"$grub_defaults" &&
        grep -q '^GRUB_TIMEOUT_STYLE=hidden$' <<<"$grub_defaults" &&
        grep -q '^GRUB_RECORDFAIL_TIMEOUT=2$' <<<"$grub_defaults" &&
        grep -q '^GRUB_TERMINAL=console$' <<<"$grub_defaults" &&
        ! grep -q '^GRUB_THEME=' <<<"$grub_defaults"; then
        log "OK: installed GRUB defaults to hidden text auto-boot"
    else
        die "installed /etc/default/grub is missing hidden text auto-boot settings"
    fi
    if unsquashfs -cat "$SQUASH" etc/default/grub.d/01_hardening.cfg >/dev/null 2>&1; then
        die "hardening-runtime GRUB drop-in leaked into the image"
    else
        log "OK: hardening-runtime GRUB drop-in is absent"
    fi
    initramfs_conf="$(unsquashfs -cat "$SQUASH" etc/initramfs-tools/conf.d/99-eagle.conf 2>/dev/null || true)"
    if grep -qx 'MODULES=list' <<<"$initramfs_conf" &&
        grep -qx 'COMPRESS=zstd' <<<"$initramfs_conf"; then
        log "OK: live image uses the minimal zstd list-mode initramfs configuration"
    else
        die "live initramfs configuration (MODULES=list, COMPRESS=zstd) is missing from the image"
    fi
    performance_sysctl="$(unsquashfs -cat "$SQUASH" etc/sysctl.d/99-eagle-performance.conf 2>/dev/null || true)"
    if grep -qx 'user.max_user_namespaces=15000' <<<"$performance_sysctl" &&
        grep -qx 'kernel.perf_event_paranoid=2' <<<"$performance_sysctl" &&
        grep -qx 'net.core.bpf_jit_harden=0' <<<"$performance_sysctl"; then
        log "OK: sysctl performance overrides are installed"
    else
        die "sysctl performance overrides are missing from the image"
    fi
    # The final image must default to the Kali-styled QTerminal.
    if unsquashfs -cat "$SQUASH" etc/xdg/qterminal.org/qterminal.ini 2>/dev/null |
        grep -qx 'colorScheme=Kali-Dark'; then
        log "OK: Kali-Dark QTerminal defaults installed"
    else
        die "QTerminal defaults are missing from the image"
    fi
    if unsquashfs -cat "$SQUASH" usr/share/qtermwidget6/color-schemes/Kali-Dark.colorscheme 2>/dev/null |
        grep -qx 'Description=Kali Dark'; then
        log "OK: Kali-Dark colour scheme installed"
    else
        die "Kali-Dark colour scheme is missing from the image"
    fi
    if unsquashfs -cat "$SQUASH" etc/systemd/system/eagle-installer.service 2>/dev/null |
        grep -q 'ConditionPathExists=/run/live/medium'; then
        log "OK: boot-time installer unit installed"
    else
        die "boot-time installer unit is missing from the image"
    fi
    # The enablement and alternatives links are symlinks and unsquashfs -cat
    # does not follow them; read the targets with -ll and check the unit file
    # separately.
    installer_link="$(unsquashfs -ll "$SQUASH" \
        etc/systemd/system/multi-user.target.wants/eagle-installer.service \
        2>/dev/null | awk '/ -> / { print $NF }' || true)"
    case "$installer_link" in
        ../eagle-installer.service|/etc/systemd/system/eagle-installer.service)
            if unsquashfs -cat "$SQUASH" \
                etc/systemd/system/eagle-installer.service 2>/dev/null |
                grep -q 'ExecStart=/usr/bin/setsid --wait --ctty /usr/local/bin/eagle-installer' &&
                unsquashfs -cat "$SQUASH" \
                etc/systemd/system/eagle-installer.service 2>/dev/null |
                grep -q 'ExecStartPre=-/usr/bin/chvt 1'; then
                log "OK: boot-time installer unit is enabled on tty1"
            else
                die "boot-time installer unit does not run on tty1"
            fi
            ;;
        *)
            die "boot-time installer unit is not enabled (link: ${installer_link:-missing})"
            ;;
    esac
    if unsquashfs -cat "$SQUASH" \
        usr/lib/live/config/0042-eagle-lock-live-user 2>/dev/null |
        grep -q 'passwd -l'; then
        log "OK: live account lock component installed"
    else
        die "live account lock component is missing from the image"
    fi
    if unsquashfs -ll "$SQUASH" \
        usr/lib/systemd/system-generators/live-config-getty-generator \
        2>/dev/null | grep -q 'live-config-getty-generator'; then
        die "live-config getty autologin generator is still in the image"
    else
        log "OK: live console autologin generator removed"
    fi
    if unsquashfs -cat "$SQUASH" \
        etc/systemd/system/lightdm.service.d/50-eagle-live.conf 2>/dev/null |
        grep -q 'ConditionKernelCommandLine=!boot=live'; then
        log "OK: LightDM is disabled on the live medium"
    else
        die "LightDM live-session condition is missing from the image"
    fi
    xterm_link="$(unsquashfs -ll "$SQUASH" \
        etc/alternatives/x-terminal-emulator 2>/dev/null |
        awk '/ -> / { print $NF }' || true)"
    if [ "$xterm_link" = "/usr/bin/qterminal" ]; then
        log "OK: qterminal is the default x-terminal-emulator"
    else
        die "x-terminal-emulator is not qterminal (link: ${xterm_link:-missing})"
    fi
    for launcher in eagle-root-terminal eagle-powershell eagle-notepad; do
        if unsquashfs -cat "$SQUASH" "usr/share/applications/$launcher.desktop" \
            >/dev/null 2>&1; then
            log "OK: $launcher desktop entry installed"
        else
            die "$launcher desktop entry is missing from the image"
        fi
    done
    if unsquashfs -cat "$SQUASH" etc/skel/.bashrc 2>/dev/null |
        grep -q '^# >>> Eagle OS Kali prompt >>>$'; then
        log "OK: Kali-style prompt installed"
    else
        die "Kali-style prompt is missing from /etc/skel/.bashrc"
    fi
    if unsquashfs -ll "$SQUASH" \
        usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf \
        2>/dev/null | grep -q 'DroidSansFallbackFull.ttf'; then
        log "OK: Kali prompt fallback glyph font installed"
    else
        die "fonts-droid-fallback is missing (needed for the U+327F prompt glyph)"
    fi
    if unsquashfs -cat "$SQUASH" etc/fonts/conf.d/99-eagle-fallback-fonts.conf \
        2>/dev/null | grep -q 'Droid Sans Fallback'; then
        log "OK: terminal fallback font chain installed"
    else
        die "fontconfig fallback chain is missing from the image"
    fi
    # Security gate: Kali is a build-time source for Metasploit, PowerShell
    # and their pinned dependencies; no Kali APT config or extra Kali
    # packages may survive into the shipped image.
    for leaked in etc/apt/sources.list.d/kali.list \
                  etc/apt/preferences.d/kali.pref \
                  etc/apt/trusted.gpg.d/kali.key.chroot.asc \
                  etc/apt/trusted.gpg.d/kali.key.chroot.gpg; do
        if unsquashfs -cat "$SQUASH" "$leaked" >/dev/null 2>&1; then
            die "Kali APT configuration leaked into image: /$leaked"
        fi
    done
    kali_pkgs="$(unsquashfs -cat "$SQUASH" var/lib/dpkg/status 2>/dev/null | awk '
        BEGIN {
            # Metasploit, PowerShell and their pinned Kali dependencies are
            # the only packages expected from the build-time Kali repo.
            allowed = " libaio1t64 metasploit-framework oracle-instantclient-basic powershell "
        }
        /^Package:/ {
            pkg = $2
            if (pkg ~ /^kali($|-)/)
                print pkg " (Kali package name)"
        }
        /^Version:/ {
            if ($2 ~ /kali/ && index(allowed, " " pkg " ") == 0)
                print pkg " " $2
        }
    ')"
    if [ -n "$kali_pkgs" ]; then
        printf '%s\n' "$kali_pkgs" >&2
        die "unexpected Kali packages in the image"
    fi
    log "OK: only Metasploit, PowerShell and their pinned Kali dependencies remain"
    # The installer writes this marker on the target after the boot loader is
    # installed; the ISO boot menu searches for it. Shipping it in the image
    # would make the menu match the ISO itself and boot back into its own menu.
    if unsquashfs -cat "$SQUASH" etc/eagle-os/installed >/dev/null 2>&1; then
        die "installed-system marker leaked into the live image: /etc/eagle-os/installed"
    else
        log "OK: installed-system marker is not shipped in the live image"
    fi
    unsquashfs -cat "$SQUASH" usr/share/eagle/ascii-logo.txt 2>/dev/null | head -n1 || true
fi

# Verify the shared GRUB boot menu and both El Torito boot images (BIOS
# grub-pc and UEFI grub-efi) survived the live-build templates.
GRUB_DIR="$WORK/binary/boot/grub"
GRUB_CFG="$GRUB_DIR/grub.cfg"
GRUB_SETUP_CFG="$GRUB_DIR/config.cfg"
[ -f "$GRUB_SETUP_CFG" ] || GRUB_SETUP_CFG="$WORK/config/bootloaders/grub-pc/config.cfg"
if [ -f "$GRUB_CFG" ] &&
    grep -qF 'Install Eagle OS' "$GRUB_CFG" &&
    grep -qF 'Boot installed Eagle OS' "$GRUB_CFG" &&
    grep -qF 'insmod part_gpt' "$GRUB_CFG" &&
    grep -qF 'insmod part_msdos' "$GRUB_CFG" &&
    grep -qF 'insmod ext2' "$GRUB_CFG" &&
    grep -qF 'insmod btrfs' "$GRUB_CFG" &&
    grep -qF 'insmod search' "$GRUB_CFG" &&
    [ -f "$GRUB_DIR/i386-pc/ext2.mod" ] &&
    [ -f "$GRUB_DIR/i386-pc/btrfs.mod" ] &&
    [ -f "$GRUB_DIR/i386-pc/search.mod" ] &&
    [ -f "$GRUB_DIR/x86_64-efi/ext2.mod" ] &&
    [ -f "$GRUB_DIR/x86_64-efi/btrfs.mod" ] &&
    [ -f "$GRUB_DIR/unicode.pf2" ] &&
    grep -qF 'search --no-floppy --file --set=eagle_inst_dev /etc/eagle-os/installed' \
        "$GRUB_CFG" &&
    grep -qF 'if [ -n "$eagle_inst_dev" ]; then' "$GRUB_CFG" &&
    grep -qF 'set default=eagle-installed' "$GRUB_CFG" &&
    grep -qF 'configfile ($eagle_inst_dev)/boot/grub/grub.cfg' "$GRUB_CFG" &&
    grep -qF 'set timeout=10' "$GRUB_CFG" &&
    grep -qF 'set timeout=2' "$GRUB_CFG" &&
    grep -qF 'set timeout_style=hidden' "$GRUB_CFG" &&
    grep -qF 'set timeout_style=menu' "$GRUB_CFG" &&
    grep -qF 'terminal_output console' "$GRUB_SETUP_CFG" &&
    grep -qF 'eagle.installer=1' "$GRUB_CFG" &&
    grep -qF 'plymouth.enable=0' "$GRUB_CFG" &&
    grep -qF 'console=ttyS0,115200n8 console=tty0 consoleblank=0' "$GRUB_CFG" &&
    ! grep -qF 'Try Eagle OS' "$GRUB_CFG" &&
    ! grep -qF 'submenu' "$GRUB_CFG" &&
    ! grep -qF 'Utilities' "$GRUB_CFG" &&
    ! grep -qF 'fwsetup' "$GRUB_CFG"; then
    log "OK: GRUB install-only menu with installed-system default present"
else
    die "GRUB menu is missing entries, modules, font, installed-system search, minimal timeouts, or text-only setup"
fi
active_setup="$(grep -vE '^[[:space:]]*#' "$GRUB_SETUP_CFG" 2>/dev/null || true)"
if [ -f "$GRUB_SETUP_CFG" ] &&
    grep -qF 'terminal_output console' "$GRUB_SETUP_CFG" &&
    ! grep -qE 'gfxterm|loadfont|gfxmode|unicode\.pf2|theme\.cfg|insmod[[:space:]]+(png|efi_gop|efi_uga|all_video|video_bochs|video_cirrus|play)|terminal_output[[:space:]]+gfxterm|(^|[[:space:]])play[[:space:]]' <<<"$active_setup"; then
    log "OK: GRUB platform setup is text-only (terminal_output console)"
else
    die "GRUB platform setup is not text-only; expected terminal_output console with no graphical setup"
fi
if [ -f "$GRUB_DIR/grub_eltorito" ] &&
    [ -f "$GRUB_DIR/efi.img" ] &&
    grep -qF -- '-b boot/grub/grub_eltorito' "$WORK/binary/.disk/mkisofs" &&
    grep -qF -- '-e boot/grub/efi.img' "$WORK/binary/.disk/mkisofs"; then
    log "OK: GRUB BIOS and UEFI El Torito boot images are wired into the ISO"
else
    die "the ISO is missing the GRUB BIOS (grub_eltorito) or UEFI (efi.img) boot image"
fi

# xfdesktop 4.20 migrates its wallpaper settings before the window manager
# publishes workspaces and loses the defaults; the session wrapper seeds
# the keys first. The checks below cover this wiring.
SESSION_XML="$WORK/config/includes.chroot/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml"
DESKTOP_XML="$WORK/config/includes.chroot/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
if [ -x "$WORK/config/includes.chroot/usr/local/bin/eagle-xfdesktop" ] &&
    grep -q 'last-settings-migration-version' "$DESKTOP_XML" 2>/dev/null &&
    ! grep -q 'monitor0' "$DESKTOP_XML" 2>/dev/null &&
    grep -q '/usr/local/bin/eagle-xfdesktop' "$SESSION_XML" 2>/dev/null; then
    log "OK: Xfce wallpaper is seeded before xfdesktop starts"
else
    die "Xfce wallpaper seeding is not wired up correctly"
fi

log "Done."
