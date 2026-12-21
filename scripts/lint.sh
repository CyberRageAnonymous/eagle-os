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
mapfile -t scripts < <(find . -path ./.git -prune -o -type f \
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
mapfile -t xmls < <(find . -path ./.git -prune -o -type f \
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
if grep -q '^Exec=/usr/local/bin/eagle-wallpaper-init$' \
    config/includes.chroot/etc/xdg/autostart/eagle-wallpaper.desktop 2>/dev/null; then
    ok "wallpaper autostart safety net is present"
else
    bad "wallpaper autostart safety net is missing"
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
