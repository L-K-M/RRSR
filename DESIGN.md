# RRSR: Radical Ramming Speed Racing — design

An original top-down 2D combat racer for one to eight players on one screen, in the style of early-1990s
home-computer racers. It follows the classic loop of the genre (race a cup, win prize money, arm and upgrade the
car between races), with new content, rules for eight humans, and a camera that zooms to keep
everybody in view. No names, characters, tracks, graphics, sounds or music from any existing game.

## Loop

1. **Title → join.** Each player presses A/Start on a controller, a key on one of two keyboard layouts, or taps the
   screen (Android) to join. One to eight humans; computer drivers fill the field up to nine cars, and every
   race keeps at least one computer car.
2. **Pick a cup** (Horizon, Mythic, Wild Scale or Hyperspace; four distinct races each), then **pick a car** from
   the garage, everyone at once in their own panel. The cup caps the class.
3. **Race.** Standing start, four laps (setting). Weapons, damage, jumps, gates, trains, tunnels, surfaces.
4. **Results.** Prize money by finishing position and bonuses for fastest lap and most hits. Every racer continues
   through all four rounds; the accumulated points decide the cup. Level points go to a count-back: most wins, then most
   second places and so on, then the better finish in the latest race both drivers raced. A player's best lap that beats the circuit's
   record (kept on the device, one per circuit whatever the car) is announced as the new lap record.
5. **Press room.** Sometimes a reporter, a sponsor or the race steward stops a player with a question and three
   answers; the answer earns a bonus or a fine. Original characters and writing; questions react to what happened
   (wrecks caused, wins, last place).
6. **Shop.** All humans shop at the same time, each in their own panel with their own controller: repair, ammunition,
   parts, another car from the garage (trade-in value for the old one). Then the next circuit.
7. **Cup standings** after each race; a podium after the fourth round.

## Cars and handling

- Arcade physics with a fixed 60 Hz step: throttle, brake/reverse, speed-dependent steering, lateral grip that
  depends on the surface (asphalt, dirt, grass, snow, ice, shallow water, oil). At racing speed ordinary
  steering takes a wider line. Slow down for a tight bend or drift to keep more speed through it.
- A player who picks up the throttle in the first 0.30 s of green gets a rolling advantage of 23% of the
  car's top speed. Holding gas through the countdown starts normally. Touch auto gas uses a brake release.
- Drifting: hold the drift control and steer into a bend at speed. The car hops into a slide and points its
  nose inward as it carries speed around the bend. Ease off the steering for a sweeping arc, steer into
  the slide to tighten it, or countersteer to widen it. The slide keeps its direction until you let go.
  Blue, orange and violet sparks show the three charge tiers. Charging is faster with inward steering and
  slower on loose ground. Release for a boost of 0.45, 0.85 or 1.3 s (up to 20% over top speed). Braking,
  slowing down, a hard wall hit or a wreck cancels the drift. After a cancellation, release and press again
  to start another. Computer drivers in the later cups also drift.
- **208 cars** (`src/data/cars.gd`): 27 everyday body styles (hatchback, saloon, pickup, van, muscle car, buggy,
  rally car, wedge, prototype, open wheeler, monster truck, limousine, microcar, banger, streamliner and more),
  four models each, and 100 one-off vehicles with a body of their own: tanks, monster trucks with animal heads,
  buses, work machines, karts, dragsters and rocket cars, cars shaped like animals, food and furniture, and
  original cars in the spirit of famous film and TV cars. All are in five classes D, C, B, A, S. Stats come from the class (base speed, acceleration, grip,
  armour, price band), the body (multipliers, steering, weight, off-road) and a small fixed per-model variation.
  Weight shares collision impulses and damage (the lighter car is pushed further and hurt more); off-road
  ability reduces the slowdown and grip loss on dirt, grass, sand, snow and shallow water (not on ice or oil).
  Dirt and sand favor drifting over a large speed penalty, especially for off-road cars; pavement restores grip.
  Each model has a livery (stripes, bands, chequers, a roundel) over the body; the driver's colour paints the
  rest. A one-off body takes only the liveries that suit its shape.
