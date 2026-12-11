# Changelog

## Unreleased

- The shop tells touch players how to buy (tap a row, then tap it again) instead of listing
  keys and buttons, and says what each part level changes: TOP SPEED +6%, DAMAGE TAKEN -13%.
- Cup ties are settled by a count-back: most wins, then most second places and so on, then
  the better finish in the latest race both drivers raced. Before, level points kept the
  field's order, which put every player ahead of every computer driver. The standings screen
  says when a tie was broken.
- A car that rolls against the road for more than a second shows WRONG WAY over the car and in
  its panel. A spin, a reverse out of a wall and a shortcut driven forwards do not trigger it.
- Lap records: each circuit keeps its fastest lap, saved on the device. A new record is
  called out in the race and on the results screen, and the circuit screen shows the time
  to beat.
- Finishes and laps are timed to the moment a car crosses the line, not to the end of the
  sixtieth of a second it happens in: two cars that finish in the same step are placed in the
  order they crossed. The results table shows each race time and the gap to the winner, and a
  finish within five hundredths of the car before is called as a photo finish.
- Menu rows light up under the mouse pointer and show the pointing-hand cursor, so the menus
  respond before a click. The pointer never moves the keyboard or gamepad selection.
- A train hit now has its bump sound, pad rumble and camera jolt, like a hard wall hit. Before,
  only a train that wrecked a car was heard.
- The first red light of the countdown sounds its beep.
- Pausing a race stops re-rendering the world behind the pause menu. The course is still drawn
  every frame while the game runs.
- 100 new one-off cars, 208 in all: tanks, monster trucks, a cat bus,
  go-karts, a hot dog car, buses, fire engines and bulldozers, dragsters and
  rocket cars, cars shaped like animals, food and furniture, and original
  cars in the spirit of famous film and TV cars. Each has a race body of its
  own. Win them in season races; computer drivers race them too.
- The garage grid scrolls: the arrows keep the highlighted car in view, a tap
  above or below the grid pages it, and the mouse wheel scrolls it.
- Drifting with a charged boost: hold drift (RB, left or right SHIFT, or the DRIFT
  touch button) through a bend, watch the sparks heat up, and let go for a boost.
- Pads use the classic kart layout: hold A for gas and RB to drift, B brakes
  and LB uses items and boost. Each action has one button, so RT, LT and the
  right-stick press no longer drive the car. The pause menu shows the gamepad
  and active keyboard or touch controls.
- Low-poly race cars show their sides from a camera tilted 32 degrees from
  overhead.
- Hills, dunes and snowy slopes give the ground around natural circuits height.
- Dense dust: cars on dirt, sand, grass and snow throw up thick, light clouds
  that hang behind the pack; landings on loose ground, wall hits and wrecks
  burst dust, debris and smoke.
- Up to eight local players can join a race. Every field keeps at least
  one computer car, and the menus, shop, HUD and podium have compact
  layouts for five to eight players.
- Scenery has height: buildings show their walls, trees their crowns, and
  both lean away from the camera as it passes; landmarks lean too, and the
  sky under the cloud roads drifts behind them. Scenery is denser and closer
  to the track, with grandstands at the start and tyre stacks at sharp bends.
- Cars can leave the road: the walls stand back from the verge where there is
  room, and the runoff slows every car (off-road cars less). Ten tracks have
  new dirt or sand sections, some only on the inside line of a bend.
- Tracks may cross themselves: both roads stay open at the crossing, warning
  lamps flash when traffic is coming on the other road, and cars keep to their
  own road through it. New quick-race circuit: Scissor Junction, a lopsided
  figure of eight.
- Bridges: a raised stretch of road can pass over the track. Cars above and
  below do not collide, the deck hides the cars under it, and weapons, blasts,
  dust and oil stay on their level. New quick-race circuit: Pretzel Flyover, a
  three-lobed knot with a flyover and two crossings.
- Boost pads: every track has two, on the inside of tight corners, before
  jumps and gates, before a crossing and on the bridge. Driving over one gives
  a short boost, and bolder computer drivers take its line.
- docs/TRACK_DESIGN.md: research on what makes races and tracks fun, and the
  plan for track features.
- `scripts/build.sh` finds Godot outside PATH (`GODOT_BIN`, `/Applications/Godot*.app`)
  and `--install android` (or `--install` with `ANDROID_SERIAL` set) installs the
  debug APK on a phone with adb. When it cannot choose a device it names the
  attached ones: several ready devices or an unknown `ANDROID_SERIAL` are listed
  with their models, and the command to rerun with `ANDROID_SERIAL` is printed.

## 0.1.0

- Initial playable RRSR implementation with season racing, shops, weapons,
  press interviews and one-screen multiplayer for up to four players.
- 108 original cars in five classes, a persistent garage collection, trading
  and prize cars.
- Title logo, app icons, original pixel-art assets, tracker-style music,
  sound effects and a licensed pixel font.
- CI compile checks, unit tests, headless race simulation, menu-flow testing,
  multi-platform exports and tag-triggered GitHub releases.
