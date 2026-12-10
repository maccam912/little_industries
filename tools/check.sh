#!/usr/bin/env bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
godot_bin="${GODOT_BIN:-godot}"
"$godot_bin" --headless --path "$project" --editor --import
"$godot_bin" --headless --path "$project" --script res://tests/smoke.gd
