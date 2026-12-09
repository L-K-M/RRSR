# RRSR development backlog

Reviewed on 2026-12-09 at main revision `12e8676` with Godot 4.7.2 on macOS. The design target is a fast local arcade game for a solo driver or a couch of up to eight. The track should supply the spectacle, and the UI should tell each player where they are, what they can do, and what they are about to commit to. Keep the original circuits, pixel art, deliberately physical hazards and the short race-to-shop loop.

A third review pass on 2026-12-09 (same revision `12e8676`, full tree read plus local runs; its working notes were kept in `tmp.md` and are folded into this document) produced six patches, listed under Evidence. Where they overlap the DeepSeek pass's open PRs #55 (minimap) and #56 (lap timer), keep one implementation and close the other.

## Evidence

- Ran the game's two-keyboard Horizon cup walkthrough at 1280×720 and 1280×800. Both reached the podium. An absent output directory during the first run left the early 720p captures missing. The 800p run captured the full flow from title through podium. Inspected the title, join, car picker, garage, race, results, shop and podium. Captured eight-driver Greenfield Ring and Pretzel Flyover race frames at 1280×800.
- The eight-car pack is readable at the grid. Once it spreads, tiny colored tags can be hard to match to cars, and center-screen pickup notices compete with the racing line. The overpass still reads clearly at race zoom. The shop makes prices legible but its quick exit and trade actions depend heavily on the bottom key legend.
- The baseline compile, full unit suite and two-lap AI simulations across all 18 circuits passed. The flow and screenshots use autopilot for driving. Physical pads, handheld viewing distance, Android touch and VoiceOver were outside this run.
- A second full read by DeepSeek V4.1 Flash on 2026-12-09 covered the same revision and ran the compile check, the unit suite and all 18 circuit sims green. It added the four open patches below and the smaller findings folded into the sections that follow.
- The third pass (2026-12-09) read all of `src/`, the tests, the build/CI scripts and the design docs; ran `tools/check.sh` (COMPILE OK), `tests/unit.tscn` (125 tests, failures=0 after a fresh `--import` — earlier failures were only a stale local import cache), `tests/sim.tscn` (all 18 circuits finish) and `tests/flow.tscn` locally ([flow] DONE); screenshotted six circuits via `tests/shot.tscn` and every menu via the flow captures; and measured an 8-car Pretzel Flyover race with vsync off on the M4 Max: ~2-4 ms average frame, 250-470 fps, process time peaking ~8-16 ms when zoomed out, and one ~140 ms first frame while the track builds. No stutter on this machine; the per-frame script costs worth watching on phones are the life-layer redraws, the per-tick beacon redraw and the camera's per-frame array churn (see Performance).

