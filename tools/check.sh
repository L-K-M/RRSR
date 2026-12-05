#!/bin/bash
# Compile every script and scene inside the project (autoloads loaded). Exit 1 on any error.
cd "$(dirname "$0")/.." || exit 2
to=$(command -v gtimeout || command -v timeout)   # GNU timeout: "gtimeout" on macOS (coreutils)
out=$($to 120 godot --headless res://tests/compile.tscn 2>&1)
echo "$out" | grep -E "SCRIPT ERROR|Parse Error|Compile Error|^FAIL|COMPILE|at: GDScript|ERROR" | grep -v "Failed to compile depended" | head -40
echo "$out" | grep -q "COMPILE OK"
