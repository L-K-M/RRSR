#!/usr/bin/env bash
# Print the path of the Godot editor to use, or exit 1 with a hint on stderr.
# Order: $GODOT_BIN, `godot` on PATH, then the usual macOS app locations.
# A 4.7.x editor is preferred, because the export templates must match it.
want="4.7."

candidates=()
[[ -n "${GODOT_BIN:-}" ]] && candidates+=("$GODOT_BIN")
path_godot="$(command -v godot 2>/dev/null || true)"
[[ -n "$path_godot" ]] && candidates+=("$path_godot")
shopt -s nullglob
for app in /Applications/Godot*.app "$HOME"/Applications/Godot*.app \
  "$HOME/Library/Application Support/Steam/steamapps/common/Godot Engine"/Godot*.app; do
  [[ -x "$app/Contents/MacOS/Godot" ]] && candidates+=("$app/Contents/MacOS/Godot")
done
shopt -u nullglob

if [[ -n "${GODOT_BIN:-}" && ! -x "$GODOT_BIN" ]]; then
  echo "error: GODOT_BIN=$GODOT_BIN is not an executable" >&2
  exit 1
fi

if [[ -n "${GODOT_BIN:-}" ]]; then
  echo "$GODOT_BIN"
  exit 0
fi

first=""
for bin in ${candidates[@]+"${candidates[@]}"}; do
  [[ -x "$bin" ]] || continue
  version="$("$bin" --version 2>/dev/null | tail -n 1)"
  [[ -z "$first" ]] && first="$bin" && first_version="$version"
  if [[ "$version" == "$want"* ]]; then
    echo "$bin"
    exit 0
  fi
done

if [[ -n "$first" ]]; then
  echo "warning: using Godot ${first_version:-of unknown version} at $first; RRSR expects 4.7.2" >&2
  echo "$first"
  exit 0
fi

echo "error: Godot 4.7.2 not found. Install it (brew install --cask godot, or put Godot.app in" >&2
echo "       /Applications), add 'godot' to PATH, or set GODOT_BIN to the editor binary," >&2
echo "       e.g. GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot" >&2
exit 1
