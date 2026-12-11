#!/bin/bash
# Run the unit tests in N shards at once (default: the CPU count, at most 8) and report them as one run:
# every shard's output in turn, then "UNIT DONE failures=<total>". Exits 1 if any test failed or a shard
# stopped without reporting, 2 on a bad argument. Uses $GODOT_BIN when set, else tools/find_godot.sh.
#   tests/unit.sh [N]
cd "$(dirname "$0")/.." || exit 2
godot_bin="${GODOT_BIN:-$(tools/find_godot.sh)}" || exit 1
cpus=$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)
shards="${1:-$(( cpus < 8 ? cpus : 8 ))}"
if ! [[ "$shards" =~ ^[1-9][0-9]*$ ]]; then
  echo "usage: tests/unit.sh [shards]" >&2
  exit 2
fi
logs=$(mktemp -d "${TMPDIR:-/tmp}/rrsr-unit.XXXXXX") || exit 2
trap 'rm -rf "$logs"' EXIT

pids=()
for ((k = 0; k < shards; k++)); do
  "$godot_bin" --headless res://tests/unit.tscn -- "--shard=$k/$shards" > "$logs/$k.log" 2>&1 &
  pids+=("$!")
done

status=0
total=0
for ((k = 0; k < shards; k++)); do
  wait "${pids[$k]}" || status=1
  cat "$logs/$k.log"
  done_line=$(grep -E '^UNIT DONE failures=[0-9]+$' "$logs/$k.log" | tail -n 1)
  if [[ -z "$done_line" ]]; then
    echo "FAIL shard $k/$shards stopped without reporting UNIT DONE"
    total=$(( total + 1 ))   # a shard that crashed counts against the total, so no summary reads clean
    continue
  fi
  total=$(( total + ${done_line##*=} ))
done
echo "UNIT DONE failures=$total (shards=$shards)"
(( status == 0 && total == 0 ))
