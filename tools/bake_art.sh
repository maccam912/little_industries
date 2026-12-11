#!/usr/bin/env bash
# Rebuild the sprite atlases: render every model in Blender, then pack the frames.
#   tools/bake_art.sh                  everything
#   tools/bake_art.sh sawmill_,w_      only sprites whose names start with these prefixes
# The packer always repacks every frame in art/bake/out/raw.
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
blender_bin="${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}"
raw="$project/art/bake/out/raw"
mkdir -p "$raw"
if [ $# -gt 0 ]; then
    "$blender_bin" --background --factory-startup --python "$project/art/bake/bake.py" -- "$raw" "$1"
else
    "$blender_bin" --background --factory-startup --python "$project/art/bake/bake.py" -- "$raw"
fi
python3 "$project/tools/pack_sprites.py"
"$blender_bin" --background --factory-startup --python-exit-code 1 --python "$project/art/bake/facility_depth.py"
