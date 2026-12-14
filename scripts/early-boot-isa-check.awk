# Eagle OS - flag unsupported x86-64-v3 instructions in early-boot code.
#
# Reads `objdump -d` output for the kernel decompressor and EFI stub and
# prints one line per offending instruction, prefixed with the enclosing
# function name.  The caller treats non-empty output as a build failure.
#
# zstd is exempt inside its runtime-dispatched *_bmi2 functions.  Those are
# built with __attribute__((target("bmi2"))) and only invoked after
# ZSTD_cpuSupportsBmi2() has confirmed CPU support, so they never execute on
# a baseline x86-64 machine.  Everything else must stay baseline.
#
# Usage: awk -f early-boot-isa-check.awk <objdump-disassembly>

# A new object file or section resets the current function.  Instructions
# that appear before the first function label are reported with an empty
# prefix rather than inheriting the previous file's symbol.
/ file format / {
    fn = ""
    next
}
/^Disassembly of section / {
    fn = ""
    next
}

# objdump function labels look like:
#   0000000000000000 <HUF_decompress4X2_usingDTable_internal_bmi2>:
/^[0-9a-fA-F]+ <[^>]+>:$/ {
    fn = $2
    gsub(/[<>:]/, "", fn)
    next
}

# BMI1/BMI2/ADX mnemonics.  The surrounding whitespace keeps unrelated
# symbols such as "foo_shlx_helper" from matching.
/[[:space:]](shrx|shlx|sarx|rorx|andn|bzhi|mulx|pdep|pext|adcx|adox)[[:space:]]/ {
    if (fn ~ /bmi2/)
        next
    print fn " " $0
}
