#!/usr/bin/env bash
# Eagle OS - compile the Rust helper binaries into out/helpers/.
#
# Default mode runs in a Debian trixie container so the binaries link against
# the same glibc as the live image:
#   bash scripts/build-helpers.sh
# On a Debian trixie host with rustc and cargo (>= 1.75) installed:
#   bash scripts/build-helpers.sh --native
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

MANIFEST="tools/eagle-tools/Cargo.toml"
OUT_DIR="$ROOT/out/helpers"
BINS=(eagle-info eagle-wallpaper-init eagle-xfdesktop eagle-trust-launchers)

MODE="docker"
case "${1:-}" in
    "") ;;
    --native) MODE="native" ;;
    -h|--help)
        printf 'Usage: %s [--native]\n' "$0"
        exit 0
        ;;
    *)
        echo "unknown option: $1" >&2
        exit 2
        ;;
esac

[ -f "$MANIFEST" ] || { echo "missing $MANIFEST" >&2; exit 1; }

if [ "$MODE" = "docker" ]; then
    command -v docker >/dev/null 2>&1 || {
        echo "docker is required (or pass --native on a trixie host)" >&2
        exit 1
    }
    docker run --rm -v "$ROOT":/build -w /build debian:trixie \
        bash -euxo pipefail -c '
            apt-get update
            DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
                rustc cargo
            export CARGO_TARGET_DIR=/tmp/eagle-tools-target
            cargo test --offline --locked --manifest-path tools/eagle-tools/Cargo.toml
            cargo build --release --offline --locked \
                --manifest-path tools/eagle-tools/Cargo.toml
            install -d -m 0755 /build/out/helpers
            for b in eagle-info eagle-wallpaper-init eagle-xfdesktop eagle-trust-launchers; do
                install -m 0755 "/tmp/eagle-tools-target/release/$b" "/build/out/helpers/$b"
            done
            HELPER=/tmp/eagle-tools-target/release/eagle-wallpaper-init \
                bash scripts/test-wallpaper-init.sh
            owner="$(stat -c "%u:%g" /build)"
            chown -R "$owner" /build/out/helpers
        '
else
    for tool in cargo rustc; do
        command -v "$tool" >/dev/null 2>&1 || {
            echo "missing $tool (install rustc and cargo >= 1.75)" >&2
            exit 1
        }
    done
    target="$(mktemp -d "${TMPDIR:-/tmp}/eagle-tools-target.XXXXXX")"
    trap 'rm -rf "$target"' EXIT HUP INT TERM
    export CARGO_TARGET_DIR="$target"
    cargo test --offline --locked --manifest-path "$MANIFEST"
    cargo build --release --offline --locked --manifest-path "$MANIFEST"
    install -d -m 0755 "$OUT_DIR"
    for b in "${BINS[@]}"; do
        install -m 0755 "$target/release/$b" "$OUT_DIR/$b"
    done
    HELPER="$OUT_DIR/eagle-wallpaper-init" bash scripts/test-wallpaper-init.sh
fi

echo "Helper binaries ready in $OUT_DIR:"
ls -l "$OUT_DIR"
