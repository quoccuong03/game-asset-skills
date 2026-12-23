#!/usr/bin/env bash
# Fetch the four review scripts this skill builds on, at a pinned commit, from
# https://github.com/majidmanzarpour/blender-game-skills (MIT, (c) 2026 Majid Manzarpour),
# and Asset Checker from https://github.com/quoccuong03/asset-checker (MIT), also pinned.
set -euo pipefail
SHA=f5a1a73aad4a75911185df76dcafd60b1a506c6d
CHECKER_SHA=2f977a247baf41e0131cfa35aafb997a538ab61d
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="$HERE/upstream"
[ -f "$OUT/.sha" ] && [ "$(cat "$OUT/.sha")" = "$SHA $CHECKER_SHA" ] && { echo "upstream scripts already present"; exit 0; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
RAW="https://raw.githubusercontent.com/majidmanzarpour/blender-game-skills/$SHA"
for f in validate roundtrip review_render compose_review; do curl -fsSL "$RAW/skills/blender-image-to-3d/scripts/$f.py" -o "$TMP/$f.py"; done
curl -fsSL "$RAW/LICENSE" -o "$TMP/LICENSE"
patch -s "$TMP/review_render.py" "$HERE/review_render.patch"   # weld before wireframe: split UV seams made it explode
C="$TMP/asset-checker"; mkdir -p "$C/server" "$C/public"
for f in server/cli.js public/glb-check.js package.json LICENSE; do curl -fsSL "https://raw.githubusercontent.com/quoccuong03/asset-checker/$CHECKER_SHA/$f" -o "$C/$f"; done
mkdir -p "$OUT"; cp -R "$C" "$OUT/"; cp "$TMP"/*.py "$TMP/LICENSE" "$OUT/"; echo "$SHA $CHECKER_SHA" > "$OUT/.sha"
echo "upstream scripts ready in $OUT"
