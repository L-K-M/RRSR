# RRSR: plan and status

**RRSR: Radical Ramming Speed Racing** is an original top-down combat racer for one to eight players on one shared,
zooming screen. It is inspired by the gameplay loop of early-1990s home-computer racers, but nothing in it comes
from an existing game: no names, characters, tracks, graphics, sounds or music. Keep it that way. DESIGN.md is the
specification, README.md covers controls and builds, and this file tracks the work.

## One-off cars (2026-12-11)

100 one-off vehicles join the 108 everyday cars, one model each: tanks, monster trucks, a cat bus, karts, a hot
dog car, buses and work machines, dragsters, animals, food, furniture and original cars in the spirit of famous
screen cars. Their menu sprites are in `art/raw/cars3` to `cars12`; their race bodies are built from parts in
`src/race/car_shapes.gd`. None is a starter: they are won like the other locked cars, and computer drivers race
them. The garage grid scrolls.

## Track redesign (2026-12-09)

All 18 circuits now have individually shaped corner sequences, width changes and supply lines. Frostbite
doubles back through three snow-covered straights, Ember Abyss coils inside its rim, and Cloud Palace
has a narrow diagonal link between two open ends. Side ramps and half-road gates give racers a choice
of lines. The original creek jump, at-grade crossings and flyover remain course landmarks.

## Current work (2026-12-06)

- Up to eight local humans can join one race; menus, HUD, shop, grid and colours support the larger field.
- Four cups of four distinct races replace the three qualifying series. Every racer remains in the cup through
  all four rounds. Quick Race exposes all 16 tracks in pages.
- Tracks now have smooth width profiles used by the road, walls, surfaces, hazards and AI. The new worlds use
  original code-drawn scenery; some have crosswinds, longer jumps, oversized props or miniature scenery.
- Drifting with a charged boost. The car hops into the slide, holds speed and can widen or tighten its arc.
  Three spark tiers show how long the boost on release will last. Computer drivers in the later three cups
  drift too. Controller and touch feel still need hands-on verification.
- Loose surfaces now raise dense batched dust clouds with surface colours, landing and impact bursts, wreck
  debris and smoke, an 800-particle cap per layer, and regression tests for replay determinism.
- Cars can leave the road into a runoff before the walls, at a speed penalty. Ten tracks have one or two unpaved
  sections: across the whole road, or only on the inside line of a bend.
- Scenery stands up in perspective (walls, tree crowns, landmarks, a sky that drifts under the cloud roads) and
  clusters near the track, about 1.4 times as dense, with grandstands and tyre stacks.
- Tracks may cross themselves at road level: both roads stay open, warning lamps flash for cross traffic, and
  cars keep to their own road. Bridges raise a stretch of road over the track, with their own collision level.
  Scissor Junction (a lopsided figure of eight) and Pretzel Flyover (a knot with a flyover and two crossings) are
  quick-race circuits; Quick Race now has 18. Every track has two boost pads on its riskier lines.
  docs/TRACK_DESIGN.md has the research behind the track features.
- Making the world look organic and physically plausible (2026-12-07), at the same resolution and palettes, in
  focused steps. Done: where surfaces meet (edges, ruts, carried dirt, ragged patches), tyre marks, where scenery
  stands (groves, outcrops, hamlets), the creek a gap jumps, new scenery for each world (36 sprites: paddocks and
  marshal posts, barns and cabins, reeds, rocks and plants of each world's own kind), the sea along Beach Bay's
  beach and Sunset Harbor's quay, walls and kerbs by world (kerbs through the bends only, painted edge lines, ten
  new walls with shadows), and each world's landmarks as scenery (33 sprites seen from above in place of the
  shapes drawn in code, standing where there is room in view of the road, those in the sky on clouds). Then
  (2026-12-08) the ground: eleven new grounds that each world's damp hollows and dry rises grow, along water, under
  trees and round what stands on the land, and 215 small things lying where they would, from flowers and
  molehills to shells, embers, crumbs and moon craters; walls that stand up in perspective, as tall as they
  would be; the road's wear: mended patches and sealed cracks, rubber and oil, puddles, ice and stones on dirt and
  snow, and ruts where cars have run wide; and life on the land and in the sky: herds, small animals, ants,
  insects and birds, which move and run from the cars; and people at the track: spectators who cheer the cars past,
  marshals, photographers, the teams in the paddock and flags in the wind. DESIGN.md (Look) states the rule.
- The 2026-12-05 notes below are historical and describe the earlier three-track build.

## Status (2026-12-05)

Done and verified:

