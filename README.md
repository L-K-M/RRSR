# RRSR: Radical Ramming Speed Racing

> [!IMPORTANT]
> LLM disclosure: This codebase was written with substantial help from large language models: AI coding agents working from the [`AGENTS.md`](AGENTS.md) brief in this repo.

<p align="center"><img src="art/raw/logo/logo_a.png" alt="RRSR: Radical Ramming Speed Racing" width="640"></p>

**Latest release:** v<!-- version -->0.1.0<!-- /version --> · [Download](https://github.com/L-K-M/RRSR/releases/latest)

An original top-down combat racer for one to eight players on one screen, in the style of early-1990s
home-computer racers: race four cups of four circuits, score points, and buy weapons, parts and faster cars
between races. Built with Godot 4.7 (GDScript) for macOS, Linux, Windows and
Android. See [DESIGN.md](DESIGN.md).

## Playing

- **Join:** each player presses A/Start on a controller, SPACE (WASD keys) or ENTER (arrow keys), or taps the
  screen on a phone or tablet. Up to eight players; computer drivers fill the field, with at least one
  computer car in every race.
- **Standing start:** Keep off the gas through the red lights, then accelerate as they turn green for a quicker launch. With touch auto gas, hold BRAKE and release it on green. Holding gas early gives an ordinary start.
- **Controllers:** the classic kart layout. Left stick or D-pad steers, A accelerates, B brakes/reverses,
  RB drifts, LB uses the item (boost, seeker rocket or oil), X fires a rocket, Y drops a mine (or oil), and
  Start pauses. Each action has one button; the triggers do nothing in a race.
- **Keyboard 1:** W/S gas and brake, A/D steer, SPACE fire, C mine, V item, left SHIFT drift, ESC pause.
- **Keyboard 2:** arrow keys, L fire, K mine, J item, right SHIFT drift, P pause.
- **Drifting:** hold drift while steering at speed to slide through a bend. Sparks turn yellow, orange, then
  blue-white the longer you hold the slide; let go for a short boost. Braking or hitting a wall hard loses it.
- **Touch:** slide the left thumb sideways to steer, buttons on the right for FIRE, MINE, ITEM, DRIFT and BRAKE; the car
  accelerates by itself (OPTIONS > TOUCH AUTO GAS). Android's Back gesture pauses.
- **Pause:** a labeled controller diagram and the active keyboard or touch controls appear alongside the pause menu.
- **Cups:** Horizon, Mythic, Wild Scale and Hyperspace each contain four different races. Every player races all
  four rounds; the most points wins. Level points go to a count-back: most wins, then most second
  places and so on, then the better finish in the latest race both drivers raced. Quick Race lets you select any circuit and a rule set: Classic, Stock (no
  weapons), Mayhem (more ammo and ram plates) or Knockout (two or more players, no computer cars: fall off the
  screen and you are out of the round; the last player on screen wins it).
- **Tracks:** widths change around each lap. Loose dirt and sand encourage drifting; wind and low gravity change
  the handling on some circuits. Supply beacons grant a surprise item when collected.
- **Records:** each circuit keeps its fastest lap, saved on the device. A new record is called out in the race and
  on the results screen, and Quick Race shows the time to beat.
- **Cars:** 208 original cars in five classes (D to S), each with its own speed, acceleration, handling, armour,
  weight (heavier cars win shoving matches) and off-road ability. Twenty are in the garage at the start; finish
  in the top three of a season race to win another (often one a computer driver you beat was racing), and win
  the cup for a prize car. Everyone picks a car before the first race (cups allow classes D, C, B and A
  respectively); the shop sells any car in the garage, less a trade-in for the old one.
  GARAGE on the title screen shows the collection. It is saved per device in `user://garage.cfg`.
- **Wrong way:** a car that rolls against the road for more than a second shows WRONG WAY over the car and in its
  panel.
- **Camera:** one shared screen. It zooms out as the players spread, up to a limit; anyone left off screen for
  three seconds blows up at the edge and is put back on the road behind the pack, which can move them past
  computer cars.

## Running and building

Requires Godot 4.7.2 with export templates. `scripts/build.sh` runs the checks and builds; it finds Godot on
PATH, in `/Applications/Godot*.app`, or at `GODOT_BIN`. `scripts/build.sh --install` installs the macOS app;
`--install android` installs the debug APK on a phone with adb, and `--install` with `ANDROID_SERIAL` set does both.

```sh
godot --path .                                   # play from source
godot --headless --import                        # import assets (first run, CI)
tools/check.sh                                   # compile every script and scene
godot --headless res://tests/unit.tscn                        # rule and regression tests
tests/unit.sh                                                 # the same, in parallel shards (one per CPU)
godot --headless --fixed-fps 60 res://tests/sim.tscn          # all-computer race on every track
godot --fixed-fps 60 res://tests/flow.tscn -- /tmp/flow       # full season through the real menus, screenshots
godot --fixed-fps 60 res://tests/shot.tscn -- red_mesa 8 /tmp/shot 4,12   # screenshots of an 8-player race

godot --headless --export-release "macOS" build/macos/RRSR.zip       # universal, ad-hoc signed
godot --headless --export-release "Linux" build/linux/rrsr.x86_64
godot --headless --export-release "Linux arm64" build/linux-arm64/rrsr.arm64
godot --headless --export-release "Windows" build/windows/RRSR.exe
godot --headless --export-debug "Android" build/android/rrsr-debug.apk  # release needs a keystore
```

CI (`.github/workflows/ci.yml`) runs the compile check, the unit tests, the sim and the flow test on every push and pull
request, and exports every platform; the builds are the run's `builds` artifact. Pushing a `v*` tag publishes
them as a GitHub release.

Android export needs the Android SDK and a JDK set in Godot's editor settings. A release APK/AAB needs a
release keystore (not included). The macOS build is ad-hoc signed; downloaded copies need Developer ID signing
and notarisation, or right-click > Open.

## Art, sound and fonts

- **Art:** generated with Codex image generation from original descriptions (prompts kept next to the raw
  images in `art/raw/*/prompts.json`; no prompt names an existing game), then scaled and colour-reduced by
  `tools/process_art.py` using `tools/art_manifest.json`. Raw images are in `art/` (ignored by Godot). The app
  icons in `assets/icon/` come from `art/raw/icon/` through `tools/make_icons.py`. The clouds and stars under
  the roads in the sky are drawn in code.
- **Sound effects:** CC0, from Juhani Junkala's "The Essential Retro Video Game Sound Effects Collection"; see
  `assets/sfx/CREDITS.md`.
- **Music:** CC0, Juhani Junkala's "5 Chiptunes (Action)"; see `assets/music/CREDITS.md`.
- **Font:** Departure Mono 1.500 by Helena Zhang, SIL Open Font License 1.1; see `assets/fonts/`.

## Layout

- `src/core/` game state (`game.gd`), input devices (`devices.gd`), art loading, sound
- `src/race/` race, car physics, track builder, AI, weapons, camera, HUD, touch controls
- `src/ui/` title, join, series/circuit select, results, standings, press room, shop, podium, options
- `src/data/` catalogue (prices, cars, parts, prizes) and track files
- `tests/` unit tests, headless race simulation, full-season flow, screenshot tool, compile check

## License

The game's code and art are released into the public domain under the [Unlicense](LICENSE). The sound
effects and music are CC0 as well; the font keeps its own SIL Open Font License (see above).
