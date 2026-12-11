#!/usr/bin/env bash
# Validate RRSR and optionally export/package platform builds. Without target
# names the default run imports assets, compiles every script and scene, and
# runs the unit tests. Naming a platform implies --export for that platform.
#
# Usage: scripts/build.sh [--check] [--sim] [--export] [--install] [--no-reveal]
#        [--skip-validation] [macos] [linux] [linux-arm64] [windows] [android]
#
# --export with no target names exports every platform. --install builds and
# installs the named targets that can be installed:
#   macos    replaces /Applications/RRSR.app and reopens it only when it was
#            already running
#   android  adb install -r of the debug APK on the one ready device, then
#            starts the game; several attached devices are listed and
#            ANDROID_SERIAL picks one
# --install without targets means macos, plus android when ANDROID_SERIAL is set.
#
# Godot comes from $GODOT_BIN, then PATH, then /Applications/Godot*.app (see
# tools/find_godot.sh). adb comes from $ANDROID_HOME, the SDK in Godot's editor
# settings, ~/Library/Android/sdk, then PATH. Set RRSR_PACKAGE_VERSION to
# override the version string used in packaged artifact names (CI uses the tag
# or commit sha).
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

if $INSTALL && [[ ${#TARGETS[@]} -eq 0 ]]; then
  TARGETS=(macos)
  [[ -n "${ANDROID_SERIAL:-}" ]] && TARGETS+=(android)
fi
if $INSTALL; then
  EXPORT=true
fi
if $INSTALL && ! have_target macos && ! have_target android; then
  echo "error: --install supports only the macos and android targets" >&2
  exit 1
fi
if $EXPORT && [[ ${#TARGETS[@]} -eq 0 ]]; then
  TARGETS=(macos linux linux-arm64 windows android)
fi

GODOT="$(tools/find_godot.sh)" || GODOT=""

find_adb() {
  local sdk settings candidate
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}"; do
    [[ -n "$sdk" && -x "$sdk/platform-tools/adb" ]] && { echo "$sdk/platform-tools/adb"; return 0; }
  done
  for settings in "$HOME/Library/Application Support/Godot"/editor_settings-4*.tres \
    "${XDG_CONFIG_HOME:-$HOME/.config}/godot"/editor_settings-4*.tres; do
    [[ -f "$settings" ]] || continue
    sdk="$(sed -nE 's|^export/android/android_sdk_path = "(.*)"$|\1|p' "$settings" | head -n 1)"
    [[ -n "$sdk" && -x "$sdk/platform-tools/adb" ]] && { echo "$sdk/platform-tools/adb"; return 0; }
  done
  for candidate in "$HOME/Library/Android/sdk/platform-tools/adb" "$HOME/Android/Sdk/platform-tools/adb"; do
    [[ -x "$candidate" ]] && { echo "$candidate"; return 0; }
  done
  command -v adb 2>/dev/null
}

if $CHECK; then
  echo "RRSR build"
  echo "  godot:      ${GODOT:-not found}"
  echo "  validation: $([[ "$SKIP_VALIDATION" == true ]] && echo skipped || echo import + compile check + unit tests)"
  echo "  sim:        $SIM"
  echo "  export:     $EXPORT ${TARGETS[*]+(${TARGETS[*]})}"
  echo "  install:    $INSTALL"
  if $INSTALL && have_target android; then
    echo "  adb:        $(find_adb || echo 'not found')${ANDROID_SERIAL:+ (ANDROID_SERIAL=$ANDROID_SERIAL)}"
  fi
  echo "  commands:   godot --headless --import; tools/check.sh; godot --headless res://tests/unit.tscn"
  exit 0
fi

if [[ -z "$GODOT" ]]; then
  echo
  echo "Summary: failed (Godot not found)" >&2
  exit 1
fi
export GODOT_BIN="$GODOT"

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
  run "$GODOT" --headless --import
  run tools/check.sh
  run "$GODOT" --headless res://tests/unit.tscn
fi
if $SIM; then
  run "$GODOT" --headless --fixed-fps 60 res://tests/sim.tscn
fi

export_one() {
  local target="$1"
  mkdir -p build/macos build/linux build/linux-arm64 build/windows build/android
  case "$target" in
    macos)
      rm -f build/macos/RRSR.zip
      run "$GODOT" --headless --export-release "macOS" build/macos/RRSR.zip ;;
    linux)
      rm -f build/linux/rrsr.x86_64
      run "$GODOT" --headless --export-release "Linux" build/linux/rrsr.x86_64 ;;
    linux-arm64)
      rm -f build/linux-arm64/rrsr.arm64
      run "$GODOT" --headless --export-release "Linux arm64" build/linux-arm64/rrsr.arm64 ;;
    windows)
      rm -f build/windows/RRSR.exe
      run "$GODOT" --headless --export-release "Windows" build/windows/RRSR.exe ;;
    android)
      rm -f build/android/rrsr-debug.apk
      run "$GODOT" --headless --export-debug "Android" build/android/rrsr-debug.apk ;;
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

install_macos() {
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
}

# Prints adb's device listing under a heading, so a failed choice names the
# devices instead of leaving the reader to run adb by hand.
report_devices() {
  local listing=$1 heading=$2
  [[ -n "$listing" ]] || return 0
  echo "$heading" >&2
  printf '%s\n' "$listing" | sed 's/^/   /' >&2
}

install_android() {
  local apk=build/android/rrsr-debug.apk adb listing ready_serials ready_count serial
  if [[ ! -f "$apk" ]]; then
    echo "!! $apk is missing" >&2
    FAILED=1
    return
  fi
  if ! adb="$(find_adb)" || [[ -z "$adb" ]]; then
    echo "!! adb not found: install the Android SDK platform-tools or set ANDROID_HOME" >&2
    FAILED=1
    return
  fi
  # Enumerate devices ourselves: adb get-state only reports that there are
  # several, without naming them.
  if ! listing="$("$adb" devices -l | sed -e '1d' -e '/^[[:space:]]*$/d')"; then
    echo "!! $adb devices failed; the attached devices are unknown" >&2
    FAILED=1
    return
  fi
  ready_serials="$(printf '%s\n' "$listing" | awk '$2 == "device" { print $1 }')"
  ready_count="$(printf '%s\n' "$ready_serials" | awk 'NF { n++ } END { print n + 0 }')"

  if [[ -n "${ANDROID_SERIAL:-}" ]]; then
    if ! printf '%s\n' "$ready_serials" | grep -qxF -- "$ANDROID_SERIAL"; then
      echo "!! ANDROID_SERIAL=$ANDROID_SERIAL is not an attached, authorized device or emulator." >&2
      report_devices "$listing" 'adb devices -l reports:'
      FAILED=1
      return
    fi
    serial="$ANDROID_SERIAL"
  elif [[ "$ready_count" -eq 0 ]]; then
    echo "!! no ready Android device; connect one and allow USB debugging." >&2
    report_devices "$listing" 'Attached but not ready:'
    FAILED=1
    return
  elif [[ "$ready_count" -gt 1 ]]; then
    echo "!! more than one device or emulator is attached:" >&2
    report_devices "$listing" 'adb devices -l reports:'
    echo "   Set ANDROID_SERIAL to choose one, for example:" >&2
    echo "   ANDROID_SERIAL=$(printf '%s\n' "$ready_serials" | awk 'NR == 1') scripts/build.sh --install" >&2
    FAILED=1
    return
  else
    serial="$ready_serials"
  fi

  echo "==> $adb -s $serial install -r $apk"
  if ! "$adb" -s "$serial" install -r "$apk"; then
    echo "!! adb install failed." >&2
    echo "   INSTALL_FAILED_UPDATE_INCOMPATIBLE means the RRSR on the device was signed with another key." >&2
    echo "   Do not uninstall it to get past that: the garage and the settings go with it." >&2
    echo "   Save the app's data first (run-as ch.lkmc.rrsr ... tar), then install the new APK and put" >&2
    echo "   the data back. The steps are in ANDROID_PHONE_INSTALL.md, under" >&2
    echo "   'Replacing an app signed with another key, without losing its data'." >&2
    FAILED=1
    return
  fi
  echo "-- installed ch.lkmc.rrsr on $serial"
  if ! "$adb" -s "$serial" shell monkey -p ch.lkmc.rrsr -c android.intent.category.LAUNCHER 1; then
    echo "!! failed to start ch.lkmc.rrsr on Android" >&2
    FAILED=1
  fi
}

if $INSTALL; then
  if [[ $FAILED -ne 0 ]]; then
    echo "!! skipping installation because a previous step failed" >&2
  else
    have_target macos && install_macos
    have_target android && install_android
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
