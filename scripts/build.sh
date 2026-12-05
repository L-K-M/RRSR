#!/usr/bin/env bash
# Validate RRSR and optionally export/package platform builds. Without target
# names the default run imports assets, compiles every script and scene, and
# runs the unit tests. Naming a platform implies --export for that platform.
#
# Usage: scripts/build.sh [--check] [--sim] [--export] [--install] [--no-reveal]
#        [--skip-validation] [macos] [linux] [linux-arm64] [windows] [android]
#
# --export with no target names exports every platform. --install builds the
# macOS app, replaces /Applications/RRSR.app, and reopens it only when it was
# already running. Set RRSR_PACKAGE_VERSION to override the version string used
# in packaged artifact names (CI uses the tag or commit sha).
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

usage() {
  awk 'NR==1 && /^#!/ {next} /^#/ {sub(/^# ?/,""); print; next} {exit}' "$SELF"
  exit "${1:-0}"
}

CHECK=false
SIM=false
EXPORT=false
INSTALL=false
NO_REVEAL=false
SKIP_VALIDATION=false
TARGETS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage 0 ;;
    --check) CHECK=true; shift ;;
    --sim) SIM=true; shift ;;
    --export) EXPORT=true; shift ;;
    --install) INSTALL=true; shift ;;
    --no-reveal) NO_REVEAL=true; shift ;;
    --skip-validation) SKIP_VALIDATION=true; shift ;;
    macos|linux|linux-arm64|windows|android)
      TARGETS+=("$1"); EXPORT=true; shift ;;
    *) echo "error: unknown argument: $1" >&2; usage 1 ;;
  esac
done

have_target() {
  local wanted="$1" target
  for target in ${TARGETS[@]+"${TARGETS[@]}"}; do
    [[ "$target" == "$wanted" ]] && return 0
  done
  return 1
}

if $INSTALL && ! have_target macos; then
  TARGETS+=(macos)
fi
if $INSTALL; then
  EXPORT=true
fi
if $EXPORT && [[ ${#TARGETS[@]} -eq 0 ]]; then
  TARGETS=(macos linux linux-arm64 windows android)
fi

if $CHECK; then
  echo "RRSR build"
  echo "  validation: $([[ "$SKIP_VALIDATION" == true ]] && echo skipped || echo import + compile check + unit tests)"
  echo "  sim:        $SIM"
  echo "  export:     $EXPORT ${TARGETS[*]+(${TARGETS[*]})}"
  echo "  install:    $INSTALL"
  echo "  commands:   godot --headless --import; tools/check.sh; godot --headless res://tests/unit.tscn"
  exit 0
fi

FAILED=0
run() {
  echo "==> $*"
  "$@"
  local status=$?
  if [[ $status -ne 0 ]]; then
    echo "!! failed ($status): $*" >&2
    FAILED=1
  fi
  return 0
}

if [[ "$SKIP_VALIDATION" != true ]]; then
  run godot --headless --import
  run tools/check.sh
  run godot --headless res://tests/unit.tscn
fi
if $SIM; then
  run godot --headless --fixed-fps 60 res://tests/sim.tscn
fi

export_one() {
  local target="$1"
  mkdir -p build/macos build/linux build/linux-arm64 build/windows build/android
  case "$target" in
    macos)
      rm -f build/macos/RRSR.zip
      run godot --headless --export-release "macOS" build/macos/RRSR.zip ;;
    linux)
      rm -f build/linux/rrsr.x86_64
      run godot --headless --export-release "Linux" build/linux/rrsr.x86_64 ;;
    linux-arm64)
      rm -f build/linux-arm64/rrsr.arm64
      run godot --headless --export-release "Linux arm64" build/linux-arm64/rrsr.arm64 ;;
    windows)
      rm -f build/windows/RRSR.exe
      run godot --headless --export-release "Windows" build/windows/RRSR.exe ;;
    android)
      rm -f build/android/rrsr-debug.apk
      run godot --headless --export-debug "Android" build/android/rrsr-debug.apk ;;
  esac
}

if $EXPORT; then
  for target in ${TARGETS[@]+"${TARGETS[@]}"}; do
    export_one "$target"
  done
fi

