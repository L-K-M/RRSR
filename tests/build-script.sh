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
  get-state) echo device ;;
  install) touch "$ADB_INSTALLED" ;;
  shell) exit "${FAIL_LAUNCH:-0}" ;;
esac
MOCK
cp "$tmp/bin/adb" "$tmp/sdk/platform-tools/adb"
chmod +x "$tmp/sdk/platform-tools/adb" "$tmp/bin/godot" "$tmp/custom-godot" "$tmp/bin/adb"
export PATH="$tmp/bin:$PATH" ADB_INSTALLED="$tmp/installed" ANDROID_HOME="$tmp/sdk"
cd "$tmp/project"
selected=$(GODOT_BIN="$tmp/custom-godot" tools/find_godot.sh)
[[ "$selected" == "$tmp/custom-godot" ]] || { echo 'explicit GODOT_BIN ignored' >&2; exit 1; }
if FAIL_IMPORT=1 scripts/build.sh --install android --no-reveal >/dev/null 2>&1; then echo 'failed validation reported success' >&2; exit 1; fi
[[ ! -e "$ADB_INSTALLED" ]] || { echo 'installed after validation failed' >&2; exit 1; }
if FAIL_LAUNCH=1 scripts/build.sh --skip-validation --install android --no-reveal >/dev/null 2>&1; then echo 'failed launch reported success' >&2; exit 1; fi
[[ -e "$ADB_INSTALLED" ]] || { echo 'install was not attempted' >&2; exit 1; }
echo 'build script tests passed'
