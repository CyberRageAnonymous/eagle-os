#!/usr/bin/env bash
# Eagle OS - regression tests for the install-only boot menus.
#
# Runs the GRUB menu hook against a synthetic live-build grub.cfg and checks
# the installed-system escape hatch, then checks the isolinux templates.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
HOOK="$ROOT/config/hooks/normal/0800-menu.hook.binary"
SYSLINUX="$ROOT/config/bootloaders/syslinux_common"
[ -r "$HOOK" ] || { echo "missing $HOOK" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$tmp/boot/grub"
cat > "$tmp/boot/grub/grub.cfg" <<'EOF'
menuentry "Live system (amd64)" {
	linux /live/vmlinuz-6.12.121-eagle boot=live components quiet splash findiso=${iso_path}
	initrd /live/initrd.img-6.12.121-eagle
}
EOF

(
    cd "$tmp"
    bash "$HOOK" >/dev/null
)
cfg="$tmp/boot/grub/grub.cfg"
[ -s "$cfg" ] || fail "hook produced an empty grub.cfg"

grep -qF 'source /boot/grub/config.cfg' "$cfg" ||
    fail "grub.cfg lost source /boot/grub/config.cfg"
grep -qF 'menuentry "Install Eagle OS" --hotkey=i' "$cfg" ||
    fail "Install Eagle OS entry is missing"
grep -qF 'eagle.installer=1' "$cfg" ||
    fail "Install entry lost eagle.installer=1"
grep -qF 'findiso=${iso_path}' "$cfg" ||
    fail "Install entry lost findiso from the live-build line"
grep -qF 'menuentry "Boot installed Eagle OS" --hotkey=b --id=eagle-installed' "$cfg" ||
    fail "Boot installed Eagle OS entry is missing"
grep -qF 'search --no-floppy --file --set=eagle_inst_dev /etc/eagle-os/installed' "$cfg" ||
    fail "installed-system marker search is missing"
if ! awk '
    /^insmod part_gpt$/ { part = 1 }
    /^insmod ext2$/ { ext = 1 }
    /^insmod btrfs$/ { btrfs = 1 }
    /^search --no-floppy --file --set=eagle_inst_dev \/etc\/eagle-os\/installed$/ && !seen {
        seen = 1
        if (!(part && ext && btrfs)) bad = 1
    }
    END { exit !(seen && !bad) }
' "$cfg"; then
    fail "filesystem and partition drivers are not loaded before the marker search"
fi
grep -qF 'set default=eagle-installed' "$cfg" ||
    fail "installed-system default is missing"
grep -qF 'set prefix=($eagle_inst_dev)/boot/grub' "$cfg" ||
    fail "installed-system prefix is missing"
grep -qF 'configfile ($eagle_inst_dev)/boot/grub/grub.cfg' "$cfg" ||
    fail "installed-system configfile target is missing"
grep -qF 'set timeout=30' "$cfg" ||
    fail "30-second timeout is missing"
if grep -qF 'Try Eagle OS' "$cfg" || grep -qiF 'chainloader' "$cfg"; then
    fail "grub.cfg contains a live entry or chainloader"
fi
if grep -nE '^[[:space:]]*set root=' "$cfg" >/dev/null; then
    fail "grub.cfg overrides root; the Install entry would resolve against the wrong disk"
fi
if grep -qE 'default=eagle-installed' "$cfg" &&
    ! grep -qE 'if \[ -n "\$eagle_inst_dev" \]; then' "$cfg"; then
    fail "installed-system default is not guarded by the marker search"
fi

if command -v grub-script-check >/dev/null 2>&1; then
    grub-script-check "$cfg" || fail "grub-script-check rejected the generated menu"
fi

# The hook must fail on an input it cannot rewrite rather than ship a blank
# boot menu.
mkdir -p "$tmp/empty/boot/grub"
echo "# no live entries" > "$tmp/empty/boot/grub/grub.cfg"
if (cd "$tmp/empty" && bash "$HOOK" >/dev/null 2>&1); then
    fail "hook accepted a grub.cfg without a live kernel line"
fi

# isolinux boot menu: Install stays the default, and the installed-system
# escape hatches use localboot without a live-session entry.
grep -qF 'menu label ^Install Eagle OS' "$SYSLINUX/live.cfg.in" ||
    fail "isolinux Install Eagle OS label is missing"
grep -qF 'menu default' "$SYSLINUX/live.cfg.in" ||
    fail "isolinux Install entry is not the default"
grep -qF 'Boot installed Eagle OS (first hard disk)' "$SYSLINUX/menu.cfg" ||
    fail "isolinux first-hard-disk entry is missing"
grep -qF 'localboot 0x80' "$SYSLINUX/menu.cfg" ||
    fail "isolinux first-hard-disk localboot is missing"
grep -qF 'Boot installed Eagle OS (^next BIOS boot device)' "$SYSLINUX/menu.cfg" ||
    fail "isolinux next-device entry is missing"
grep -qF 'localboot -1' "$SYSLINUX/menu.cfg" ||
    fail "isolinux next-device localboot is missing"
if grep -qF 'Boot from the first hard disk' "$SYSLINUX/utilities.cfg"; then
    fail "utilities.cfg still duplicates the boot-from-disk entry"
fi
if grep -rqF 'Try Eagle OS' "$SYSLINUX"; then
    fail "isolinux templates contain a live-session entry"
fi

echo "boot menu tests: PASS"
