# RRSR: Radical Ramming Speed Racing — design

An original top-down 2D combat racer for one to four players on one screen, in the style of early-1990s
home-computer racers. It follows the classic loop of the genre (race a season, win prize money, arm and upgrade the
car between races, qualify to stay in), with new content, rules for four humans, and a camera that zooms to keep
everybody in view. No names, characters, tracks, graphics, sounds or music from any existing game.

## Loop

1. **Title → join.** Each player presses A/Start on a controller, a key on one of two keyboard layouts, or taps the
   screen (Android) to join. One to four humans; the field is filled with computer drivers up to eight cars.
2. **Pick a series** (Rookie, Pro or Ace; each a run of circuits with higher prizes, faster rivals and harder
   tracks), then **pick a car** from the garage, everyone at once in their own panel. The series caps the class.
3. **Race.** Standing start, four laps (setting). Weapons, damage, jumps, gates, trains, tunnels, surfaces.
4. **Results.** Prize money by finishing position, bonuses (fastest lap, most hits), repair bill.
   **Qualifying:** a human must finish in the top half. Missing it costs one of three licence points; at zero the
   player is out of the season (and can buy a new licence for money in the shop, once). The season ends when every
   human is out or the series is complete.
5. **Press room.** Sometimes a reporter, a sponsor or the race steward stops a player with a question and three
   answers; the answer earns a bonus or a fine. Original characters and writing; questions react to what happened
   (wrecks caused, wins, last place).
6. **Shop.** All humans shop at the same time, each in their own panel with their own controller: repair, ammunition,
   parts, another car from the garage (trade-in value for the old one). Then the next circuit.
7. **Season standings** after each race; a podium at the end of the series.

## Cars and handling

- Arcade physics with a fixed 60 Hz step: throttle, brake/reverse, speed-dependent steering, lateral grip that
  depends on the surface (asphalt, dirt, grass, snow, ice, shallow water, oil).
- **108 cars** (`src/data/cars.gd`): 27 original body styles (hatchback, saloon, pickup, van, muscle car, buggy,
  rally car, wedge, prototype, open wheeler, monster truck, limousine, microcar, banger, streamliner and more),
  four models each, in five classes D, C, B, A, S. Stats come from the class (base speed, acceleration, grip,
  armour, price band), the body (multipliers, steering, weight, off-road) and a small fixed per-model variation.
  Weight shares collision impulses and damage (the lighter car is pushed further and hurt more); off-road
  ability reduces the slowdown and grip loss on dirt, grass, sand, snow and shallow water (not on ice or oil).
  Each model has a livery (stripes, bands, chequers, a roundel) over the body; the driver's colour paints the
  rest.
- **Garage:** the collection, shared by everyone on the device and saved between sessions. 20 cars to start;
  each player on the podium of a season race wins a locked car (one a computer driver they beat was racing,
  else one of the series' classes), and the series champion wins a prize car from the class above (Rookie B,
  Pro A, Ace S). Computer drivers race cars of the series' classes, locked ones included. Quick races win
  nothing; their rivals are matched to the best car the players picked.
- Parts in three tiers: engine (top speed), gearbox/turbo (acceleration), tyres (grip), armour (damage taken).
- Damage 0–100 %. Heavy damage costs top speed. At 100 % the car is wrecked, sits out three seconds and comes back
  on the road behind where it died.

## Weapons and items

Front rockets (straight), rear mines, homing rockets (shop), oil slicks, turbo boosts, ram plates (permanent, more
damage dealt by collisions). Each car starts a season with a few rockets and mines; the rest is bought.

## Tracks

Data files: a closed centre line (control points), road width, verge width, base ground (grass, sand, snow, concrete),
surface patches, features (ramps and gaps, gates that open and close, level crossings with trains, tunnels, bridges,
boost pads),
decoration rules. The builder generates road mesh, kerbs, walls, collision, the AI racing line, lap checkpoints and
the surface lookup from that file, so a track editor can come later without changing the game.

The centre line may cross itself. The builder finds each crossing, opens the walls and kerbs of both roads there,
paints a yellow box and puts a warning lamp on each approach that flashes when cars are coming on the other road.
Cars follow their own stretch of road through a crossing; a car that turns onto the other road follows that one,
and the switch adds no race distance.

A bridge feature (`{"type": "bridge", "at": …, "len": …}`) raises a stretch of road to level 1. Where it passes over
another part of the track the roads do not meet: cars on the bridge collide only with its rails and with each other,
cars below drive under the deck (which hides them), and rockets, mines, blasts and oil stay on their own level.
A boost pad (`{"type": "boost", "at": …, "lat": …}`) is a short strip on one line of the road, usually the inside of
a corner or the run-up to a jump; driving over it gives 0.9 s of boost. Bolder computer drivers take its line.
See docs/TRACK_DESIGN.md for why tracks are built this way and what comes next.

## Four players and the camera

- One shared screen. The camera frames the bounding box of all human cars plus look-ahead and padding, smooths
  position and zoom, and stays between a closest and a farthest zoom.
- If the humans spread out past the farthest zoom, the camera keeps the leading group; a player off screen sees an
  arrow at the edge and is put back on the road near the pack after three seconds (no position gain).
- Option: split screen (two halves, or four quarters) for players who prefer it.
- Controllers: any number Godot sees (SDL on desktop, Android's own input on Android), hot-plug, a "press to join"
  screen, per-player device. Two keyboard layouts on desktop. On Android phones, on-screen touch controls for one
  player (steer, gas, brake, fire front, fire rear), hidden when a controller is in use.

## Look

- Low internal resolution (640×360, width grows with wider screens), integer-friendly upscale, chunky pixels.
- 16-bit pixel art: limited palettes per theme, 1-pixel dark outlines on sprites, light from the top-left,
  top-down orthographic view. Cars are drawn once facing up and rotated in the low-resolution view.
- Art comes from Codex image generation, then a script cuts out, scales down and quantises it to the palette so
  every sprite has the same pixel size. Prompts never name an existing game; they describe our own designs.
- Sound effects from CC0 sources; music from public-domain or CC-BY tracker modules (credited), or none.

## Platforms

Godot 4.7 (GDScript). Exports: macOS (universal), Linux (x86_64, arm64), Windows (x86_64), Android (arm64,
landscape, controllers and touch). Local builds from this Mac; GitHub Actions CI tests every change and builds
every platform (see PLAN.md).

## Out of scope for now

Online play, achievements, a track editor (data format is ready for one), consoles.
