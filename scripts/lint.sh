#!/usr/bin/env bash
# Eagle OS - lint the repository without building anything.
# Runs on every push in CI and locally via `make lint`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

fail=0
ok()   { printf '\033[1;32m[ ok ]\033[0m %s\n' "$*"; }
bad()  { printf '\033[1;31m[fail]\033[0m %s\n' "$*"; fail=1; }
note() { printf '\033[1;36m[....]\033[0m %s\n' "$*"; }

# ---------------------------------------------------------------------------
# 1. Required files
# ---------------------------------------------------------------------------
required=(
    "README.md"
    "LICENSE"
    "config/branding/os-release"
    "config/live-build/packages.list.chroot"
    "config/live-build/build.sh"
    "scripts/build-kernel.sh"
    ".github/workflows/build.yml"
)
for f in "${required[@]}"; do
    if [ -s "$f" ]; then ok "exists: $f"; else bad "missing or empty: $f"; fi
done

# ---------------------------------------------------------------------------
# 2. Shell syntax
# ---------------------------------------------------------------------------
mapfile -t scripts < <(find . \
    \( -path ./.git -o -path ./out -o -path ./work \
       -o -path ./tools/eagle-tools/target \) -prune -o -type f \
    \( -name '*.sh' -o -name '*.hook.chroot' -o -name '*.hook.binary' \
       -o \( -name 'eagle-*' ! -name '*.*' \) \) -print)
for f in "${scripts[@]}"; do
    if bash -n "$f" 2>/tmp/lint.err; then
        ok "bash -n: $f"
    else
        bad "bash -n: $f: $(cat /tmp/lint.err)"
    fi
done

# ---------------------------------------------------------------------------
# 3. Shellcheck (when available)
# ---------------------------------------------------------------------------
if command -v shellcheck >/dev/null 2>&1; then
    for f in "${scripts[@]}"; do
        if shellcheck -S warning -e SC1091,SC2034,SC2154 "$f"; then
            ok "shellcheck: $f"
        else
            bad "shellcheck: $f"
        fi
    done
else
    note "shellcheck not installed; skipping"
fi

# ---------------------------------------------------------------------------
# 4. XML / SVG / YAML validation
# ---------------------------------------------------------------------------
mapfile -t xmls < <(find . \
    \( -path ./.git -o -path ./out -o -path ./work \
       -o -path ./tools/eagle-tools/target \) -prune -o -type f \
    \( -name '*.xml' -o -name '*.svg' \) -print)
for f in "${xmls[@]}"; do
    if python3 -c 'import sys, xml.dom.minidom; xml.dom.minidom.parse(sys.argv[1])' "$f" 2>/tmp/lint.err; then
        ok "xml: $f"
    else
        bad "xml: $f: $(cat /tmp/lint.err)"
    fi
done

if python3 -c 'import yaml' 2>/dev/null; then
    if python3 - <<'PY'
import glob, sys
import yaml
errors = []
for path in glob.glob(".github/workflows/*.yml"):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            yaml.safe_load(handle)
    except Exception as exc:  # noqa: BLE001
        errors.append(f"{path}: {exc}")
if errors:
    print("\n".join(errors))
    sys.exit(1)
PY
    then
        ok "yaml: .github/workflows/*.yml"
    else
        bad "yaml: invalid workflow file"
    fi
else
    note "pyyaml not installed; skipping YAML validation"
fi

# ---------------------------------------------------------------------------
# 5. Package list sanity
# ---------------------------------------------------------------------------
shopt -s nullglob
pkglists=(config/live-build/packages*.list.chroot)
[ "${#pkglists[@]}" -gt 0 ] || bad "no package lists in config/live-build"
for pkglist in "${pkglists[@]}"; do
    if grep -nE '^[^#].*[A-Z ]' "$pkglist" >/dev/null 2>&1; then
        grep -nE '^[^#].*[A-Z ]' "$pkglist" | head -n5
        bad "package list contains uppercase letters or spaces: $pkglist"
    else
        ok "package list syntax: $pkglist"
    fi
    count=$(grep -cE '^[a-z0-9]' "$pkglist" || true)
    ok "package count: $count ($pkglist)"
