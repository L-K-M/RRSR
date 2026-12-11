#!/bin/bash
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/project/scripts" "$tmp/project/tools" "$tmp/bin" "$tmp/sdk/platform-tools"
cp "$root/scripts/build.sh" "$tmp/project/scripts/"
cp "$root/tools/find_godot.sh" "$tmp/project/tools/"
printf 'config/version="1"\n' > "$tmp/project/project.godot"
cat > "$tmp/bin/godot" <<'MOCK'
#!/bin/bash
if [[ "${1:-}" == --version ]]; then echo 4.7.2; exit; fi
if [[ "${1:-}" == --headless && "${2:-}" == --import && "${FAIL_IMPORT:-}" == 1 ]]; then exit 1; fi
if [[ "${2:-}" == --export-debug ]]; then touch "$4"; fi
MOCK
cat > "$tmp/custom-godot" <<'MOCK'
#!/bin/bash
if [[ "${1:-}" == --version ]]; then echo 4.6.0; fi
MOCK
cat > "$tmp/bin/adb" <<'MOCK'
#!/bin/bash
case "$1" in
  devices) printf 'List of devices attached\n%s\n' "$ADB_DEVICES" ;;
  -s) case "$3" in
        install) if [[ "${FAIL_INSTALL:-}" == 1 ]]; then
                   echo 'adb: failed to install /path/rrsr-debug.apk: Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE]' >&2; exit 1
                 fi
                 touch "$ADB_INSTALLED"; printf '%s\n' "$2" > "$ADB_TARGET" ;;
        shell) exit "${FAIL_LAUNCH:-0}" ;;
      esac ;;
esac
MOCK
cp "$tmp/bin/adb" "$tmp/sdk/platform-tools/adb"
chmod +x "$tmp/sdk/platform-tools/adb" "$tmp/bin/godot" "$tmp/custom-godot" "$tmp/bin/adb"
one_device='emulator-5554          device product:sdk_gphone64_arm64 model:Pixel_7_API_33 device:emu64xa transport_id:1'
two_devices="$one_device
RFCN30ZXXXX           device product:o1sxeea model:SM_G991B device:o1s transport_id:2"
unauthorized='RFCN30ZXXXX           unauthorized product:o1sxeea model:SM_G991B device:o1s transport_id:2'
export PATH="$tmp/bin:$PATH" ADB_INSTALLED="$tmp/installed" ADB_TARGET="$tmp/target" ANDROID_HOME="$tmp/sdk"
export ADB_DEVICES="$one_device"
unset ANDROID_SERIAL
cd "$tmp/project"
selected=$(GODOT_BIN="$tmp/custom-godot" tools/find_godot.sh)
[[ "$selected" == "$tmp/custom-godot" ]] || { echo 'explicit GODOT_BIN ignored' >&2; exit 1; }
if FAIL_IMPORT=1 scripts/build.sh --install android --no-reveal >/dev/null 2>&1; then echo 'failed validation reported success' >&2; exit 1; fi
[[ ! -e "$ADB_INSTALLED" ]] || { echo 'installed after validation failed' >&2; exit 1; }
if FAIL_LAUNCH=1 scripts/build.sh --skip-validation --install android --no-reveal >/dev/null 2>&1; then echo 'failed launch reported success' >&2; exit 1; fi
[[ -e "$ADB_INSTALLED" ]] || { echo 'install was not attempted' >&2; exit 1; }
[[ "$(cat "$ADB_TARGET")" == emulator-5554 ]] || { echo 'the only device was not the install target' >&2; exit 1; }

# A refused install says how to keep the player's data and never tells them to uninstall.
if output=$(FAIL_INSTALL=1 scripts/build.sh --skip-validation --install android --no-reveal 2>&1); then
  echo 'a failed install reported success' >&2; exit 1
fi
[[ "$output" == *'INSTALL_FAILED_UPDATE_INCOMPATIBLE means the RRSR on the device was signed with another key.'* ]] \
  || { echo 'the signature mismatch was not explained' >&2; exit 1; }
[[ "$output" == *'without losing its data'* ]] || { echo 'the data-preserving procedure was not named' >&2; exit 1; }
[[ "$output" != *'uninstall ch.lkmc.rrsr'* ]] || { echo 'the script still tells the player to uninstall' >&2; exit 1; }

# Several ready devices are named, and nothing is installed until one is chosen.
rm -f "$ADB_INSTALLED" "$ADB_TARGET"
if output=$(ADB_DEVICES="$two_devices" scripts/build.sh --skip-validation --install android --no-reveal 2>&1); then
  echo 'several devices reported success' >&2; exit 1
fi
[[ ! -e "$ADB_INSTALLED" ]] || { echo 'installed without a chosen device' >&2; exit 1; }
[[ "$output" == *'more than one device or emulator is attached'* ]] || { echo 'several devices were not reported' >&2; exit 1; }
[[ "$output" == *'RFCN30ZXXXX'* ]] || { echo 'the second device was not listed' >&2; exit 1; }
[[ "$output" == *'ANDROID_SERIAL=emulator-5554 scripts/build.sh --install'* ]] || { echo 'no rerun command was suggested' >&2; exit 1; }

# ANDROID_SERIAL chooses one of them; an unknown one is refused with the listing.
ANDROID_SERIAL=RFCN30ZXXXX ADB_DEVICES="$two_devices" scripts/build.sh --skip-validation --install android --no-reveal >/dev/null 2>&1 \
  || { echo 'ANDROID_SERIAL did not pick a device' >&2; exit 1; }
[[ "$(cat "$ADB_TARGET")" == RFCN30ZXXXX ]] || { echo 'ANDROID_SERIAL was not the install target' >&2; exit 1; }
rm -f "$ADB_INSTALLED" "$ADB_TARGET"
if output=$(ANDROID_SERIAL=missing-serial ADB_DEVICES="$two_devices" scripts/build.sh --skip-validation --install android --no-reveal 2>&1); then
  echo 'an unknown ANDROID_SERIAL reported success' >&2; exit 1
fi
[[ ! -e "$ADB_INSTALLED" ]] || { echo 'installed to an unknown ANDROID_SERIAL' >&2; exit 1; }
[[ "$output" == *'ANDROID_SERIAL=missing-serial is not an attached, authorized device or emulator.'* ]] || { echo 'the unknown serial was not reported' >&2; exit 1; }
[[ "$output" == *'emulator-5554'* ]] || { echo 'the attached devices were not listed' >&2; exit 1; }

# A device that is attached but not ready is listed with its state.
if output=$(ADB_DEVICES="$unauthorized" scripts/build.sh --skip-validation --install android --no-reveal 2>&1); then
  echo 'an unauthorized device reported success' >&2; exit 1
fi
[[ ! -e "$ADB_INSTALLED" ]] || { echo 'installed to an unauthorized device' >&2; exit 1; }
[[ "$output" == *'no ready Android device'* ]] || { echo 'the missing ready device was not reported' >&2; exit 1; }
[[ "$output" == *'unauthorized product:o1sxeea'* ]] || { echo 'the unauthorized device was not listed' >&2; exit 1; }
echo 'build script tests passed'
