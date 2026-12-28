#!/usr/bin/env bash
# Eagle OS - regression test for eagle-wallpaper-init.
#
# Exercises the seeder against a fake xfconf-query and xrandr, so it can run
# on any Linux machine without an X server or an Xfce session.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
HELPER="${HELPER:-$ROOT/config/includes.chroot/usr/local/bin/eagle-wallpaper-init}"
[ -r "$HELPER" ] || { echo "missing $HELPER" >&2; exit 1; }
HELPER="$(readlink -f "$HELPER")"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

mkdir -p "$tmp/bin" "$tmp/store" "$tmp/wall"
cp "$ROOT/config/branding/wallpapers/eagle-wallpaper.png" "$tmp/wall/eagle-wallpaper.png" 2>/dev/null ||
    : > "$tmp/wall/eagle-wallpaper.png"

# Both the Bash fallback and the Rust binary accept EAGLE_WALLPAPER, so the
# test points them at a temporary file instead of writing to /usr/share.
WALLPAPER_OVERRIDE="$tmp/wall/eagle-wallpaper.png"

cat > "$tmp/bin/xrandr" <<'EOF'
#!/bin/bash
printf '%s\n' \
    'eDP-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 344mm x 194mm' \
    'HDMI-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis) 597mm x 336mm' \
    'DP-1 disconnected (normal left inverted right x axis y axis)'
EOF

cat > "$tmp/bin/xfconf-query" <<'EOF'
#!/bin/bash
# Tiny stand-in for xfconf-query; stores "<property>\t<value>" lines.
store=${FAKE_XFCONF_STORE:?}
prop="" list=0 value_only=0 set=0 val=""
while [ $# -gt 0 ]; do
    case "$1" in
        -c) shift ;;
        -p) prop=$2; shift ;;
        -l) list=1 ;;
        -v) value_only=1 ;;
        -n) ;;
        -t) shift ;;
        -s) set=1; val=$2; shift ;;
        *) : ;;
    esac
    shift
done
if [ "$list" -eq 1 ]; then
    cut -f1 "$store"
    exit 0
fi
[ -n "$prop" ] || exit 1
if [ "$set" -eq 1 ]; then
    awk -F '\t' -v k="$prop" -v v="$val" '$1 != k' "$store" > "$store.new"
    printf '%s\t%s\n' "$prop" "$val" >> "$store.new"
    mv "$store.new" "$store"
    exit 0
fi
line=$(awk -F '\t' -v k="$prop" '$1 == k { print; exit }' "$store")
[ -n "$line" ] || exit 1
[ "$value_only" -eq 1 ] && printf '%s\n' "${line#*$'\t'}" || printf '%s\n' "$line"
EOF
chmod 0755 "$tmp/bin/xrandr" "$tmp/bin/xfconf-query"

newstore() {
    store="$tmp/store/$1"
    : > "$store"
    printf '%s\t%s\n' /general/workspace_count "${2:-4}" >> "$store"
}
run_helper() {
    PATH="$tmp/bin:$PATH" FAKE_XFCONF_STORE="$store" \
        EAGLE_WALLPAPER="$WALLPAPER_OVERRIDE" \
        XDG_SESSION_TYPE="${XDG_SESSION_TYPE:-x11}" "$HELPER"
}
count() { grep -cF -- "$1" "$store" || true; }
value() { awk -F '\t' -v k="$1" '$1 == k { print $2; exit }' "$store"; }

fail=0
ok() { printf 'ok   %s\n' "$*"; }
bad() { printf 'FAIL %s\n' "$*"; fail=1; }

# 1. Fresh user: every connected output gets one key per workspace, but the
#    disconnected output does not.
newstore fresh 4
run_helper
if [ "$(count '/backdrop/screen0/monitoreDP-1/workspace0/last-image')" = 1 ] &&
    [ "$(count '/backdrop/screen0/monitorHDMI-1/workspace3/last-image')" = 1 ] &&
    [ "$(count '/backdrop/screen0/monitorDP-1/')" = 0 ]; then
    ok "seeds connected outputs only"
else
    bad "seeding did not match the connected outputs"
fi
if [ "$(value /last-settings-migration-version)" = 1 ]; then
    ok "records the migration marker"
else
    bad "migration marker was not written"
fi

# 2. Idempotent: a second run adds nothing.
before=$(wc -l < "$store")
run_helper
after=$(wc -l < "$store")
if [ "$before" = "$after" ]; then
    ok "second run is a no-op"
else
    bad "second run rewrote properties ($before -> $after lines)"
fi

# 3. A user wallpaper choice is preserved.
newstore user 4
printf '%s\t%s\n' /backdrop/screen0/monitoreDP-1/workspace0/last-image /home/user/mine.png >> "$store"
run_helper
if [ "$(value /backdrop/screen0/monitoreDP-1/workspace0/last-image)" = /home/user/mine.png ]; then
    ok "keeps a user wallpaper choice"
else
    bad "user wallpaper was overwritten"
fi

# 4. A deliberate "no wallpaper" (image-style only) is preserved.
newstore none 4
printf '%s\t%s\n' /backdrop/screen0/monitorHDMI-1/workspace2/image-style 0 >> "$store"
run_helper
if [ "$(count '/backdrop/screen0/monitorHDMI-1/workspace2/last-image')" = 0 ]; then
    ok "keeps a deliberate no-wallpaper setting"
else
    bad "seeded a wallpaper over image-style=0"
fi

# 5. Workspace count is honoured and clamped.
newstore many 99
run_helper
if [ "$(count '/backdrop/screen0/monitoreDP-1/workspace11/last-image')" = 1 ] &&
    [ "$(count '/backdrop/screen0/monitoreDP-1/workspace12/')" = 0 ]; then
    ok "clamps the workspace count to 12"
else
    bad "workspace count clamp failed"
fi
newstore bogus abc
run_helper
if [ "$(count '/backdrop/screen0/monitoreDP-1/workspace3/last-image')" = 1 ] &&
    [ "$(count '/backdrop/screen0/monitoreDP-1/workspace4/')" = 0 ]; then
    ok "falls back to four workspaces on a bad count"
else
    bad "bad workspace count fallback failed"
fi

# 6. Wayland sessions are left to xfdesktop.
newstore wayland 4
XDG_SESSION_TYPE=wayland run_helper
if [ "$(wc -l < "$store")" = 1 ]; then
    ok "does nothing in a Wayland session"
else
    bad "Wayland session was modified"
fi

[ "$fail" -eq 0 ] || exit 1