done
dupes=$(grep -hE '^[a-z0-9]' "${pkglists[@]}" | sort | uniq -d |
    grep -vxE 'openssl|iw|rfkill|wireless-regdb|udisks2' || true)
if [ -z "$dupes" ]; then
    ok "no unexpected duplicate package entries across package lists"
else
    printf '%s\n' "$dupes"
    bad "duplicate package entries across package lists"
fi
if grep -hqx 'libglib2.0-bin' "${pkglists[@]}"; then
    ok "libglib2.0-bin (gio) is in the package lists for eagle-trust-launchers"
else
    bad "libglib2.0-bin is required for eagle-trust-launchers (gio set)"
fi

# ---------------------------------------------------------------------------
# 6. ASCII-only policy (project language is English)
# ---------------------------------------------------------------------------
note "checking for non-ASCII bytes in source files"
mapfile -t nonascii < <(grep -rIlP '[^\x00-\x7F]' \
    --exclude-dir=.git --exclude-dir=out --exclude-dir=work \
    --exclude='*.png' --exclude='*.iso' --exclude='*.deb' . || true)
if [ "${#nonascii[@]}" -eq 0 ]; then
    ok "all source files are ASCII"
else
    for f in "${nonascii[@]}"; do
        bad "non-ASCII characters in: $f"
        grep -nP '[^\x00-\x7F]' "$f" | head -n3 || true
    done
fi

# ---------------------------------------------------------------------------
# 7. Branding identity consistency
# ---------------------------------------------------------------------------
if grep -q '^NAME="Eagle OS"$' config/branding/os-release; then
    ok 'os-release NAME="Eagle OS"'
else
    bad 'config/branding/os-release must contain: NAME="Eagle OS"'
fi
if grep -q '^ID=eagle$' config/branding/os-release; then
    ok "os-release ID=eagle"
else
    bad "config/branding/os-release must contain: ID=eagle"
fi
if find config/branding -name '*.svg' | grep -q .; then
    ok "branding SVG present"
else
    bad "no branding SVG found"
fi
brand_version="$(sed -n 's/^VERSION_ID="\(.*\)"/\1/p' config/branding/os-release | head -n1)"
if [ -n "$brand_version" ] &&
    grep -qxF "VERSION=\"${brand_version} (Genesis)\"" config/branding/os-release &&
    grep -qxF "VERSION_CODENAME=genesis" config/branding/os-release &&
    grep -qxF "PRETTY_NAME=\"Eagle OS ${brand_version} (Genesis)\"" config/branding/os-release &&
    grep -qxF "DISTRIB_RELEASE=${brand_version}" config/branding/lsb-release &&
    grep -qxF "DISTRIB_DESCRIPTION=\"Eagle OS ${brand_version} (Genesis)\"" config/branding/lsb-release &&
    grep -qxF "VERSION := ${brand_version}" Makefile &&
    grep -qxF "version = \"${brand_version}\"" tools/eagle-tools/Cargo.toml &&
    grep -qxF "version = \"${brand_version}\"" tools/eagle-tools/Cargo.lock; then
    ok "branding, lsb-release, Makefile and Rust crate agree on version ${brand_version}"
else
    bad "branding version drift: os-release, lsb-release, Makefile and Cargo must agree on VERSION_ID (Genesis)"
fi
if grep -q 'BRAND_VERSION' scripts/build-kernel.sh &&
    grep -q 'VERSION:-${BRAND_VERSION:-' config/live-build/build.sh; then
    ok "kernel and ISO builds derive their version from branding"
else
    bad "kernel or ISO build does not derive its version from branding"
