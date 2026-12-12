#!/usr/bin/env bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
godot_bin="${GODOT_BIN:-godot}"
run_log="$(mktemp)"
trap 'rm -f "$run_log"' EXIT
{
    "$godot_bin" --headless --path "$project" --editor --import &&
    "$godot_bin" --headless --path "$project" --script res://tests/sim_test.gd &&
    "$godot_bin" --headless --path "$project" --script res://tests/campaign_systems.gd &&
    "$godot_bin" --headless --path "$project" --script res://tests/traffic_tests.gd &&
    "$godot_bin" --headless --path "$project" --script res://tests/smoke.gd &&
    "$godot_bin" --headless --path "$project" --script res://tests/workshop_ui.gd &&
    "$godot_bin" --headless --path "$project" --script res://tests/campaign_ui.gd
} 2>&1 | tee "$run_log"
if grep -Eq '(SCRIPT ERROR:|Parse Error:|^ERROR:|^WARNING:)' "$run_log"; then
    exit 1
fi
