#!/bin/bash
# Regenerates every Vantuz icon from the SVGs next to this script (macOS only).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PY="${VANTUZ_PYTHON:-$ROOT/../.tools/venv/bin/python}"
swiftc -O "$HERE/render.swift" -o "$TMP/render"
"$PY" "$HERE/generate.py" "$TMP/render" "$TMP"
cp "$HERE/logo.svg" "$ROOT/assets/images/logo.svg"
cp "$HERE/mac_handle.svg" "$HERE/mac_cup.svg" "$ROOT/macos/Runner/AppIcon.icon/Assets/"