fi
stale_versions=$(grep -rInE 'Eagle OS 1\.0( |\(|"|$)' \
    README.md docs/*.md config/branding config/includes.chroot/usr/local/bin \
    --exclude='RELEASE_NOTES*.md' --exclude='*.png' 2>/dev/null || true)
if [ -z "$stale_versions" ]; then
    ok "no stale Eagle OS 1.0 product-version strings"
else
    printf '%s\n' "$stale_versions" | head -n10
    bad "stale Eagle OS 1.0 version strings remain outside historical release notes"
fi
stale_previous=$(grep -rInE 'Eagle OS 1\.0\.1|eagle-os-1\.0\.1-amd64' \
    README.md docs/*.md config/branding config/includes.chroot/usr/local/bin \
    --exclude='RELEASE_NOTES*.md' --exclude='*.png' 2>/dev/null || true)
if [ -z "$stale_previous" ]; then
    ok "no stale Eagle OS 1.0.1 product-version strings"
else
    printf '%s\n' "$stale_previous" | head -n10
    bad "stale Eagle OS 1.0.1 version strings remain outside historical release notes"
fi
legacy=$(grep -rIlE '18 & 19|18 &amp; 19|18-19|18_19|Two versions|One system' \
    --exclude-dir=.git --exclude-dir=out --exclude-dir=work \
    --exclude='lint.sh' . || true)
if [ -z "$legacy" ]; then
    ok "no legacy product identity strings"
else
    printf '%s\n' "$legacy" | head -n10
    bad "legacy product identity strings found"
fi

# ---------------------------------------------------------------------------
# 8. Xfce wallpaper wiring
# ---------------------------------------------------------------------------
XFCE_XDG=config/includes.chroot/etc/xdg/xfce4/xfconf/xfce-perchannel-xml
if [ -x config/includes.chroot/usr/local/bin/eagle-xfdesktop ] &&
    [ -x config/includes.chroot/usr/local/bin/eagle-wallpaper-init ]; then
    ok "wallpaper wrapper and seeder are executable"
else
    bad "wallpaper wrapper or seeder is missing its executable bit"
fi
if grep -q 'last-settings-migration-version' "$XFCE_XDG/xfce4-desktop.xml" 2>/dev/null &&
    ! grep -q 'monitor0\|/workspace' "$XFCE_XDG/xfce4-desktop.xml"; then
    ok "xfce4-desktop.xml pre-completes the broken legacy migration"
else
    bad "xfce4-desktop.xml still relies on the legacy monitorN migration"
fi
if grep -q '/usr/local/bin/eagle-xfdesktop' "$XFCE_XDG/xfce4-session.xml" 2>/dev/null; then
    ok "xfce4-session.xml launches xfdesktop through the wrapper"
else
    bad "xfce4-session.xml does not use the xfdesktop wrapper"
fi
if [ ! -e config/includes.chroot/etc/xdg/autostart/eagle-wallpaper.desktop ] &&
    grep -q 'eagle-wallpaper.desktop' config/live-build/build.sh &&
    grep -q 'eagle-wallpaper.desktop' config/hooks/normal/0500-performance.hook.chroot; then
    ok "duplicate wallpaper autostart entry is removed and pruned"
else
    bad "duplicate wallpaper autostart entry is present or not gated"
fi
if bash scripts/test-wallpaper-init.sh >/tmp/lint-wallpaper.log 2>&1; then
    ok "wallpaper seeder regression tests"
else
    bad "wallpaper seeder regression tests failed"
    tail -n 20 /tmp/lint-wallpaper.log || true
fi

# ---------------------------------------------------------------------------
# 9. Kernel build guards
# ---------------------------------------------------------------------------
if [ -r scripts/early-boot-isa-check.awk ]; then
    ok "early-boot ISA filter is present"
else
    bad "early-boot ISA filter is missing"
fi
if grep -q 'early-boot-isa-check.awk' scripts/build-kernel.sh; then
    ok "kernel build uses the early-boot ISA filter"
else
    bad "kernel build does not use the early-boot ISA filter"
fi
if bash scripts/test-early-boot-isa.sh >/tmp/lint-early-isa.log 2>&1; then
    ok "early-boot ISA filter regression tests"
else
    bad "early-boot ISA filter regression tests failed"
    tail -n 20 /tmp/lint-early-isa.log || true
fi
if grep -q 'Provides: wireguard-modules' scripts/build-kernel.sh &&
    grep -q 'dpkg-deb -f "\$image_deb" Provides' scripts/build-kernel.sh &&
    grep -q 'dpkg-deb -f "\$image_deb" Depends' scripts/build-kernel.sh; then
    ok "kernel package declares and verifies Provides: wireguard-modules"
else
    bad "build-kernel.sh must patch mkdebian with Provides: wireguard-modules and verify it"
fi
if grep -q 'only the Eagle kernel package is installed' config/live-build/build.sh &&
    grep -q 'does not declare Provides: wireguard-modules' config/live-build/build.sh &&
    grep -q 'boot_kernel_files' config/live-build/build.sh &&
    grep -q 'module_dirs' config/live-build/build.sh &&
    grep -q 'does not match image version' config/live-build/build.sh; then
    ok "ISO build gates the single Eagle kernel, /boot, modules and kernel version"
else
    bad "ISO build is missing the single-kernel / stale-kernel gates"
fi
if grep -q 'performance_required=(' scripts/build-kernel.sh &&
    grep -q 'CONFIG_PREEMPT=y' config/kernel/fragment.config &&
    grep -q 'CONFIG_TRANSPARENT_HUGEPAGE_MADVISE=y' config/kernel/fragment.config &&
    grep -q 'CONFIG_MODULE_COMPRESS_ZSTD=y' config/kernel/fragment.config &&
    grep -q 'CONFIG_ATA_PIIX=y' config/kernel/fragment.config &&
    grep -q 'CONFIG_BLK_DEV_SR=y' config/kernel/fragment.config; then
    ok "kernel performance, THP, module compression and built-in storage are configured and gated"
else
    bad "kernel performance fragment or build-kernel gates are missing"
fi
if [ -x config/hooks/normal/0050-initramfs-config.hook.chroot ] &&
    grep -qx 'MODULES=list' config/includes.chroot/etc/initramfs-tools/conf.d/99-eagle.conf &&
    grep -qx 'COMPRESS=zstd' config/includes.chroot/etc/initramfs-tools/conf.d/99-eagle.conf &&
    grep -q '99-eagle.conf' config/includes.chroot/usr/local/bin/eagle-installer &&
    grep -q 'restored default initramfs modules list' config/includes.chroot/usr/local/bin/eagle-installer &&
    grep -q '01_hardening.cfg' config/includes.chroot/usr/local/bin/eagle-installer &&
    grep -q 'MODULES=list' config/live-build/build.sh &&
    grep -q '01_hardening.cfg' config/live-build/build.sh; then
    ok "live initramfs config, installer regeneration reset and GRUB drop-in cleanup are gated"
else
    bad "initramfs/installer/GRUB drop-in wiring is incomplete"
fi
if grep -qx 'user.max_user_namespaces=15000' config/includes.chroot/etc/sysctl.d/99-eagle-performance.conf &&
    grep -qx 'kernel.perf_event_paranoid=2' config/includes.chroot/etc/sysctl.d/99-eagle-performance.conf &&
    grep -qx 'net.core.bpf_jit_harden=0' config/includes.chroot/etc/sysctl.d/99-eagle-performance.conf &&
    grep -qx 'kernel.unprivileged_bpf_disabled=1' config/includes.chroot/etc/sysctl.d/99-eagle-hardening.conf &&
    grep -q '99-eagle-performance.conf' config/hooks/normal/0500-performance.hook.chroot; then
    ok "sysctl performance overrides and safe hardening defaults are shipped and gated"
else
    bad "sysctl performance overrides or safe hardening defaults are missing"
fi
if grep -q 'chroot-squashfs-compression-type' config/live-build/build.sh &&
    grep -q 'SQUASHFS_COMPRESSION="${COMPRESSION:-zstd}"' config/live-build/build.sh &&
    grep -q 'SQUASHFS_LEVEL=19' config/live-build/build.sh &&
    ! grep -q -- '--compression xz' config/live-build/build.sh; then
    ok "squashfs compression defaults to zstd level 19 with an explicit xz override"
else
    bad "squashfs compression wiring drifted (expected zstd default and --chroot-squashfs-compression-type)"
fi
if grep -q '^    forbidden_units=(' config/live-build/build.sh &&
    grep -q '^    pruned_autostart=(' config/live-build/build.sh &&
    grep -q 'unintended units are still enabled' config/live-build/build.sh &&
    grep -q 'required XDG autostart entry is missing' config/live-build/build.sh &&
    grep -q 'disable_if_present blueman-mechanism.service' config/hooks/normal/0500-performance.hook.chroot &&
    grep -q 'remove_autostart' config/hooks/normal/0500-performance.hook.chroot; then
    ok "boot services and autostart are pruned and gated in the ISO build"
else
    bad "service/autostart pruning hook or ISO build gates are incomplete"
fi

# ---------------------------------------------------------------------------
# 9b. Rust helper binaries
# ---------------------------------------------------------------------------
for f in tools/eagle-tools/Cargo.toml tools/eagle-tools/Cargo.lock \
    tools/eagle-tools/src/lib.rs tools/eagle-tools/src/bin/eagle-info.rs \
    tools/eagle-tools/src/bin/eagle-wallpaper-init.rs \
    tools/eagle-tools/src/bin/eagle-xfdesktop.rs \
    tools/eagle-tools/src/bin/eagle-trust-launchers.rs; do
    if [ -s "$f" ]; then
        ok "Rust helper source: $f"
    else
        bad "missing Rust helper source: $f"
    fi
done
helpers_committed_as_elf=0
for helper in eagle-info eagle-wallpaper-init eagle-xfdesktop eagle-trust-launchers; do
    magic=$(od -An -tx1 -N4 "config/includes.chroot/usr/local/bin/$helper" 2>/dev/null | tr -d ' \n' || true)
    if [ "$magic" = "7f454c46" ]; then
        bad "compiled helper binary committed to config/includes.chroot: $helper"
        helpers_committed_as_elf=1
    fi
done
if [ "$helpers_committed_as_elf" -eq 0 ]; then
    ok "config/includes.chroot keeps readable helper scripts; no ELF binaries are committed"
fi
if [ ! -d tools/eagle-tools/target ] && [ -x scripts/build-helpers.sh ] &&
    grep -q 'scripts/build-helpers.sh' scripts/docker-build.sh &&
    grep -q 'HELPERS_DIR' config/live-build/build.sh &&
    grep -q 'Staged Rust helper binaries' config/live-build/build.sh &&
    grep -q 'cmp -s "\$staged" "\$HELPERS_DIR/\$helper"' config/live-build/build.sh &&
    grep -q 'usr/bin/gio' config/live-build/build.sh; then
    ok "helper build script and ISO staging/ELF/gio gates are wired"
else
    bad "helper build wiring or ISO staging gates are incomplete (or a target/ dir is committed)"
fi
if command -v cargo >/dev/null 2>&1; then
    helper_target="$(mktemp -d "${TMPDIR:-/tmp}/eagle-lint-rust.XXXXXX")"
    if CARGO_TARGET_DIR="$helper_target" cargo test --offline --locked \
        --manifest-path tools/eagle-tools/Cargo.toml >/tmp/lint-rust.log 2>&1; then
        ok "Rust helper unit and integration tests"
    else
        bad "Rust helper tests failed"
        tail -n 30 /tmp/lint-rust.log || true
    fi
    if [ -x "$helper_target/debug/eagle-wallpaper-init" ] &&
        HELPER="$helper_target/debug/eagle-wallpaper-init" \
            bash scripts/test-wallpaper-init.sh >/tmp/lint-wallpaper-rust.log 2>&1; then
        ok "Rust wallpaper seeder regression tests"
    else
        bad "Rust wallpaper seeder regression tests failed"
        tail -n 20 /tmp/lint-wallpaper-rust.log || true
    fi
    rm -rf "$helper_target"
else
    note "cargo not installed; skipping Rust helper tests"
fi

# ---------------------------------------------------------------------------
# 10. Install-only boot menus and installed-system escape hatch
# ---------------------------------------------------------------------------
if [ -r scripts/test-boot-menu.sh ]; then
    if bash scripts/test-boot-menu.sh >/tmp/lint-boot-menu.log 2>&1; then
        ok "boot menu regression tests"
    else
        bad "boot menu regression tests failed"
        tail -n 20 /tmp/lint-boot-menu.log || true
    fi
else
    bad "scripts/test-boot-menu.sh is missing"
fi
if [ ! -e config/includes.chroot/etc/eagle-os/installed ]; then
    ok "installed-system marker is not shipped in the live image tree"
else
    bad "config/includes.chroot/etc/eagle-os/installed must only be written by the installer"
fi
INSTALLER=config/includes.chroot/usr/local/bin/eagle-installer
if grep -q '^write_install_marker()' "$INSTALLER" &&
    awk '
        /^finalize_target\(\)/ { inside = 1; next }
        inside && /^}/ { exit }
        inside && /install_bootloader/ { saw_loader = NR }
        inside && /write_install_marker/ && saw_loader { done = 1 }
        END { exit !done }
    ' "$INSTALLER"; then
    ok "installer writes the installed-system marker after boot loader installation"
else
    bad "installer must write /etc/eagle-os/installed only after install_bootloader"
fi
if grep -q '^detect_environment()' "$INSTALLER" &&
    grep -q '^detect_boot_medium()' "$INSTALLER" &&
    grep -q '^find_existing_install()' "$INSTALLER" &&
    grep -q '^show_existing_install()' "$INSTALLER"; then
    ok "installer detects VM/physical environment and existing installations"
else
    bad "installer environment or existing-install detection is missing"
fi
if grep -q 'poweroff -f || reboot -f || true' "$INSTALLER" &&
    ! grep -qE '^[[:space:]]*reboot[[:space:]]*$' "$INSTALLER"; then
    ok "installer exits via poweroff with a guarded fallback"
else
    bad "installer still has an unconditional reboot path"
fi
if grep -q '^uefi_boot_ids()' "$INSTALLER" &&
    grep -qF 'set_uefi_boot_order "$entry"' "$INSTALLER" &&
    grep -qF 'comm -13' "$INSTALLER"; then
    ok "UEFI boot order promotes only the entry created by this install"
else
    bad "UEFI boot order promotion must target the newly created boot entry"
fi
if grep -q '^save_log_to_target()' "$INSTALLER" &&
    [ "$(grep -c 'save_log_to_target' "$INSTALLER")" -ge 4 ]; then
    ok "installer preserves the failure log on the target when possible"
else
    bad "installer failure paths must save the log to a mounted target"
fi
if grep -qF 'installed-system marker leaked into the live image' config/live-build/build.sh &&
    grep -qF 'configfile ($eagle_inst_dev)/boot/grub/grub.cfg' config/live-build/build.sh; then
    ok "ISO build gates the marker leak and menu escape hatch"
else
    bad "ISO build is missing the marker leak gate or menu escape-hatch check"
fi
if grep -qF 'GRUB_TIMEOUT_STYLE=hidden' "$INSTALLER" &&
    grep -qF 'GRUB_TIMEOUT=2' "$INSTALLER" &&
    grep -qF 'GRUB_RECORDFAIL_TIMEOUT=2' "$INSTALLER" &&
    grep -qF 'GRUB_TERMINAL=console' "$INSTALLER" &&
    grep -qF 'GRUB_DISABLE_RECOVERY=true' "$INSTALLER" &&
    ! grep -qF 'GRUB_THEME=' "$INSTALLER" &&
    grep -qF 'GRUB_TIMEOUT_STYLE=hidden' config/hooks/normal/0100-branding.hook.chroot &&
    grep -qF 'GRUB_TERMINAL=console' config/hooks/normal/0100-branding.hook.chroot &&
    grep -qF 'chmod -x /etc/grub.d/30_uefi-firmware' config/hooks/normal/0100-branding.hook.chroot &&
    ! grep -qE '^GRUB_THEME=' config/hooks/normal/0100-branding.hook.chroot; then
    ok "installed GRUB defaults to a hidden text boot without a theme or BIOS shortcut"
else
    bad "installed GRUB must hide the menu, use the text console, skip the theme and disable the UEFI Firmware Settings entry"
fi

# The installer must render on the local VGA console, not on the serial port.
INSTALLER_UNIT=config/includes.chroot/etc/systemd/system/eagle-installer.service
if grep -qF 'ExecStartPre=-/usr/bin/chvt 1' "$INSTALLER_UNIT" &&
    grep -qF 'ExecStart=/usr/bin/setsid --wait --ctty /usr/local/bin/eagle-installer' "$INSTALLER_UNIT" &&
    grep -qF 'TTYPath=/dev/tty1' "$INSTALLER_UNIT"; then
    ok "installer activates tty1 as its controlling terminal"
else
    bad "installer service must activate tty1 and own its controlling terminal"
fi
if grep -qF 'console=ttyS0,115200n8 console=tty0' config/live-build/build.sh &&
    ! grep -qF 'console=tty0 console=ttyS0' config/live-build/build.sh; then
    ok "local VGA console is the preferred console on the boot medium"
else
    bad "boot medium must prefer console=tty0 over the serial console"
fi
if grep -qE '^[[:space:]]*--bootappend-live ".*plymouth.enable=0.*console=ttyS0,115200n8 console=tty0 consoleblank=0"' \
        config/live-build/build.sh &&
    ! grep -qE '^[[:space:]]*--bootappend-live ".*[[:space:]]splash([[:space:]]|")' \
        config/live-build/build.sh; then
    ok "boot medium disables Plymouth and console blanking"
else
    bad "boot medium must disable Plymouth splash and console blanking"
fi

# Back navigation is limited to the reversible wizard. The final
# confirmation leads to the install state and never back into a step.
if grep -q '^wizard_run()' "$INSTALLER" &&
    grep -q '^wizard_next()' "$INSTALLER" &&
    grep -qF -- '--cancel-button "Back"' "$INSTALLER" &&
    grep -qF "confirm) printf 'install\n'" "$INSTALLER" &&
    grep -qF 'cancel_install "$WIZARD_STATE"' "$INSTALLER"; then
    ok "installer wizard has visible Back controls and a first-step exit"
else
    bad "installer wizard Back controls are incomplete"
fi
if awk '
    /^main\(\)/ { in_main = 1 }
    in_main && /wizard_run/ { wizard = NR }
    in_main && /partition_disk/ { dest = NR }
    in_main && /finalize_target/ { final = NR }
    END { exit !(wizard && dest && final && wizard < dest && dest < final) }
' "$INSTALLER"; then
    ok "installer runs the Back-capable wizard before destructive steps"
else
    bad "destructive installer steps must run after the wizard"
fi
if awk '
    /^(partition_disk|format_root|mount_target|copy_system|finalize_target)\(\)/ {
        in_dest = 1
        next
    }
    in_dest && /^}/ { in_dest = 0 }
    in_dest && /(Back|ui_menu|ui_input|ui_password|ui_yesno)/ { found = 1 }
    END { exit found }
' "$INSTALLER"; then
    ok "no Back path inside the destructive installer functions"
else
    bad "destructive installer functions must not offer a Back path"
fi
cancel_funcs=$(awk '
    /^[a-z_]+\(\) \{/ { fn = $1; sub(/\(\)/, "", fn) }
    /cancel_install/ && fn != "" { print fn }
' "$INSTALLER" | sort -u | tr '\n' ' ')
if [ "$cancel_funcs" = "cancel_install show_existing_install step_welcome wizard_run " ]; then
    ok "cancel/poweroff is limited to the first step and the existing-install gate"
else
    bad "cancel_install must not be used as Back at later wizard steps (used in: $cancel_funcs)"
fi

# ---------------------------------------------------------------------------
# 11. Result
# ---------------------------------------------------------------------------
if [ "$fail" -ne 0 ]; then
    printf '\033[1;31m[FAILED]\033[0m lint found problems\n'
    exit 1
fi
printf '\033[1;32m[PASSED]\033[0m repository looks good\n'
