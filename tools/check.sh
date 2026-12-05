#!/bin/bash
# Compile every script and scene inside the project (autoloads loaded). Exit 1 on any error.
# Uses $GODOT_BIN when set, otherwise tools/find_godot.sh finds the editor.
cd "$(dirname "$0")/.." || exit 2
godot_bin="${GODOT_BIN:-$(tools/find_godot.sh)}" || exit 1
limit=()
to=$(command -v gtimeout || command -v timeout)   # GNU timeout: "gtimeout" on macOS (coreutils)
[[ -n "$to" ]] && limit=("$to" 120)
out=$(${limit[@]+"${limit[@]}"} "$godot_bin" --headless res://tests/compile.tscn 2>&1)
echo "$out" | grep -E "SCRIPT ERROR|Parse Error|Compile Error|^FAIL|COMPILE|at: GDScript|ERROR" | grep -v "Failed to compile depended" | head -40
echo "$out" | grep -q "COMPILE OK"