package_zip() {
  local directory="$1" file="$2" output="$3"
  mkdir -p dist
  rm -f "dist/$output"
  if (cd "$directory" && zip -q "../../dist/$output" "$file"); then
    echo "-- staged dist/$output"
    STAGED=$((STAGED + 1))
    return 0
  fi
  echo "!! failed to package $file" >&2
  FAILED=1
  return 0
}

STAGED=0
stage_copy() {
  local source="$1" output="$2"
  mkdir -p dist
  rm -f "dist/$output"
  if cp "$source" "dist/$output"; then
    echo "-- staged dist/$output"
    STAGED=$((STAGED + 1))
  else
    echo "!! failed to stage $source" >&2
    FAILED=1
  fi
}

if $EXPORT; then
  VERSION=$(sed -nE 's/^config\/version="([^"]*)".*$/\1/p' project.godot | head -n 1)
  PACKAGE_VERSION="${RRSR_PACKAGE_VERSION:-$VERSION}"
  if have_target macos && [[ -f build/macos/RRSR.zip ]]; then
    stage_copy build/macos/RRSR.zip "RRSR-$PACKAGE_VERSION-macos-universal.zip"
  fi
  if have_target linux && [[ -f build/linux/rrsr.x86_64 ]]; then
    package_zip build/linux rrsr.x86_64 "RRSR-$PACKAGE_VERSION-linux-x86_64.zip"
  fi
  if have_target linux-arm64 && [[ -f build/linux-arm64/rrsr.arm64 ]]; then
    package_zip build/linux-arm64 rrsr.arm64 "RRSR-$PACKAGE_VERSION-linux-arm64.zip"
  fi
  if have_target windows && [[ -f build/windows/RRSR.exe ]]; then
    package_zip build/windows RRSR.exe "RRSR-$PACKAGE_VERSION-windows-x86_64.zip"
  fi
  if have_target android && [[ -f build/android/rrsr-debug.apk ]]; then
    stage_copy build/android/rrsr-debug.apk "RRSR-$PACKAGE_VERSION-android-arm64-debug.apk"
  fi

  if [[ $STAGED -gt 0 ]]; then
    if command -v sha256sum >/dev/null 2>&1; then
      (cd dist && sha256sum RRSR-* > SHA256SUMS.txt) || FAILED=1
    else
      (cd dist && shasum -a 256 RRSR-* > SHA256SUMS.txt) || FAILED=1
    fi
  fi
fi

if $INSTALL; then
  if [[ "$(uname -s)" != Darwin ]]; then
    echo "!! --install is only supported on macOS" >&2
    FAILED=1
  elif [[ -f build/macos/RRSR.zip ]]; then
    INSTALL_TMP=$(mktemp -d "${TMPDIR:-/tmp}/rrsr-install.XXXXXX")
    if unzip -q -o build/macos/RRSR.zip -d "$INSTALL_TMP"; then
      WAS_RUNNING=false
      if pgrep -f 'RRSR.app/Contents/MacOS/RRSR' >/dev/null 2>&1; then
        WAS_RUNNING=true
        osascript -e 'tell application id "ch.lkmc.rrsr" to quit' >/dev/null 2>&1 || true
        sleep 1
      fi
      rm -rf "/Applications/RRSR.app"
      if ditto "$INSTALL_TMP/RRSR.app" "/Applications/RRSR.app"; then
        echo "-- installed /Applications/RRSR.app"
        if $WAS_RUNNING; then
          open "/Applications/RRSR.app"
        fi
      else
        echo "!! failed to install /Applications/RRSR.app" >&2
        FAILED=1
      fi
    else
      echo "!! failed to extract build/macos/RRSR.zip" >&2
      FAILED=1
    fi
    rm -rf "$INSTALL_TMP"
  else
    echo "!! build/macos/RRSR.zip is missing" >&2
    FAILED=1
  fi
fi

echo
if [[ $FAILED -eq 0 ]]; then
  echo "Summary: succeeded"
  if [[ $STAGED -gt 0 && "$(uname -s)" == Darwin && "$NO_REVEAL" != true ]]; then
    open dist
  fi
else
  echo "Summary: failed" >&2
fi
exit "$FAILED"
