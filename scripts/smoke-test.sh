#!/usr/bin/env bash
# Eagle OS - QEMU smoke test for the built ISO.
#
# Boots the install-only ISO headlessly over serial and waits for the
# installer to announce itself.  Used by CI after the ISO job; can also be
# run locally.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-600}"
LOG="${LOG:-$ROOT/out/smoke-test.log}"

# Newest ISO wins when several builds are present; ISO=<path> overrides.
iso="${ISO:-}"
if [ -z "$iso" ]; then
    shopt -s nullglob
    candidates=("$ROOT"/out/eagle-os-*.iso)
    shopt -u nullglob
    if [ "${#candidates[@]}" -gt 0 ]; then
        iso="$(printf '%s\n' "${candidates[@]}" | sort -V | tail -n1)"
    fi
fi
[ -n "$iso" ] || {
    echo "no ISO found in $ROOT/out (set ISO=<path> or build out/eagle-os-*.iso)" >&2
    exit 1
}
[ -f "$iso" ] || { echo "ISO not found: $iso" >&2; exit 1; }

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "qemu-system-x86_64 not installed" >&2
    exit 1
}

echo "Booting $iso (timeout ${BOOT_TIMEOUT}s)"
rm -f "$LOG" "$LOG.qemu"
: >"$LOG"
: >"$LOG.qemu"

qemu_pid=""
cleanup() {
    if [ -n "$qemu_pid" ] && kill -0 "$qemu_pid" 2>/dev/null; then
        kill "$qemu_pid" 2>/dev/null || true
        wait "$qemu_pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT

# File-backed serial instead of -nographic: the CI shell has no controlling
# terminal, and QEMU's stdio monitor exits on stdin EOF and stops the VM.
# Poll the serial log so a pass does not wait for the full timeout.
qemu-system-x86_64 \
    -m 2048 \
    -smp 2 \
    -cdrom "$iso" \
    -boot d \
    -display none \
    -monitor none \
    -serial "file:$LOG" \
    -no-reboot \
    -nic user,model=e1000 \
    >"$LOG.qemu" 2>&1 &
qemu_pid=$!

deadline=$((SECONDS + BOOT_TIMEOUT))
result=""
while :; do
    if grep -qE "Kernel panic|end Kernel panic" "$LOG" 2>/dev/null; then
        result="panic"
        break
    fi
    if grep -qE "EAGLE-INSTALLER-READY" "$LOG" 2>/dev/null; then
        result="pass"
        break
    fi
    if ! kill -0 "$qemu_pid" 2>/dev/null; then
        result="exited"
        break
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
        result="timeout"
        break
    fi
    sleep 2
done
cleanup
qemu_pid=""

if [ "$result" = "pass" ]; then
    echo "PASS: the install-only image started the Eagle OS installer"
    grep -E "EAGLE-INSTALLER-READY" "$LOG" | tail -n1
    exit 0
fi

if [ "$result" = "panic" ]; then
    echo "FAIL: kernel panic detected" >&2
    grep -A30 "Kernel panic" "$LOG" >&2 || true
    exit 1
fi

echo "FAIL: the installer did not start within ${BOOT_TIMEOUT}s ($result)" >&2
echo "----- last 120 serial log lines -----" >&2
tail -n 120 "$LOG" >&2 || true
if [ -s "$LOG.qemu" ]; then
    echo "----- last 20 QEMU stderr lines -----" >&2
    tail -n 20 "$LOG.qemu" >&2 || true
fi
exit 1
