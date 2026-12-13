#!/usr/bin/env bash
# Render the Eagle OS source wallpapers to PNG at common desktop sizes.
# Uses rsvg-convert if present, otherwise ImageMagick's convert.
set -euo pipefail

SOURCE="${BASH_SOURCE[0]:-$0}"
SCRIPT_DIR="$(cd -- "$(dirname -- "$SOURCE")" && pwd -P)"
OUTPUT_DIR="$SCRIPT_DIR/generated"

SVGS=(
    "$SCRIPT_DIR/cobalt-circuit.svg"
    "$SCRIPT_DIR/crimson-horizon.svg"
    "$SCRIPT_DIR/silver-ring.svg"
)

for svg in "${SVGS[@]}"; do
    if [[ ! -f "$svg" ]]; then
        echo "error: wallpaper SVG not found: $svg" >&2
        exit 1
    fi
done

if command -v rsvg-convert >/dev/null 2>&1; then
    CONVERTER="rsvg-convert"
elif command -v convert >/dev/null 2>&1; then
    CONVERTER="convert"
else
    echo "error: neither rsvg-convert nor ImageMagick convert was found in PATH." >&2
    echo "error: install librsvg2-bin (rsvg-convert) or imagemagick (convert), then re-run this script." >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"

for svg in "${SVGS[@]}"; do
    name="$(basename "${svg%.svg}")"
    for SIZE in 1920x1080 2560x1440 3840x2160; do
        WIDTH="${SIZE%x*}"
        HEIGHT="${SIZE#*x}"
        OUTPUT_FILE="$OUTPUT_DIR/${name}-${SIZE}.png"
        echo "Rendering $OUTPUT_FILE (${WIDTH}x${HEIGHT}) with $CONVERTER ..."
        if [[ "$CONVERTER" == "rsvg-convert" ]]; then
            rsvg-convert --width="$WIDTH" --height="$HEIGHT" --output="$OUTPUT_FILE" "$svg"
        else
            convert -background "#04060B" "$svg" -resize "${WIDTH}x${HEIGHT}!" "$OUTPUT_FILE"
        fi
    done
done

echo "Done. PNG wallpapers written to: $OUTPUT_DIR"