- **Game:** season mode (join → series → race → results/qualifying with licence points → standings → press room →
  simultaneous shop → next race → podium) and quick race.
  - Three series with three tracks (greenfield, red_mesa, frostbite): ramps and water gaps, a timed gate, train
    crossings, sand, ice and dirt.
  - 108 original cars (27 body styles × 4 models, classes D–S) with speed, acceleration, handling, armour, weight
    and off-road stats; a garage collection (20 to start, more won on the podium of season races, a prize car
    for the series champion) saved in `user://garage.cfg`; a car pick before each season or quick race; the
    shop sells any garage car with a trade-in; GARAGE on the title screen.
  - Computer drivers, rockets, homing missiles, mines and oil. Up to eight humans on keyboards (two layouts),
    gamepads or touch.
  - A shared camera that zooms to fit everyone; laggards off screen for 3 s blow up at the edge and respawn behind
    the pack.
  - Quick Race rule sets: Classic, Stock, Mayhem and Knockout (players only; the last car on screen wins each
    round).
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
  - The 24 new car bodies came from the same pipeline (`art/raw/cars1`, `art/raw/cars2`); liveries are painted
    over them in code (`Art.car`).
  - The app icon (a red hatchback drifting on a kerbed corner) was generated the same way (`art/raw/icon/`) and is
    built by `tools/make_icons.py` into `assets/icon/`: the project and macOS icon, a Windows ICO (embedded with the
    product name and version: the Windows preset now has `modify_resources` on), and the Android launcher icon with
    adaptive foreground, background and monochrome layers.
  - The title logo (chrome "RRSR" over a chequered stripe, with the full name underneath) was generated the same way
    (`art/raw/logo/`, with two unused alternatives, `logo_b` and `logo_c`), processed to `assets/ui/logo.png` and drawn on
    the title screen; `tools/make_splash.py` puts it on the boot splash.
  - The code and art are under the Unlicense.
- **Tests (all pass):**
  - `tools/check.sh`: compile check, prints "COMPILE OK".
  - `godot --headless res://tests/unit.tscn`: regression tests for game rules, race, input, HUD, the car roster and the garage (one per bug
    fixed from the code reviews), ends with "UNIT DONE failures=0".
  - `godot --headless --fixed-fps 60 res://tests/sim.tscn`: two-lap all-computer race on every track, ends with
    "SIM DONE failures=0".
  - `godot --fixed-fps 60 res://tests/flow.tscn -- /tmp/flow`: a full season through the real menus (garage, car
    pick, new-car screens included), with screenshots. Unit and flow tests use their own garage files.
  - `tests/shot.tscn` takes race screenshots.
- **Code review (2026-12-05):** three helper reviews (race simulation; game flow and economy; input, HUD and
  platforms) were verified against the code and every real finding was fixed, each with a unit test:
  - race: catch-up teleport no longer times skipped laps (fake fastest laps), never moves a car backwards and waits
    for a spot clear of the gap, gates and trains; oil can't bridge the water gap; cars in the air don't block cars
    on the ground; rockets stop at closed gates and trains;
  - flow: the press-room cache is per season and interviews only drivers who raced; the licence buy-back is
    reachable for a lone player and limited to once per season; fastest-lap and most-hits bonuses are paid; a pad
    that reconnects with a new id takes over for the lost one; desktop clicks don't join a touch player; options
    wrap so touch can lower values; wrong-typed settings are ignored;
  - input: touch positions were transformed twice (the right-hand buttons were unreachable on scaled screens);
    the pause menu works for everyone when a pad is lost, takes taps, and silences engines; the Android Back
    gesture no longer sells in the shop; a pad lost in the countdown pauses; grid places show before the start.
- **CI (`.github/workflows/ci.yml`, GitHub Actions on Linux):**
  - Every push to main and every pull request: import, compile check, unit tests, sim, and the flow test under xvfb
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

1. **Android release signing (owner's decision).** Release exports need a keystore. Generate one, keep a copy offline,
   and pass it to CI through secrets (`keystore/release*` in the Android preset, or Godot's
   `GODOT_ANDROID_KEYSTORE_RELEASE_*` environment variables). For Google Play, export an AAB (Gradle build).
2. **macOS signing (owner's decision).** Developer ID signing and notarisation (team 293A48LC7B per the machine
   notes). Until then the zip is ad-hoc signed and needs right-click → Open.
3. **Real hardware.** Test gamepads on macOS, Windows and Linux desktop, run the Windows and Linux builds on real
   machines, and play a four-player game on a real Android tablet with controllers. Check the touch buttons on a
   phone: the double coordinate transform that made them unreachable is fixed and unit-tested, but not yet played.
4. **More game (from DESIGN.md, after the above):**
   - track features from docs/TRACK_DESIGN.md, in order: shortcuts and split routes with a price, pickups on
     risky lines;
   - more tracks (track JSON in `src/data/tracks/`, in a cup in `Catalog.SERIES` or in
     `Catalog.QUICK_RACE_TRACKS`);
   - balancing of prices, prizes and computer difficulty, now also across 208 cars (the stat tables in
     `src/data/cars.gd`) and the pace of unlocking;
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
- Car review sheet: `godot --path . res://tests/cars_sheet.tscn -- <out.png> [colour] [zoom] [body...]` draws each
  body's menu sprite beside its race model heading four ways (it renders, so it needs a window).
- Art pipeline: generate with `codex exec -c daybreak=false` (images in `$CODEX_HOME/generated_images`), keep the raw
  files and prompts in `art/raw/<batch>/`, then run `tools/.venv/bin/python tools/process_art.py` (and
  `tools/make_splash.py` after a logo change). The venv has Pillow
  and numpy and is ignored by git.
