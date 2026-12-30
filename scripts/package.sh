#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

NAME="$(grep -oE 'name:[[:space:]]*"[^"]+"' pyro-plugin.moon | head -n1 | cut -d'"' -f2)"
VER="$(grep -oE 'version:[[:space:]]*"[^"]+"' pyro-plugin.moon | head -n1 | cut -d'"' -f2)"

if [ -z "$NAME" ] || [ -z "$VER" ]; then
  echo "ERROR: could not read name/version from pyro-plugin.moon" >&2
  exit 1
fi

OUT_DIR="$ROOT/dist"
mkdir -p "$OUT_DIR"
ARCHIVE="$OUT_DIR/${NAME}-${VER}.tar.gz"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

DEST="$STAGE/$NAME"
mkdir -p "$DEST"
cp -a pyro-plugin.moon init.lua README.md modules tests scripts "$DEST/"
rm -f "$DEST/dist"/*.tar.gz 2>/dev/null || true

tar -czf "$ARCHIVE" -C "$STAGE" "$NAME"
SHA="$(sha256sum "$ARCHIVE" | awk '{print $1}')"
echo "PACKAGED: $ARCHIVE"
echo "SIZE:     $(stat -c%s "$ARCHIVE") bytes"
echo "SHA256:   $SHA"
