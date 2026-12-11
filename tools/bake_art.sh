#!/usr/bin/env bash
# Rebuild both original Blender model sets, or select a set and model prefixes.
#   tools/bake_art.sh
#   tools/bake_art.sh sawmill_,w_
#   tools/bake_art.sh --campaign
#   tools/bake_art.sh --campaign furnace_,mine_
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
blender_bin="${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}"
python_bin="${PYTHON_BIN:-python3}"
if ! "$python_bin" -c 'import PIL, numpy' 2>/dev/null; then
    if /usr/bin/python3 -c 'import PIL, numpy' 2>/dev/null; then
        python_bin=/usr/bin/python3
    else
        echo "Packing requires a Python installation with Pillow and NumPy. Set PYTHON_BIN to its executable." >&2
        exit 1
    fi
fi

bake() {
    local raw="$project/art/bake/out/$1"
    shift
    mkdir -p "$raw"
    "$blender_bin" --background --factory-startup --python-exit-code 1 --python "$project/art/bake/bake.py" -- "$raw" "$@"
    "$python_bin" "$project/tools/pack_sprites.py" "$@"
    "$blender_bin" --background --factory-startup --python-exit-code 1 --python "$project/art/bake/facility_depth.py" -- "$@"
}

if [[ "${1:-}" == "--campaign" ]]; then
    bake campaign "$@"
elif (( $# == 0 )); then
    bake raw
    bake campaign --campaign
else
    bake raw "$@"
fi
