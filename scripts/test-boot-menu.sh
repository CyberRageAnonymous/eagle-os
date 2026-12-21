#!/usr/bin/env bash
# Eagle OS - regression tests for the install-only boot menu.
#
# Runs the GRUB menu hook against a synthetic live-build grub.cfg and checks
# the two-entry text menu, branch-specific timeouts, installed-system
# default, BIOS search loading, font staging and the text-only platform
# setup. Both BIOS and UEFI use this GRUB menu.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
HOOK="$ROOT/config/hooks/normal/0800-menu.hook.binary"
BUILD="$ROOT/config/live-build/build.sh"
GRUB_SETUP="$ROOT/config/bootloaders/grub-pc/config.cfg"
[ -r "$HOOK" ] || { echo "missing $HOOK" >&2; exit 1; }
[ -r "$BUILD" ] || { echo "missing $BUILD" >&2; exit 1; }
[ -r "$GRUB_SETUP" ] || { echo "missing $GRUB_SETUP" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$tmp/boot/grub/i386-pc"
printf 'font\n' > "$tmp/boot/grub/i386-pc/unicode.pf2"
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
[ -f "$tmp/boot/grub/unicode.pf2" ] ||
    fail "hook did not stage the BIOS unicode.pf2 font at boot/grub/unicode.pf2"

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
    /^insmod part_msdos$/ { msdos = 1 }
    /^insmod ext2$/ { ext = 1 }
    /^insmod btrfs$/ { btrfs = 1 }
    /^search --no-floppy --file --set=eagle_inst_dev \/etc\/eagle-os\/installed$/ && !seen {
        seen = 1
        if (!(part && msdos && ext && btrfs)) bad = 1
    }
    END { exit !(seen && !bad) }
' "$cfg"; then
    fail "filesystem and partition drivers are not loaded before the marker search"
fi
guard_line=$(grep -nF 'if [ "${grub_platform}" != "efi" ]; then' "$cfg" |
    head -n1 | cut -d: -f1 || true)
search_line=$(grep -nF '    insmod search' "$cfg" |
    head -n1 | cut -d: -f1 || true)
first_search=$(grep -nF 'search --no-floppy --file --set=eagle_inst_dev' "$cfg" |
    head -n1 | cut -d: -f1 || true)
if [ -z "$guard_line" ] || [ -z "$search_line" ] || [ -z "$first_search" ] ||
    [ "$search_line" -le "$guard_line" ] || [ "$search_line" -ge "$first_search" ]; then
    fail "BIOS search module is not loaded after the platform guard and before the search"
fi
grep -qF 'set default=eagle-installed' "$cfg" ||
    fail "installed-system default is missing"
grep -qF 'set prefix=($eagle_inst_dev)/boot/grub' "$cfg" ||
    fail "installed-system prefix is missing"
grep -qF 'configfile ($eagle_inst_dev)/boot/grub/grub.cfg' "$cfg" ||
    fail "installed-system configfile target is missing"
grep -qF 'set timeout=2' "$cfg" ||
    fail "installed-system 2-second timeout is missing"
grep -qF 'set timeout=10' "$cfg" ||
    fail "fresh-medium 10-second timeout is missing"
grep -qF 'set timeout_style=hidden' "$cfg" ||
    fail "installed-system hidden timeout style is missing"
grep -qF 'set timeout_style=menu' "$cfg" ||
    fail "fresh-medium menu timeout style is missing"
if ! awk '
    /^if \[ -n "\$eagle_inst_dev" \]; then$/ { in_if = 1; next }
    /^else$/ && in_if { seen_if = 1; in_if = 0; in_else = 1; next }
    /^fi$/ && (in_if || in_else) {
        if (in_if) { seen_if = 1 }
        if (in_else) { seen_else = 1 }
        in_if = 0; in_else = 0; next
    }
    in_if && /set default=eagle-installed/ { def_inst = 1 }
    in_if && /set timeout=2$/ { timeout_inst = 1 }
    in_if && /set timeout_style=hidden/ { style_inst = 1 }
    in_else && /set default=0/ { def_fresh = 1 }
    in_else && /set timeout=10$/ { timeout_fresh = 1 }
    in_else && /set timeout_style=menu/ { style_fresh = 1 }
    END {
        exit !(seen_if && seen_else && def_inst && timeout_inst && style_inst && \
               def_fresh && timeout_fresh && style_fresh)
    }
' "$cfg"; then
    fail "timeout/default settings are not split correctly between the installed and fresh branches"
fi
if grep -E '^[[:space:]]*set timeout=' "$cfg" | grep -qvE 'set timeout=(2|10)$'; then
    fail "grub.cfg sets an unexpected timeout value"
fi
if grep -qF 'submenu' "$cfg" || grep -qF 'Utilities' "$cfg" ||
    grep -qF 'fwsetup' "$cfg" || grep -qF 'Verify integrity' "$cfg"; then
    fail "grub.cfg still contains the removed extra menu entries"
fi
grep -qF 'terminal_output console' "$GRUB_SETUP" ||
    fail "GRUB setup does not select the text console"
grep -qF 'set default=0' "$GRUB_SETUP" ||
    fail "GRUB setup does not default to the first entry"
active_setup="$(grep -vE '^[[:space:]]*#' "$GRUB_SETUP" || true)"
if grep -qE 'gfxterm|loadfont|gfxmode|unicode\.pf2|theme\.cfg|insmod[[:space:]]+(png|efi_gop|efi_uga|all_video|video_bochs|video_cirrus|play)|terminal_output[[:space:]]+gfxterm|(^|[[:space:]])play[[:space:]]' <<<"$active_setup"; then
    fail "GRUB setup is not text-only (graphical/font/video setup is still active)"
fi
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
    grub-script-check "$GRUB_SETUP" || fail "grub-script-check rejected the GRUB setup config"
fi

# The hook must fail on an input it cannot rewrite rather than ship a blank
# boot menu.
mkdir -p "$tmp/empty/boot/grub"
echo "# no live entries" > "$tmp/empty/boot/grub/grub.cfg"
if (cd "$tmp/empty" && bash "$HOOK" >/dev/null 2>&1); then
    fail "hook accepted a grub.cfg without a live kernel line"
fi

grep -qF -- '--bootloaders "grub-pc,grub-efi"' "$BUILD" ||
    fail "build.sh does not select grub-pc for BIOS and grub-efi for UEFI"
grep -qF 'grub_eltorito' "$BUILD" ||
    fail "build.sh does not verify the BIOS GRUB El Torito boot image"
grep -qF 'set timeout=10' "$BUILD" ||
    fail "build.sh does not check the fresh-medium menu timeout"
grep -qF 'set timeout=2' "$BUILD" ||
    fail "build.sh does not check the installed-system timeout"
grep -qF 'set timeout_style=hidden' "$BUILD" ||
    fail "build.sh does not check the hidden timeout style"
grep -qF 'set timeout_style=menu' "$BUILD" ||
    fail "build.sh does not check the menu timeout style"
grep -qF 'terminal_output console' "$BUILD" ||
    fail "build.sh does not check the text-only GRUB setup"

echo "boot menu tests: PASS"
