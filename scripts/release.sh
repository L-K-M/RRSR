#!/usr/bin/env bash
# Cuts an RRSR release: bumps project.godot and export_presets.cfg, commits,
# tags "v<version>", and with --push pushes branch + tag. The tag triggers the
# release job in .github/workflows/ci.yml, which exports and publishes the
# platform artifacts. Requires lkm-release 1.2.0 or newer.
#
# Usage: scripts/release.sh [X.Y.Z] [--push]
# Shared engine: https://github.com/L-K-M/release-tool (this stub only sets config).
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

export RELEASE_APP_NAME="RRSR"
export RELEASE_KIND="godot"
export RELEASE_CI_NOTE="CI will now export the platform builds and publish them on the GitHub Release."
export RELEASE_INVOKED_AS="scripts/release.sh"

BIN="${LKM_RELEASE_BIN:-lkm-release}"
command -v "$BIN" >/dev/null 2>&1 || {
  echo "error: lkm-release not found — clone https://github.com/L-K-M/release-tool and run ./install.sh" >&2
  exit 1
}
exec "$BIN" "$@"