Six implementation patches from the second Mac review are tracked separately: [shop touch boundaries](https://github.com/L-K-M/RRSR/pull/41), [circuit names outside redraws](https://github.com/L-K-M/RRSR/pull/42), [results column alignment](https://github.com/L-K-M/RRSR/pull/43), [fresh flow screenshots](https://github.com/L-K-M/RRSR/pull/46), [valid preference ranges](https://github.com/L-K-M/RRSR/pull/50) and [touch input during pause](https://github.com/L-K-M/RRSR/pull/51). Their combined tree passed the unit suite and the rendered two-keyboard cup flow. To reproduce the stale screenshot failure, run the flow with `--disable-render-loop` and compare the last results, standings and podium images.

Four more are open from the DeepSeek pass: [an optional minimap](https://github.com/L-K-M/RRSR/pull/55), [a live lap timer and best lap](https://github.com/L-K-M/RRSR/pull/56), [title menu and podium polish](https://github.com/L-K-M/RRSR/pull/57) and [an EFFECTS option](https://github.com/L-K-M/RRSR/pull/58). All four passed the compile check, the unit suite, the sim and the flow test.

Six patches from the third pass, all with CI (compile + unit + sim + flow, exports) green at writing; the GLM review workflow was startup-failing repo-wide, so no automated review comments exist on them: [volume sliders and persistent fullscreen in Options](https://github.com/L-K-M/RRSR/pull/53), [a minimap in the race HUD](https://github.com/L-K-M/RRSR/pull/54), [a HOW TO PLAY screen](https://github.com/L-K-M/RRSR/pull/59), [small menu fixes (1 LAP, garage card taps, podium-coloured places)](https://github.com/L-K-M/RRSR/pull/60), [race feel (last lap time in the HUD panels, camera shake, FINISHED banner)](https://github.com/L-K-M/RRSR/pull/61) and [no held/wreck-time button press firing on respawn](https://github.com/L-K-M/RRSR/pull/62). PR #54 covers the minimap that #55 also proposes, and #61 the per-panel lap time that #56 also proposes — merge one of each pair.

### Live race measurement on macOS

In fresh processes on an M4 Max at a 1280×800 window, the probe measured synchronous race setup, first `frame_post_draw`, and nine seconds of application frame intervals beginning four seconds after race setup began. Eight autopilot seats shared the camera.

| Circuit | Effects | Setup | First draw | Frame p50 | Frame p95 | Frame p99 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Greenfield Ring | On | 186 ms | 239 ms | 5.34 ms | 13.45 ms | 13.86 ms |
| Greenfield Ring | Off | 151 ms | 204 ms | 5.11 ms | 12.87 ms | 13.16 ms |
| Pretzel Flyover | On | 202 ms | 255 ms | 7.27 ms | 11.00 ms | 11.27 ms |
| Pretzel Flyover | Off | 200 ms | 243 ms | 6.29 ms | 12.98 ms | 13.21 ms |
| Countertop Dash | On | 104 ms | 143 ms | 6.83 ms | 13.46 ms | 13.82 ms |
| Countertop Dash | Off | 99 ms | 141 ms | 11.63 ms | 12.91 ms | 13.10 ms |

Each run recorded 1,081 intervals and none exceeded 25 ms. The effects toggle covered particles, tyre marks and scenery life. These are application frame intervals from one short run of each case with concurrent machine load. Repeat at a controlled refresh rate before drawing conclusions about display presentation or the effect of any one layer. The three sampled circuits reached a first draw roughly 0.14 to 0.26 seconds after starting race setup. Profile that transition before cutting scenery for sustained frame rate.

A separate 60-race-second Red Mesa sample on baseline `12e8676` used eight computer-driven human seats, one rival, seed 73513, GL Compatibility, dummy audio and a 1280×720 window. The M4 Max recorded 5,788 intervals between draw callbacks. Median was 8.56 ms, p95 13.31 ms and p99 13.89 ms. Ten exceeded 16.67 ms and six exceeded 33.33 ms. The largest callback gap was 8.28 s. Scene entry to first draw took 329 ms. Window visibility and OS scheduling were uncontrolled. Repeat in the foreground with separate physics, process and render traces to determine what happened during the long gap.

### Live race measurement on the Deck and a phone

A scratch benchmark scene (not in the repository) ran a rendered eight-car race on each circuit, with one seat on autopilot and touch controls on for Android. It warmed up for 4 s and then recorded 20 s of frame intervals at the default display and VSync settings. On the Steam Deck it ran full screen at 1280×800 in the foreground of the Steam session, with a 640×400 viewport and GL Compatibility on Mesa radeonsi. On the Huawei Mate XT it ran in the foreground with a 797×360 viewport on a 2232×1008 display, using OpenGL ES 3.2 Compatibility on the Maleoon 910.

| Device | Build | Circuit | Mean | p50 | p95 | p99 | FPS |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Steam Deck | `2ac1113` | Greenfield Ring | 11.11 ms | 11.06 ms | 14.83 ms | 15.45 ms | 90.0 |
| Steam Deck | `2ac1113` | Fae Woods | 11.24 ms | 11.12 ms | 15.60 ms | 17.02 ms | 89.0 |
| Steam Deck | `2ac1113` | Pretzel Flyover | 11.11 ms | 11.10 ms | 14.02 ms | 14.31 ms | 90.0 |
| Mate XT | `12e8676` | Greenfield Ring | 15.44 ms | 16.21 ms | 18.98 ms | 21.00 ms | 64.8 |
| Mate XT | `12e8676` | Fae Woods | 16.71 ms | 16.69 ms | 18.94 ms | 20.13 ms | 59.8 |
| Mate XT | `12e8676` | Pretzel Flyover | 16.71 ms | 16.71 ms | 19.14 ms | 20.25 ms | 59.9 |

The intervals are between process frames, not presented frames. The Deck averages about 90 fps on all three circuits, the rate of its 90 Hz display, while its p95 and p99 intervals reach 14 to 17 ms. An earlier Deck run on `12e8676` matched these figures within 0.5 ms at every percentile. The phone averages about 60 fps, with p99 intervals of 20 to 21 ms. The phone was not available to repeat the run on `2ac1113`. These runs cover only the full pack with effects on.

## Correctness and interaction

### Record close finishes in crossing order

`Race._laps_and_places()` appends cars in the simulation array's grid order when two cross in the same 60 Hz step. Use pre- and post-move race distance to interpolate the crossing fraction for contenders in the same tick, then keep a stable grid-order fallback for exactly equal fractions. Use the same fractional timing for measured laps once tested. Cover different approach speeds, swapped grid order, exact ties, reverse motion, and catch-up and respawn so a teleport cannot produce a timed record. Decide how timeout finishers and non-finishers should read separately from this fix.

Once timing and timeout rules are settled, compare a finish-gap column with a single photo-finish line for the closest pair. The race currently copies best lap, hits and damage into the results model without carrying over finish time. Check both presentations at 640×360 with an exact tie and an unfinished driver. Report only the precision the timing code measures.

### Give disconnected seats an exit path outside a race

The race pauses and accepts a replacement pad. Car choice, shop and press still wait for input from the owner of each seat, including one whose pad is gone — in the press room only the interviewed player can answer at all, so a lost pad there stalls the season until one returns (the third pass hit the same wall). Reuse device connectivity and preserve the player's state through reconnection. Prototype a host-only recovery sheet which exposes reconnect, reassign and drop seat with an explicit confirmation when that seat would forfeit. Verify a fresh pad, the same pad returning with another ID, and a full eight-player lobby where a spare pad must never hijack a healthy seat.

### Separate shop navigation from irreversible actions on touch

`shop.gd` uses a two-tap purchase for most rows. Give the car browser a visible Back control and keep row hit areas aligned with what the shop draws. Make item resale a distinct action with its price visible before input. Verify header taps, first and last visible rows, a scrolled panel, and all of the browser edges at phone size.

### Give the garage a visible exit

In `src/ui/garage.gd`, tapping the car details or the space outside the 108-car grid used to exit to the title; PR #60 made only taps in the margins leave (the details card is now inert, unit-tested). Still open: prototype an explicit Back target in the existing footer. Keep stat bars inert and preserve directional browsing. Test the first and last cells and keyboard Back at 16:9 and 4:3. On a phone, check whether a new player can leave in one attempt without accidentally exiting while inspecting a car.

### Reconcile the old licence rules with the current cup format

`DESIGN.md` and the current cup test guarantee a start in every round even after poor finishes. Nothing in gameplay ever writes `Driver.out` or spends `licence`, so the shop's NEW LICENCE row and `can_buy_licence` are dead branches (only tests reach them). PR #60 already removed the last misleading surface — `Game.qualify_count()` and the gold/red half-field HUD place colours; places 1-3 are gold (the podium that wins cars), the rest plain ink. Remaining: trace live writers of `Driver.out` and the licence fields, their effects on the grid and shop buy-back, and any saved-data dependencies; decide which dormant branches can be retired together. Verify a last-place human reaches round four. `Driver.car_value()` is likewise unused and can go with the licence fields.

### ~~Keep a wrecked car's held input from firing on respawn~~ Done: PR #62

`Car.step()` used to return before `_prev.copy_from(controls)` while `wreck_timer > 0` and once `finished`, so a fire or item button pressed while the car was down read as a fresh press on the first step after the respawn. `_prev` now follows the controls on both early-return paths; `test_held_fire_does_not_fire_after_respawn` covers a held button, a press during the wreck and a fresh press after the respawn (which still fires).

### Show provisional finishers and settle cup ties explicitly

`Race.ranking()` combines finishers with unfinished racers ranked by distance, and Results prints a place and rewards for everyone. Keep the game's continued-participation rule, but label racers who did not cross as time-expired, with the same order the game awarded. For equal cup points, specify whether race wins, best finishes or a shared place decide the champion. Use the same rule in standings, podium and the prize-car award. Cover a two-way tie and an AI/human tie, including the last round. (Related small fix from the third pass: `Game.standings()` currently sorts by points only, so ties keep field order — a money-then-last-place tie-break is one line.)

### Decide whether swapping cars is a free repair

`shop.gd _buy_car` sets `d.damage = 0` on any purchase, and the trade-in can make a swap between equal-priced cars cost $0 — a free full repair that bypasses the REPAIR row. Either accept it as "a traded-in car arrives undamaged" and price the swap accordingly, or carry damage over and leave repair to the shop. Balance decision, not a crash; record the choice in DESIGN.md.

## Performance and presentation

### Measure transition stalls and live frame pacing

The title starts a full `Race` under a SubViewport, and every race synchronously builds terrain, patches, props, elevation and life in `Track.build()`. Existing headless unit timings for combinations of track builds reach several seconds in this run. Those timings include assertions and concurrent machine load. Repeat the initial measurements above with fresh-process and warm-run timings per track, separately measuring JSON/curve and wall building, terrain/scenery building, first rendered frame and first responsive menu frame. Then sample render/physics frame times (median, p95, p99) during a full eight-car pack and a spread pack, with and without scenery life and particles, on the Mac and Deck or a phone. The device runs above cover the full pack with effects on. The spread pack and the runs without life and particles remain. Use Greenfield, Pretzel Flyover and a dense themed track. Preserve race replay results when changing visuals. Compare measured savings with the proposed 16.7 ms budget for 60 fps.

### Design the menus around the paddock

Use the printed timing sheet for standings, the pit board for in-race updates and a scrutineering bay for the garage and car picker. The existing chrome logo and circuit art can carry the expressive parts. Keep Departure Mono for headings and numbers. Try the existing near-black ink panel (`#0C0E1C`) and warm text (`#F4F0E6`) as stable reading surfaces, timing-board yellow (`#FFD84A`) for focus, and player stripes for ownership. Keep each warning distinct through text or shape as well as hue. Let one clear moment own the motion on each screen, such as a moving car in the demo window or the podium reveal. Prototype the title and one information-dense shop panel before rolling the style through the game. Check contrast, mouse/focus states, crisp text at fractional window sizes and readability on the Deck before choosing the final density.

### Cut repeated work from the shop

The shop reconstructs every driver's rows and sorts eligible garage cars during input and again when drawing. Profile the row and garage work at eight seats and 108 unlocked cars before caching further. If it matters, invalidate per-driver rows on a purchase, sale, car change, licence change or redisplay when the garage changes. Confirm prices, available rows and selected state still update on the same frame.

### Stop redrawing scenery life when nothing visible moves

`Life.advance` walks every group each process frame and queues a redraw on every layer, then `_draw_layer` skips the groups far from the camera. The skip keeps the draw cheap, but the walk and the redraw happen even when nothing on screen moved. Gate the redraw on a visible group having moved, and keep the walk to the groups near the camera. Verify animals still move and measure the frame cost on a dense themed track. Same class of fix, smaller: `Pickups.tick` redraws the whole beacon canvas item every physics tick for the bobbing animation (make the beacons small nodes that move instead), and `Race._camera` / `Race._laps_and_places` allocate filtered/sorted arrays every tick (nine cars, so cheap, but easy to make allocation-free).

### Reuse the tyre-mark wheel buffers

`Car._update_visuals` calls `TyreMarks.lay` every physics step, which calls `Car.rear_wheels()` and allocates a fresh `PackedVector2Array`; eight cars at 60 Hz is about a thousand short-lived arrays a second. Keep a reusable buffer per car, or have `TyreMarks.lay` read the two wheel positions into caller-owned storage. While there, change `TyreMarks._Stream.add`'s `get_child(0).free()` to `queue_free()`, since it drops a canvas item mid-frame. Confirm the marks are pixel-identical before and after.

### Make the title interactive before starting the demo

The 800p title puts a moving, detailed road directly behind low-opacity rows. Pan and car motion draw attention through the currently selected label. Use a single opaque backing panel for the logo and menu, with the demo as a framed preview alongside or behind it. Keep one strong yellow selection shape and the striking existing logo. Show a still frame on first paint and enable the demo after the menu is usable. Use a private demo field instead of repeatedly calling `Game.start_quick()` on the real session. Consider a static mode for reduced motion and low-power hardware. Confirm keyboard focus is visible over the busiest track, and test Title → Garage → Title without a transition hitch.

### Offer a render-only high-refresh experiment

Cars and camera currently update during the 60 Hz simulation and art is sampled on a low-resolution viewport. High-refresh output may duplicate positions or show uneven pixel steps. Instrument a 60 Hz display and a 120 Hz display before choosing a fix. If pacing is the issue, interpolate presentation transforms only, including the scene camera, elevation centre and HUD tags together. Explicitly snap on teleports, bridge/z-order changes and scene start. Compare replay results and verify one-pixel art at 1280×720, 1280×800 and a non-integer macOS window scale.

### Give the eight-driver HUD a readable hierarchy

At 800p, the compact HUD fits in the corners, but the player identifier is remote from the corner panel, blue-on-grass tags are weak, and item notices stack near the race centre. Put a high-contrast P-number/window marker in each panel, use a light glyph on a dark outline above cars, and keep team color on a stripe or badge. Use a shape or number alongside color. Move per-player pickup feedback to that player's panel. Test every slot, similarly colored cars, cars alongside water/ice, offscreen countdowns and touch controls. Test on an actual Deck at arm's length.

Include foliage, sand, an explosion and podium labels in the contrast test. At minimum camera zoom, time how quickly a player reacquires their own car after a wreck.

### Use the menu space for decisions

The join screen spends most of its pixels on eight empty cards and repeats the same join instruction. Keep the eight seats visible, put the join call once above the lobby, and show the actual Leave input for the joined device. Reserve the big header type for the current action. The single-car and two-car picker leave a large blank bottom half, while the dense shop offers little purchase context. Fill decision space with a short, data-driven handling trait and show before/after stats for a part or trade-in. In Quick Race replace the text-only list with circuit silhouettes from the existing route data, plus surface and hazard icons. Keep pad focus and show Previous/Next actions that behave consistently with the page controls. Verify one, two, four and eight players and the last page.

Try device-specific confirm hints alongside Leave. Check that a keyboard pair can discover the second layout after the first seat joins, and repeat with touch and a pad.

### Test semantic controls and reduced motion on macOS

`Screen` draws nearly every menu and its hit targets on one Control. Prototype real focusable controls with the same pixel styling in Options first, retaining shared keyboard, pad and touch input. Check keyboard focus order and whether the platform exposes button names and values to VoiceOver on the shipped Godot build. Provide a static-menu option that freezes scroll and attract motion while preserving all text. Separately check standard macOS window behavior and Settings access, including Command-comma, focus loss during a race, reopening windowed mode and resizing on a Retina display. Keep native affordances at the window boundary and original game styling in the viewport.

For audio, expose the existing music and effects gains independently in Options. **Done: PR #53** added SFX/MUSIC VOLUME rows (0-10, wrapping so a touch tap reaches every step), an audible preview on the sfx row, a live music volume update without restart (`Sfx.refresh_volume`), and persisted fullscreen applied at boot. Still open: verify engine loops inherit the effects level, silent zero setting, step size with keyboard/pad/touch, and that opening Settings during a race preserves pause ownership.

### Plan a clean macOS download experience

The documented macOS package is ad-hoc signed. When a verified Developer ID identity and notarization credentials are available, add an opt-in signed release package with hardened runtime, notarization and stapling. Keep local development exports usable. Verify the exact downloaded artifact on a clean macOS account, the signing team, and keyboard and controller input. Owner credentials are a release dependency.

## Original additions worth prototyping

### Practice a circuit before committing to a cup

Add a repeatable solo trial reached from Quick Race, with a rolling restart, no AI or weapon economy, and one personal best per circuit and car class. Use `Race` lap validity rules and a separate versioned records file. Start with sector splits and a time delta. A position-snapshot ghost can follow once the valid start/finish and time format are stable. Verify no writes to garage progress, invalid laps after recovery and restart speed.

### Put a choice on one dangerous line per pilot circuit

The current beacons are mirrored across three fixed fractions. Hand-place one optional beacon on a risky inside or rough line on Greenfield and Scissor Junction, reusing existing pickup and surface data. Draw its guaranteed item icon before the driving decision. Keep bridge, ramps, train tracks and walls clear using existing clearance helpers. Measure the trade across ordinary and off-road cars. Give AI an explicit choice only after human play establishes an interesting trade.

Compare exit times with the same car on both lines, confirm the beacon is reachable throughout the supported field sizes, and check that a second human can read and contest the choice. AI should be able to finish without collecting it.

### Print a one-line race headline

Use the existing race facts to turn one moment into a scrappy local-news line after results, or save it for the podium. Pilot a small copy set covering a win, the fastest lap from a lower place and a wreck-heavy race, using recorded facts and a stable selection. Keep the results table as the first read and skip a headline when the evidence is thin. Verify ties and mixed AI/human results, and keep the tone aligned with the press room.

### Give a returning couch group a faster rematch

At Quick Race results add Race Again and Change Circuit. Keep seats and selected cars, reset a fresh race with normal start inventory, and bypass the lobby for Race Again. Use the existing car-class matching logic and check that disconnect recovery still works. Keep Quick Race outside the garage award path.

Playtest who gets to start the rematch and which action initially has focus. Exercise the two keyboard layouts and a disconnected pad. Check that damage and ammo reset and that returning to the title remains available.

### Continue a cup between sessions

A four-race cup with eight players can outlast a sitting. Save a versioned checkpoint at completed intermissions with the next race, cumulative points, cars, inventory, cash and completed rewards. Keep transient race physics outside the save. Identify seats by slot and rejoin their devices on resume. Make Continue Cup explicit and handle a missing or invalid save with a direct explanation. Use the same checkpoint before and after app restart in tests. Verify a crash during a save cannot duplicate prizes or erase the previous good checkpoint.

### Vary the weather and the light

Every race looks the same. A light rain or snow layer with a small grip change, or a dusk tint, would add variety cheaply because `Track.SURFACES` already models grip. Prototype one weather per world, keep the deterministic RNG and replay intact, and check that the low-resolution art still reads at race zoom.

### Give the cup a named rival

The press room already has named characters. A named computer rival who taunts in the press room and races a car one class above the player would make a four-race cup feel personal. Prototype one rival per cup, seeded from the season, with a fixed name and colour, and keep the existing difficulty and car-class matching underneath.

### Prototype optional split screen once the shared camera is stable

Start with a two-player option. The simulation already separates itself from rendering, but `RaceCamera` frames one target box and `Elevation.set_camera()` currently has one projection centre. Prototype two render views driven by the same simulation without duplicating physics or scenery state. Test correct bridge occlusion, independent HUD ownership, pause behavior, frame costs and a player crossing from one area of the track to another. Use the shared camera as the default for couch groups. Expand beyond two split views only after play and performance checks. (DESIGN.md already promises this as an option; the third pass confirmed it is still unimplemented.)

### Add a one-line commentator ticker during the race

The HUD message feed (`hud.message`) already prints pickups and wrecks at the centre. Feed it one-line race facts too — lead changes ("P2 TAKES THE LEAD"), a fastest lap from a lower place, a wreck streak — from data the race already records (`ranking()`, `best_lap`, `wrecks_caused`). Keep it to one line at a time and never during the countdown. Cheap, and makes the shared screen feel alive.

### Name the driver who wrecked you on the results screen

`Car.last_hit_by` already tracks who wrecked each car; the results screen could add a small "wrecked by X" note per human row (the most-wrecks bonus already names the leader of that table). Pairs with the named-rival idea and the press room's existing voice.

### Remember the last quick-race circuit and let players name themselves

Two one-line settings: store the last Quick Race circuit like `Garage.last_pick` for cars, and store a per-slot player name on the join screen (replacing PLAYER 1..8 in labels, standings and the press room). Both are `user://` config entries with the same wrong-type guards the settings loader already has.

### Draw the countdown as lights

The countdown is text-only ("3 2 1 GO!"). Three small lamps that light in turn (plus a green GO) read better at a glance at race zoom. Pure HUD drawing; keep the beeps.

### Keep garage stats per car

Show races/wins per car on the garage card (a small counter in `user://garage.cfg` next to `last`), so the collection screen tells a story. Cheap; pairs with the replay viewer below if lap times get recorded.

### Prototype a replay viewer from the deterministic sim

The race is fully deterministic (seeded RNGs, fixed 60 Hz step, and `test_effects_do_not_change_race` guards it). A "WATCH REPLAY" on the results screen could re-run the same seed headlessly and render it — same track, grid, seeds. Start by capturing the seed and inputs per race; verify the replay matches the sim tests before rendering anything.
