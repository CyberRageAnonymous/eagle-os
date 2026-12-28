#!/usr/bin/env bash
# Eagle OS - UEFI (OVMF) smoke test for the built ISO.
#
# Boots the install-only ISO through OVMF and waits for the installer marker
# on the serial console. This catches UEFI-only regressions (missing EFI
# stub, bad GRUB handoff, OVMF exception) that the BIOS smoke test cannot see;
# with "quiet splash" the marker is the only reliable end-to-end signal.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BOOT_TIMEOUT="${UEFI_BOOT_TIMEOUT:-600}"
WORK="${UEFI_WORK:-$ROOT/out/uefi-smoke}"
LOG="$WORK/serial.log"
QEMU_LOG="$WORK/qemu.log"

# UEFI_ISO=<path> overrides; otherwise the newest ISO wins.
iso="${UEFI_ISO:-}"
if [ -z "$iso" ]; then
    shopt -s nullglob
    candidates=("$ROOT"/out/eagle-os-*.iso)
    shopt -u nullglob
    if [ "${#candidates[@]}" -gt 0 ]; then
        iso="$(printf '%s\n' "${candidates[@]}" | sort -V | tail -n1)"
    fi
fi
[ -n "$iso" ] || { echo "no ISO found (set UEFI_ISO or build out/eagle-os-*.iso)" >&2; exit 1; }
[ -f "$iso" ] || { echo "ISO not found: $iso (set UEFI_ISO or build out/eagle-os-*.iso)" >&2; exit 1; }

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "qemu-system-x86_64 not installed" >&2
    exit 1
}

ovmf_code="${OVMF_CODE:-}"
ovmf_vars="${OVMF_VARS:-}"
if [ -z "$ovmf_code" ]; then
    for candidate in \
        /usr/share/OVMF/OVMF_CODE_4M.fd \
        /usr/share/OVMF/OVMF_CODE.fd \
        /usr/share/edk2/ovmf/OVMF_CODE.fd; do
        if [ -f "$candidate" ]; then
            ovmf_code="$candidate"
            break
        fi
    done
fi
if [ -z "$ovmf_vars" ]; then
    for candidate in \
        /usr/share/OVMF/OVMF_VARS_4M.fd \
        /usr/share/OVMF/OVMF_VARS.fd \
        /usr/share/edk2/ovmf/OVMF_VARS.fd; do
        if [ -f "$candidate" ]; then
            ovmf_vars="$candidate"
            break
        fi
    done
fi
[ -n "$ovmf_code" ] && [ -f "$ovmf_code" ] || {
    echo "OVMF code firmware not found (install the ovmf package)" >&2
    exit 1
}
[ -n "$ovmf_vars" ] && [ -f "$ovmf_vars" ] || {
    echo "OVMF variables template not found (install the ovmf package)" >&2
    exit 1
}

rm -rf "$WORK"
mkdir -p "$WORK"
cp "$ovmf_vars" "$WORK/OVMF_VARS.fd"

echo "UEFI booting $iso with $ovmf_code (timeout ${BOOT_TIMEOUT}s)"

qemu_pid=""
cleanup() {
    if [ -n "$qemu_pid" ] && kill -0 "$qemu_pid" 2>/dev/null; then
        kill "$qemu_pid" 2>/dev/null || true
        wait "$qemu_pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT

qemu-system-x86_64 \
    -machine q35 \
    -m 2048 \
    -smp 2 \
    -cpu qemu64 \
    -drive if=pflash,format=raw,readonly=on,file="$ovmf_code" \
    -drive if=pflash,format=raw,file="$WORK/OVMF_VARS.fd" \
    -cdrom "$iso" \
    -boot d \
    -display none \
    -monitor none \
    -serial "file:$LOG" \
    -no-reboot \
    -nic user,model=e1000 \
    >"$QEMU_LOG" 2>&1 &
qemu_pid=$!

deadline=$((SECONDS + BOOT_TIMEOUT))
result=""
while :; do
    # The installer prints this marker on /dev/ttyS0 before whiptail starts.
    if grep -qE "EAGLE-INSTALLER-READY" "$LOG" 2>/dev/null; then
        result="pass"
        break
    fi
    if grep -qE "X64 Exception|Invalid Opcode|Kernel panic|end Kernel panic" "$LOG" 2>/dev/null; then
        result="crash"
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

if [ "$result" = "pass" ]; then
    echo "PASS: the UEFI boot started the Eagle OS installer"
    grep -E "EAGLE-INSTALLER-READY" "$LOG" | tail -n1
    exit 0
fi

echo "FAIL: UEFI boot did not start the Eagle OS installer ($result)" >&2
echo "----- last 120 serial log lines -----" >&2
tail -n 120 "$LOG" >&2 || true
if [ -s "$QEMU_LOG" ]; then
    echo "----- last 20 QEMU stderr lines -----" >&2
    tail -n 20 "$QEMU_LOG" >&2 || true
fi
exit 1
