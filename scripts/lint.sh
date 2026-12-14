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
# 8. Result
# ---------------------------------------------------------------------------
if [ "$fail" -ne 0 ]; then
    printf '\033[1;31m[FAILED]\033[0m lint found problems\n'
    exit 1
fi
printf '\033[1;32m[PASSED]\033[0m repository looks good\n'
