#!/usr/bin/env bash
# Build the clean public deploy directory for the Eagle OS website.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
DIST="$ROOT/dist"

public_files=(
    index.html
    features.html
    download.html
    docs.html
    404.html
    _headers
    _redirects
    site.webmanifest
    robots.txt
    sitemap.xml
    google5a5592692a1e630a.html
)
public_dirs=(
    assets
    data
    .well-known
)

for item in "${public_files[@]}" "${public_dirs[@]}"; do
    if [ ! -e "$ROOT/$item" ]; then
        printf 'missing required public path: %s\n' "$item" >&2
        exit 1
    fi
done

rm -rf "$DIST"
mkdir -p "$DIST"

for item in "${public_files[@]}"; do
    cp "$ROOT/$item" "$DIST/$item"
done
for item in "${public_dirs[@]}"; do
    cp -R "$ROOT/$item" "$DIST/$item"
done

# Root copy for the Netlify rewrite; Drop uploads omit .well-known.
cp "$ROOT/.well-known/security.txt" "$DIST/security.txt"

printf 'Built %s\n' "$DIST"