- **Garage:** the collection, shared by everyone on the device and saved between sessions. 20 cars to start;
  each player on the podium of a season race wins a locked car (one a computer driver they beat was racing,
  else one of the cup's classes), and the cup champion wins a prize car (B, A, S and S respectively).
  Computer drivers race cars of the cup's classes, locked ones included. Quick races win
  nothing; their rivals are matched to the best car the players picked.
- Parts in three tiers: engine (top speed), gearbox/turbo (acceleration), tyres (grip), armour (damage taken).
- Damage 0–100 %. Heavy damage costs top speed. At 100 % the car is wrecked, sits out three seconds and comes back
  on the road behind where it died.

## Weapons and items

Front rockets (straight), rear mines, homing rockets (shop), oil slicks, turbo boosts, ram plates (permanent, more
damage dealt by collisions). Each car starts a season with a few rockets and mines; the rest is bought or found
in the supply beacons on the circuit.

Wreck a rival within three seconds of hitting them to earn 1.15 seconds of turbo. On a jump, touch down
inside the road at speed with the car moving along the course to earn a shorter boost. Both rewards work
without an extra button. They extend an active boost only if their duration is longer.

Quick Race offers four rule sets on every circuit. Classic uses the usual combat and supply rules.
Stock takes weapons out of the loadouts and gives every dock a turbo charge. Contact still counts.
Mayhem gives everyone the same larger ammo stock and ram plates, and its supply docks recharge
after four seconds. The selected rules carry through car selection and race restarts. Cups use Classic.

Knockout is a contest between two or more players, with no computer cars, the Classic loadout and
supplies, and a camera that zooms out less far (0.75 instead of 0.5). A player who falls off the
screen is knocked out of the round: their car blows up at the edge and stays out until the round ends.
The last player on the screen wins the round. Then every car lines up at a standstill in two columns,
with the winner in front, where they were or on the nearest clear stretch behind, and the next round
starts two seconds later. Shots and mines from the last round are cleared. Each player keeps their
progress through the line-up. The first player to cover the configured race distance and cross the
finish line wins the final round, and the race ends 2.5 seconds later. Most rounds won wins the race.
Finishing order, then progress by distance, breaks ties. The panels count rounds instead of lap times, and the
results list rounds won in place of the best lap.

## Tracks

Data files: a closed centre line (control points), a smoothly varying width profile, verge width, base ground (grass, sand, snow, concrete),
surface patches and unpaved sections, features (ramps and gaps, gates that open and close, level crossings with trains, tunnels, bridges, boost pads),
decoration rules. The builder generates road mesh, kerbs, walls, collision, the AI racing line, lap checkpoints and
the surface lookup from that file, so a track editor can come later without changing the game.
Each circuit has a `hills` list in world coordinates. Each entry gives the centre (x, y), the two
horizontal radii, and the rise in world pixels. Overlapping hills form ridges. They carry the road,
its shortcuts and the surrounding land through the same grade. A climb costs speed, a descent
adds speed, and the tyres lose grip as a fast car comes over a rounded summit. At sufficient speed
the wheels leave the surface until the road meets them again.
Cars can leave the road: beyond the verge the walls stand back to leave a runoff where there is room, slow going
for every car and less so for off-road cars. The walls close in around gaps, gates and level crossings, keep clear
of other parts of the track, and stay at the verge on the roads in the sky. Unpaved sections run across the road
and its runoff out to the walls; one-sided ones bring dirt or sand onto the inside line of a bend, with a ragged
edge, so the short way round is also the slippery one.
The centre line may cross itself. The builder finds each crossing, opens the walls and kerbs of both roads there,
paints a yellow box and puts a warning lamp on each approach that flashes when cars are coming on the other road.
Around a crossing the walls hug the verge, so its corners close up. Cars follow their own stretch of road through
a crossing; a car that turns onto the other road follows that one, and the switch adds no race distance. Scissor
Junction, a lopsided figure of eight, is raced in quick races.
A bridge feature (`{"type": "bridge", "at": …, "len": …}`) raises a stretch of road to level 1. Where it passes over
another part of the track the roads do not meet: cars on the bridge collide only with its rails and with each other,
cars below drive under the deck (which hides them), and rockets, mines, blasts, dust and oil stay on their own level;
a rocket fired on a bridge comes back to the ground past its end. Along a bridge the ground walls give way to its
rails, and around its ends they hug the verge. Pretzel Flyover, a three-lobed knot with a flyover and two crossings,
is raced in quick races.
A boost pad (`{"type": "boost", "at": …, "lat": …}`) is a short strip on one line of the road, usually the inside of
a corner or the run-up to a jump; driving over it gives 0.9 s of boost. Bolder computer drivers take its line.
Supply beacons occupy lines chosen for each course. Their icons show exactly what they grant and a fresh
payload appears when the dock recharges. A driver low on forward ammunition can peel out of the pack to
rearm. Some ramps cover one lane, leaving the other available for a grounded pass or a pickup.
A half-road boom can close one line through a corner while leaving the other open.
Every circuit has a second road between two forks. Short, narrow roads reward a clean entry and merge.
Loose surfaces change which cars can make up time, and some branches open and close on a timer.
An arrow marks the turnoff before the road splits. At a timed boom its face turns amber before closing
and shows a red cross while the boom is down. Wheel ruts, ice scrapes and flush reflectors show where the
service road leads. On several circuits the longer road offers supplies you pass up by taking the shortcut.
On roadside circuits, three, two and one stripe mark successive braking references before selected
sharp bends. Alpine Pass uses orange boards against the snow.
Lights on a spent supply dock fill as it recharges. On the three crosswind circuits, striped windsocks
on the rim turn and fill with the same gusts that push the cars.
Clockwork Works and Photon Skyway have sequences of tight alternating bends. On Moonbase Circuit,
Scissor Junction and Pretzel Flyover, a ramp jumps from one deck to another over an earlier stretch.
A car that falls through the opening lands on the lower road and loses the progress between the two.
docs/TRACK_DESIGN.md explains why tracks are built this way and what comes next.
Worlds include the beach, Alps, heaven, hell, fantasy, oversized and miniaturized scenery, and a neon skyway.
Some circuits add crosswinds or longer low-gravity jumps.
Wrecking Yard is a short Quick Race circuit with a half-road boom on the passing straight and a dirt
cut through the yard before the final corner.

### Courses built from their surroundings

Twelve circuits use scenery and changes of material to show the route. In the miniature worlds, cars run
directly across tile or wood. Crockery, toys and workshop objects shape the space available for passing, and
the kitchen ramp starts on a cutting board. On outdoor circuits, worn ground, snowbanks, rocks and vegetation
show where the trail goes. Solid course props use the same footprint for car and projectile collision.
The course edges widen and narrow with the banks. The layout leaves the racing line, branch entrances, rails,
and the starting grid clear for traffic. The remaining six circuits have marked roads.

## Eight players and the camera

- One shared screen. The camera frames the bounding box of all human cars plus look-ahead and padding, smooths
  position and zoom, and stays between a closest and a farthest zoom.
- The join screen shows eight slots in two rows of four. In a race the per-player panels use the four corners,
  with the extra four stacked inward so they never overlap.
- If the humans spread out past the farthest zoom, the camera keeps the leading group; a player off screen sees an
  arrow at the edge and, after three seconds, is put back on the road just behind the nearest player still on
  screen ahead of them. The arrow blows up at the edge as they go. This is deliberate help for weaker players,
  and it can move them past computer cars.
- Option: split screen (two halves, or four quarters) for players who prefer it.
- Controllers: any number Godot sees (SDL on desktop, Android's own input on Android), hot-plug, a "press to join"
  screen, per-player device. Two keyboard layouts on desktop. On Android phones, on-screen touch controls for one
  player (steer, gas, brake, fire front, fire rear, item, drift), hidden when a controller is in use. Pads use the
  classic kart layout with one button per action: hold A for gas and RB to drift, B brakes and LB uses the
  item; the triggers are unbound. The keyboard layouts use left or right SHIFT
  to drift. The pause screen shows the controller and the active keyboard and touch layouts.

## Look

- Low internal resolution (640×360, width grows with wider screens), integer-friendly upscale, chunky pixels.
- 16-bit pixel art: limited palettes per theme, 1-pixel dark outlines on sprites, light from the top-left.
  The race view tilts 32 degrees from overhead. Cars use flat-shaded low-poly bodies with their own
  silhouettes, driver colours and liveries, drawn at the same low resolution as the track: the everyday bodies
  from profiles, the one-offs from parts (blocks, domes, plates and wheels in `src/race/car_shapes.gd`). Cars rise above
  their ground shadows during jumps. Garage and shop cards use the overhead car art.
- Scenery has height, in perspective about the camera centre: buildings, stacks and trees are stacked, shaded
  slices, so their walls show and they lean away from the middle of the screen as the camera passes, over the
  cars behind them, and the sky under the roads in the clouds drifts behind them. Scenery stands where it would
  grow or be built, most of it close to the track. First each world's landmarks, where there is room in view of
  the road: crags and a chapel in the Alps, a keep, towers and a ruin at the castle, lava pools, volcanic vents
  and obsidian spires in hell, great trees, standing stones, fairy rings and a stump house in the enchanted wood,
  temples and fountains on clouds in the sky, gear trains, boilers and a fallen clock face in the clockwork, a
  lightning spire and weather stations in the storm, landing pads and beacons over the skyway, habitats and solar
  panels on the moon, windmills and a church in the miniature garden, and on the kitchen counter and in the toy
  box what lies about there, at their scale. Built ones stand along the nearest road, solar panels all face the
  sun, and the rest lie about upright, so the light drawn into them still falls from the top-left; crags, vents
  and spires stand in small groups. Then trees in groves edged with undergrowth, rocks in outcrops round a big
  rock, mostly of the world's own kind, houses, barns and cabins in hamlets along a lane, things that lie about
  the land (hay bales, logs, stumps, cogs) in small groups of one kind and a fallen tree or a water tank alone,
  drums and cones near the start, grandstands along the start with the teams' paddock behind them, marshal posts
  round the lap, tyre stacks outside sharp bends and reeds at the water's edge. Each world lists its own kinds of
  these, and rare things (a water tank, a landing craft) stand only once or twice. Nothing stands on a landmark,
  a railway or a wall.
- Loose surfaces throw up dense, expanding clouds from both rear wheels, coloured by surface and scaled by speed
  and sideways sliding. The clouds inherit the car's velocity, hang in the air for 1.5 to 3 seconds, and sit above
  the road but below the cars, so a pack on dirt leaves a wall of dust. Landing a jump on loose ground or hitting a
  wall hard bursts dust. Wrecks throw debris and smoke over the cars. Combat wrecks scatter crimson pixels
  along the car's path and leave a fading stain on the road. Effects stay chunky and quantised, draw in
  two batches (dust under the cars, explosions, smoke and debris over them) under a hard cap each, and use their
  own random stream so race replays stay identical.
- The world looks grown and used rather than placed: every edge and object has a physical cause. Where surfaces
  meet, the tarmac crumbles into the dirt and cars carry the dirt onto the road in their tyre tracks; verges and
  the edges of a dirt or snow road fray into the ground; patches have ragged outlines that the cars drive on as
  drawn. The same rule applies to tyre
  marks, water and its banks, where scenery stands, and walls and kerbs. The water a car jumps is a creek that
  runs on across the land, off the map or from a spring, with damp banks and plants along them. A seaside track's
  coast follows the outline of the land a beach's width beyond the walls, smoothed: wet sand, foam and pale
  shallows below parasols and loungers on a beach, or a stone quay with bollards, moored boats and a container
  yard behind it in a harbour, and boats out at sea. The beach and the harbour have no landmarks. Kerbs run
  through the bends of a paved road, in its world's colours, and a line is painted along its edges; a dirt or
  snow road has neither, and the neon worlds light their edges. Walls are what the world would build: stone at
  the castle, a hedge in the enchanted wood, a snow bank in the Alps, basalt in hell, a riveted girder in the
  clockwork, cloud in the sky, sandbags on the beach, a ranch fence in the desert, a picket fence in the garden
  and toy bricks on the table. Each stands up as the scenery does, as tall as it would be (a tyre wall a metre, a
  hedge two), and casts a shadow as long; a hedge, a snow bank and a cloud bank are thick and soft, and a car that
  runs into one sinks into it a little. Such dressing reuses each surface's own texture and tint, so the palettes
  and the pixel size stay as they are. The road shows the races run on it: asphalt is mended in darker patches,
  sealed with tar, where it breaks up in the braking zones and through the apexes of the sharpest bends, and
  cracks where it is oldest; concrete shows cracked, chipped and stained slabs; rubber worn off the tyres lies off the line on the outside of
  the bends, and oil under the grid and where cars brake hardest. A dirt road holds puddles in its wheel tracks
  and a snow road ice, with stones pushed to their edges, and where cars have run wide out of a sharp bend their
  ruts cross the verge into the runoff and come back, with turf torn up on grass.
- The ground rises into grassy hills, dunes and snow ridges. The slopes catch the same top-left light as the cars.
  The roadside follows the grade of the racing surface and its shortcuts. Where a world has more than one kind of
  ground, its damp hollows grow one and its dry rises another: lush and dry grass, a clay pan and wind-scoured
  gravel in the desert, dune grass behind a beach, drifted crust and scree in the snow, old lava and ash in hell,
  the dark plains in the moon's basins. The ground lies damper along a creek and in the shade of trees, and drier
  and worn round rocks, buildings and the paddock. The boundaries are ragged, and each pixel comes from one
  ground's own palette. On it lie the small
  things that would: wild flowers in clumps, molehills and worn patches, puddles in the hollows, long grass along
  the far side of the walls where no mower reaches, stones round the rocks, leaves, needles and mushrooms under
  the trees, shells and weed along a beach's strand line, ropes and chains along a quay, glowing cracks and embers
  round hell's lava, crumbs round the kitchen's bread board, toys round the toy box's castle, nuts, bolts and oil
  round a boiler, and craters of every size over the moon with boot prints round its base. They lie flat, under
  the road, the water and the scenery.
- The land is alive. Sheep and cows graze in herds on farmland, deer in the enchanted wood and goats in the Alps,
  with rabbits about, hens round the farms, lizards by the desert rocks and crabs at the water's edge; ants march
  in lines across the kitchen counter and the garden, wind-up mice and clockwork beetles scurry about, and
  butterflies, bees, flies and fairies flutter near the ground, over the lower scenery and round the taller. Each
  animal keeps to its own patch of land, off the road and out of the scenery, and runs from a car that comes close.
  Crows, gulls and bats cross the sky in flocks and vultures circle over the desert, drawn at their height so they
  lean as the scenery does and pass under what stands taller, their shadows on the ground below. Life moves on its
  own random stream, near the camera but for the birds in the sky, and touches nothing in the race.
- People come to watch where cars race on a real track. Spectators stand along the fence by the start and outside
  the sharpest bends, and cheer as a car comes past them. A marshal stands at each marshal post and waves the flag
  at the cars coming by, photographers wait at the bends, and mechanics and the teams go about the paddock. Flags
  fly with the wind: at the start chequered flags, a castle's banners, or on the tracks by the sea a windsock, and
  the teams' flags by their gazebos. Nobody comes where the cars are toys among giant things (the kitchen, the toy box, the clockwork
  and the giant garden), nor to the clouds, hell, the moon or the neon skyway.
- Art comes from Codex image generation, then a script cuts out, scales down and quantises it to the palette so
  every sprite has the same pixel size; small things come twelve to a sheet, an animal's frames down a column of
  one. Prompts never name an existing game; they describe our own designs.
- Sound effects from CC0 sources; music from public-domain or CC-BY tracker modules (credited), or none.

## Platforms

Godot 4.7 (GDScript). Exports: macOS (universal), Linux (x86_64, arm64), Windows (x86_64), Android (arm64,
landscape, controllers and touch). Local builds from this Mac; GitHub Actions CI tests every change and builds
every platform (see PLAN.md).

## Out of scope for now

Online play, achievements, a track editor (data format is ready for one), consoles.
