#!/usr/bin/env bash
# Exports the project for the web into ./docs (single-threaded, GitHub Pages friendly).
# Usage: ./tools/export_web.sh   (set GODOT=/path/to/godot if it is not on PATH)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT_BIN="${GODOT:-godot}"
mkdir -p docs
"$GODOT_BIN" --headless --path "$ROOT" --export-release "Web" "docs/index.html"
touch docs/.nojekyll
echo "Web build exported to docs/"
