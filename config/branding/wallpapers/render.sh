#!/usr/bin/env bash
# Render eagle-wallpaper.svg to PNG at common desktop sizes.
# Uses rsvg-convert if present, otherwise ImageMagick's convert.
set -euo pipefail

SOURCE="${BASH_SOURCE[0]:-$0}"
SCRIPT_DIR="$(cd -- "$(dirname -- "$SOURCE")" && pwd -P)"
ROOT_DIR="$SCRIPT_DIR"
SVG_FILE="$ROOT_DIR/eagle-wallpaper.svg"
OUTPUT_DIR="$ROOT_DIR/generated"

if [[ ! -f "$SVG_FILE" ]]; then
    echo "error: wallpaper SVG not found: $SVG_FILE" >&2
    exit 1
fi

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

for SIZE in 1920x1080 2560x1440 3840x2160; do
    WIDTH="${SIZE%x*}"
    HEIGHT="${SIZE#*x}"
    OUTPUT_FILE="$OUTPUT_DIR/eagle-wallpaper-${SIZE}.png"
    echo "Rendering $OUTPUT_FILE (${WIDTH}x${HEIGHT}) with $CONVERTER ..."
    if [[ "$CONVERTER" == "rsvg-convert" ]]; then
        rsvg-convert --width="$WIDTH" --height="$HEIGHT" --output="$OUTPUT_FILE" "$SVG_FILE"
    else
        convert -background "#0B0E14" "$SVG_FILE" -resize "${WIDTH}x${HEIGHT}!" "$OUTPUT_FILE"
    fi
done

echo "Done. PNG wallpapers written to: $OUTPUT_DIR"
