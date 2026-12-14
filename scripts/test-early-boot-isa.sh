#!/usr/bin/env bash
# Eagle OS - regression tests for scripts/early-boot-isa-check.awk.
#
# Feeds synthetic objdump output to the filter and checks that BMI/ADX
# instructions are reported for baseline code, exempted inside zstd's
# runtime-dispatched *_bmi2 functions, and still reported when they appear
# before the first function label or in a new section.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
FILTER="$ROOT/scripts/early-boot-isa-check.awk"
[ -r "$FILTER" ] || { echo "missing $FILTER" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() { echo "FAIL: $*" >&2; exit 1; }

cat >"$tmp/mixed.txt" <<'EOF'
first.o:     file format elf64-x86-64

Disassembly of section .text:

0000000000000000 <HUF_decompress4X2_usingDTable_internal_bmi2>:
   0:	c4 e2 49 f7 c0       	shlx   %esi,%eax,%eax
  10:	c4 e2 43 f7 06       	shrx   %edi,(%rsi),%eax

second.o:     file format elf64-x86-64

Disassembly of section .text:

  20:	c4 e2 fb f7 06       	shrx   %rax,(%rsi),%rax

0000000000000030 <HUF_decompress4X2_usingDTable_internal_default>:
  30:	48 89 e5             	mov    %rsp,%rbp
  33:	48 c1 e8 03          	shr    $0x3,%rax

0000000000000040 <baseline_shift>:
  40:	c4 e2 49 f7 c0       	shlx   %esi,%eax,%eax

Disassembly of section .text.unlikely:

  50:	c4 e2 fb f7 06       	shrx   %rax,(%rsi),%rax

Disassembly of section .text:

0000000000000060 <andn_user>:
  60:	c4 e2 e0 f2 c1       	andn   %rax,%rbx,%rax
  70:	c4 e2 79 f6 c1       	adcx   %rcx,%rax
EOF

out="$(awk -f "$FILTER" "$tmp/mixed.txt")"
[ -n "$out" ] || fail "filter missed every offending instruction"

lines="$(printf '%s\n' "$out" | wc -l)"
[ "$lines" -eq 5 ] || fail "expected 5 reported instructions, got $lines"

if printf '%s\n' "$out" | grep -q 'bmi2'; then
    fail "filter reported an instruction inside a runtime-dispatched _bmi2 function"
fi
if printf '%s\n' "$out" | grep -q 'default'; then
    fail "filter reported a baseline default function"
fi
printf '%s\n' "$out" | grep -q '^baseline_shift ' ||
    fail "filter missed shlx in baseline_shift"
printf '%s\n' "$out" | grep -q '^andn_user ' ||
    fail "filter missed andn/adcx in andn_user"
printf '%s\n' "$out" | grep -qE '^ +20:' ||
    fail "filter missed an instruction before the first function label"
printf '%s\n' "$out" | grep -qE '^ +50:' ||
    fail "filter missed an instruction at the start of a new section"

cat >"$tmp/clean.txt" <<'EOF'
clean.o:     file format elf64-x86-64

Disassembly of section .text:

0000000000000000 <portable_copy>:
   0:	48 89 e5             	mov    %rsp,%rbp
   3:	48 c1 e8 03          	shr    $0x3,%rax
   7:	c3                   	ret
EOF

if [ -n "$(awk -f "$FILTER" "$tmp/clean.txt")" ]; then
    fail "filter flagged baseline-only code"
fi

echo "early-boot ISA filter tests: PASS"
