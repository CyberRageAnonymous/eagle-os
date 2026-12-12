#!/usr/bin/env bash
# Eagle OS - QEMU smoke test for the built ISO.
#
# Boots the live ISO headlessly over serial and waits for the login prompt.
# Used by CI after the ISO job; can also be run locally.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-420}"
LOG="${LOG:-$ROOT/out/smoke-test.log}"

iso="$(ls "$ROOT"/out/eagle-os-*.iso 2>/dev/null | head -n1 || true)"
[ -n "$iso" ] || { echo "no ISO found in $ROOT/out" >&2; exit 1; }

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "qemu-system-x86_64 not installed" >&2
    exit 1
}

echo "Booting $iso (timeout ${BOOT_TIMEOUT}s)"
set +e
# Use a file-backed serial console instead of -nographic: the CI shell has no
# controlling terminal, and QEMU's stdio monitor exits on stdin EOF, which used
# to stop the VM a few seconds after ISOLINUX with status 0.
timeout "$BOOT_TIMEOUT" qemu-system-x86_64 \
    -m 2048 \
    -smp 2 \
    -cdrom "$iso" \
    -boot d \
    -display none \
    -monitor none \
    -serial "file:$LOG" \
    -no-reboot \
    -nic user,model=e1000 \
    >"$LOG.qemu" 2>&1
status=$?
set -e

echo "QEMU exit status: $status (124 = timeout, expected on success)"

if grep -qE "Kernel panic|end Kernel panic" "$LOG"; then
    echo "FAIL: kernel panic detected" >&2
    grep -A30 "Kernel panic" "$LOG" >&2 || true
    exit 1
fi

if grep -qE "eagle-os login:" "$LOG"; then
    echo "PASS: the live system reached its login prompt"
    grep -E "eagle-os login:" "$LOG" | tail -n1
    exit 0
fi

echo "FAIL: login prompt was not reached within ${BOOT_TIMEOUT}s (QEMU status $status)" >&2
echo "----- last 120 serial log lines -----" >&2
tail -n 120 "$LOG" >&2 || true
if [ -s "$LOG.qemu" ]; then
    echo "----- last 20 QEMU stderr lines -----" >&2
    tail -n 20 "$LOG.qemu" >&2 || true
fi
exit 1
