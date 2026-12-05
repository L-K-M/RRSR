# RRSR: plan and status

**RRSR: Radical Ramming Speed Racing** is an original top-down combat racer for one to four players on one shared,
zooming screen. It is inspired by the gameplay loop of early-1990s home-computer racers, but nothing in it comes
from an existing game: no names, characters, tracks, graphics, sounds or music. Keep it that way. DESIGN.md is the
specification, README.md covers controls and builds, and this file tracks the work.

## Status (2026-12-05)

Done and verified:

- **Game:** season mode (join → series → race → results/qualifying with licence points → standings → press room →
  simultaneous shop → next race → podium) and quick race.
  - Three series with three tracks (greenfield, red_mesa, frostbite): ramps and water gaps, a timed gate, train
    crossings, sand, ice and dirt.
  - Computer drivers, rockets, homing missiles, mines and oil. Up to four humans on keyboards (two layouts),
    gamepads or touch.
  - A shared camera that zooms to fit everyone; laggards off screen for 3 s respawn next to the pack.
  - Auto-pause when a joined controller disconnects. Android Back acts as back/pause, never quit.
- **Names and ids:**
  - The project name is the short **RRSR**, used for the macOS app, files, the save folder and the Android launcher;
    a colon is not allowed in Windows folder names.
  - The full name (`Game.TITLE`) is the window title, the title screen and the Windows product name.
  - Bundle and package id: `ch.lkmc.rrsr`, version 0.1.0.
- **Art and sound:**
  - Art was generated with Codex image generation from original descriptions (`art/raw/*/prompts.json`) and processed
    by `tools/process_art.py` with `tools/art_manifest.json`.
  - SFX and music are CC0 (Juhani Junkala). The font is Departure Mono (OFL). Sources and checksums are in each
    `CREDITS.md` / `FONTS.txt`.
  - The code and art are under the Unlicense.
- **Tests (all pass):**
  - `tools/check.sh`: compile check, prints "COMPILE OK".
  - `godot --headless --fixed-fps 60 res://tests/sim.tscn`: two-lap all-computer race on every track, ends with
    "SIM DONE failures=0".
  - `godot --fixed-fps 60 res://tests/flow.tscn -- /tmp/flow`: a full season through the real menus, with screenshots.
  - `tests/shot.tscn` takes race screenshots.
- **CI (`.github/workflows/ci.yml`, GitHub Actions on Linux):**
  - Every push to main and every pull request: import, compile check, sim, and the flow test under xvfb
    (its screenshots are the `flow-screenshots` artifact).
  - Then exports for macOS, Windows, Linux x86_64/arm64 and a debug Android APK (throwaway CI debug keystore),
    uploaded as the `builds` artifact with SHA256SUMS.
  - A `v*` tag publishes the same files as a GitHub release.
  - `.github/actions/setup-godot` installs Godot 4.7.2, checks it against the release's SHA512-SUMS.txt, and
    caches the editor and the export templates the presets need.
- **Builds (local, from this Mac):** `build/macos/RRSR.zip` (universal, ad-hoc signed; runs), `build/linux/rrsr.x86_64`,
  `build/linux-arm64/rrsr.arm64`, `build/windows/RRSR.exe` and `build/android/rrsr-debug.apk`. The APK runs on the
  Android emulator with touch and a virtual gamepad.

## Next steps

1. **Code review findings.** At hand-off, three read-only reviews by helper models (GLM-5.3) were running on the first
   commit. They cover the race simulation, the game flow and economy, and input/HUD/platforms. Their reports land in
   `../supercars2-research/jobs/cr-review-{race,flow,input}.out`, with briefs `cr-review-*.md` and the runner
   `../supercars2-research/scripts/job.sh`.
   - Read each report, verify every finding against the code yourself (helpers can be wrong), and fix the real ones.
     Add a test where a test can show the bug.
   - If a report is missing or empty, rerun that brief with the runner.
2. **App icon.** `icon.svg` is a placeholder. Make an original icon in the game's art style (Codex image generation
   like the other art) and set the export icons: macOS, Windows ICO, Android launcher and adaptive
   foreground/background.
3. **Android release signing (owner's decision).** Release exports need a keystore. Generate one, keep a copy offline,
   and pass it to CI through secrets (`keystore/release*` in the Android preset, or Godot's
   `GODOT_ANDROID_KEYSTORE_RELEASE_*` environment variables). For Google Play, export an AAB (Gradle build).
4. **macOS signing (owner's decision).** Developer ID signing and notarisation (team 293A48LC7B per the machine
   notes). Until then the zip is ad-hoc signed and needs right-click → Open.
5. **Real hardware.** Test gamepads on macOS, Windows and Linux desktop, run the Windows and Linux builds on real
   machines, and play a four-player game on a real Android tablet with controllers.
6. **More game (from DESIGN.md, after the above):**
   - more tracks per series (track JSON in `src/data/tracks/`);
   - balancing of prices, prizes and computer difficulty;
   - more press-room questions;
   - an optional split screen.

   A track editor, online play and achievements are out of scope for now (DESIGN.md).

## Working notes

- Godot 4.7.2 (`godot` on PATH). Run `godot --headless --import` after adding assets.
- Exports: see README "Running and building" (`godot --headless --export-release "<preset>" <path>`; Android uses
  `--export-debug` until a keystore exists).
- Android emulator on this Mac:
  - AVD `cr-api36`: `$ANDROID_HOME/emulator/emulator -avd cr-api36 -no-window -no-audio -no-boot-anim
    -no-snapshot-save &`. `tools/adb.sh` wraps adb for emulator-5554.
  - Launch with `am start -n ch.lkmc.rrsr/com.godot.game.GodotAppLauncher`.
  - Touch via `adb shell input tap/swipe`. Gamepad via `tools/android/vpad.c`: build it with NDK clang, push it to
    `/data/local/tmp/vpad` and run it after `adb root`. Its stdin commands are `btn <code> <0|1>`,
    `abs <code> <value>` and `wait <ms>`.
- Art pipeline: generate with `codex exec -c daybreak=false` (images in `$CODEX_HOME/generated_images`), keep the raw
  files and prompts in `art/raw/<batch>/`, then run `tools/.venv/bin/python tools/process_art.py`. The venv has Pillow
  and numpy and is ignored by git.
