# RRSR development backlog

Reviewed on 2026-12-09 at main revision `12e8676` with Godot 4.7.2 on macOS. The design target is a fast local arcade game for a solo driver or a couch of up to eight. The track should supply the spectacle, and the UI should tell each player where they are, what they can do, and what they are about to commit to. Keep the original circuits, pixel art, deliberately physical hazards and the short race-to-shop loop.

The 2026-12-11 review used main revision `3d77604` with Godot 4.7.2 on macOS. See the historical evidence for measurements and PRs from the earlier reviews. The active items below reflect the current source where it was checked.

The 2026-12-11 MiniMax-M4 pass read the same tree at `195c0d9` with Godot 4.7.2 on macOS (M4 Max), ran the compile check, the unit suite, all 19 circuit simulations and the full cup flow, probed four suspected defects with throwaway scenes, and measured the simulation tick by part. Its working notes were kept in `tmp.md` (in its own worktree) and are folded into this document; its pull requests are listed under "Implementation proposed in this review".

## Current evidence

- The follow-up ran the Godot 4.7.2 project compile and unit checks on an Apple M4 Max, drove a full Horizon season through the UI and inspected fixed-FPS captures from Greenfield, Pretzel Flyover, Alpine Pass, Countertop Dash, Tabletop Toys, Clockwork Works, Ember Abyss, Cloud Palace and Storm Spire with two to eight seats. Use the live timings below to investigate pacing.

- A 1280×800 keyboard-driven Horizon cup reached the podium with two autopilot seats. At 1280×720 the baseline capture reached race four before its wall-clock limit. The three patches together completed the cup at that size. The capture is the game's internal low-resolution viewport. A fresh import passed all 187 unit tests. All 19 circuits passed the two-lap headless simulation.
- The chrome title and low-poly race cars give the game a recognisable identity. In the Greenfield capture, small saturated car tags and centre-screen pickup text compete with the racing line. On Alpine the terrain and car shadows sell the grade, while textured drivable snow and solid banks can look alike in a busy bend. The two-car pick leaves ample space below each car's stats. The shop uses that space for twelve decisions and relies on small text.
- Current main includes volume buses, persisted fullscreen, Help, minimap, live/best lap times, countdown lamps, shop header hit testing, restart ammo and held-button tracking through wrecks. The previous device measurements predate the graded-race compositor. Fixed-FPS captures and headless simulations cannot measure presentation pacing. Physical controllers, Android touch, VoiceOver and viewing distance on a handheld still need a pass.

- In a 1280×800 Tabletop Toys run with eight autopilot seats, Godot reported 54–115 fps across the first 20 racing seconds. This quick read used default VSync and concurrent local work. It covers throughput at one-second intervals. Collect frame-time percentiles with a quiet machine before attributing the lows to a specific layer.

Main includes HUD ownership, ammo spacing and garage Back fixes from `4342ed5`, plus the How to Play overflow fix and layout regression from `48d20f9`. Verify the HUD and garage on the Deck and phone.

The 2026-12-11 DeepSeek pass re-ran `tools/check.sh` (COMPILE OK), the 188-test unit suite (`failures=0`, 2m45s headless) and the full cup flow, and read the HUD, garage, help, press-room, collision and device code. Its HUD and HELP fixes are merged (`4342ed5`, `48d20f9`). Its press-fine, injected-input, ramp-landing and ram-damage fixes are open as PRs #99 and #104; the concurrent pass proposed the same fixes as #88, #89, #92 and #93, so keep one of each pair. The GLM review workflow startup-failed repo-wide, so none of those PRs has automated review comments.

One 2026-12-11 CI run of PR #104 hit the 300 s unit-test timeout at 188 tests while the same tree passed locally in 2m45s. Shard the suite (PR #83) or raise the budget before adding more end-to-end cases.

- The 2026-12-11 Vibe pass reviewed the same source tree (at `195c0d9`, since advanced by concurrent PRs) with Godot 4.7.2 headless: compile check green, unit suite `failures=0`, plus a font-metric probe for the HUD findings that `4342ed5` then fixed. Its full working notes were kept in `tmp.md` and are folded into this document; its four PRs are listed under "Implementation proposed in this review" above.
- The 2026-12-11 MiniMax-M4 pass ran `tools/check.sh` (COMPILE OK), the unit suite (failures=0, 4m40s under load), all 19 circuits in the two-lap simulation (failures=0, 1m05s) and the full Horizon cup through the menus (`[flow] DONE`, 1m19s), and captured eight-seat races on Greenfield, Pretzel Flyover, Countertop Dash and Neon Skyway.
- **The simulation tick is cheap; the frame is the world.** One tick for eight cars measured 0.72 ms on Greenfield and 0.59 ms on Pretzel Flyover: cars 0.36 to 0.41 ms (track progress 0.13, visuals 0.14, movement 0.01 to 0.04), AI 0.11, particles 0.06, track and pickups 0.04. With vsync off the same races ran at 80 to 100 frames a second (about 10 ms a frame) while other jobs loaded the machine; hiding the world took that to 2.3 ms, and hiding any single layer changed nothing that survived the noise. Measure on a quiet machine before attributing cost to a layer.
- **Scenery life is not a cost.** Greenfield has 28 groups and 91 agents (60 in view) and `Life.advance` takes 0.03 ms a frame. The per-tick beacon redraw, the tyre-mark wheel buffers (0.14 ms a frame for all visuals of eight cars) and the shop's per-frame rows are the same kind of microsecond.
- **The unit suite shares one physics space.** It runs inside the first frame, so `_drop`'s queued deletion left every earlier race's cars and walls in place; two new tests collided with cars from an earlier test until they switched collisions off (#123 frees races at once).
- **CI's unit job is at its limit.** Two of this pass's pull requests were killed by `timeout 300` about 85 % of the way through the suite on a GitHub runner. Sharding (#83) or a larger budget is needed before more end-to-end cases are added.
- **The GLM review workflow still fails at startup for every pull request** ("This run likely failed because of a workflow file issue"), so none of the open pull requests has automated review comments.

### Frame intervals on the graded build

A follow-up Mac run used a fresh process per circuit at 1280×800 on the M4 Max. The combined review patches were applied over `3d77604`. Default VSync and effects were on and eight autopilot seats shared the camera. Setup measures synchronous race construction. First draw includes setup. Frame intervals come from Godot's draw callbacks during race seconds 2–12.

| Circuit | Setup | First draw | Frame p50 | Frame p95 | Frame p99 | Max |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Tabletop Toys | 142 ms | 210 ms | 10.19 ms | 11.93 ms | 12.47 ms | 20.39 ms |
| Alpine Pass | 265 ms | 324 ms | 12.74 ms | 14.33 ms | 14.97 ms | 17.96 ms |
| Pretzel Flyover | 293 ms | 365 ms | 12.23 ms | 16.22 ms | 17.19 ms | 30.04 ms |

These single samples covered 797–1,081 frames with other machine work in progress. Pretzel's longer tail is a lead for the isolated profiling pass below. Platform presentation timing and the share of cost attributable to the hill compositor remain unmeasured. A separate nine-car results capture at 640×360 verified readable ninth-place status alongside points and prizes.

### Implementation proposed in this review

- [Correct touch geometry after a resize](https://github.com/L-K-M/RRSR/pull/80). Update the overlay before the next tap and clear touches that began at the old size. Confirm on the Mate XT when folding and unfolding, with auto gas on and off.
- [Mark distance-ranked non-finishers in results](https://github.com/L-K-M/RRSR/pull/81). Preserve the awarded order and distinguish a valid timed lap from a finish.
- [Show the leave input for each joined device](https://github.com/L-K-M/RRSR/pull/82). The two keyboard layouts use Q and Backspace, a pad uses B, and touch uses Back.

The follow-up review opened these independent PRs. Keep them out of the active backlog while the PRs are open.

- [Remove striped embankments and restore Tabletop Toys wood joints](https://github.com/L-K-M/RRSR/pull/85). The patch uses opaque ground tiles for the rims of Frostbite, Giant Garden, Clockwork, Storm Spire, Cloud Causeway and Inferno Caldera. The shader's random threshold now falls in the hash's output range.
- [Expire synthetic input](https://github.com/L-K-M/RRSR/pull/88), [resolve ramp touchdown after movement](https://github.com/L-K-M/RRSR/pull/89), and [pause on application focus loss](https://github.com/L-K-M/RRSR/pull/90).
- [Cap press fines at available cash](https://github.com/L-K-M/RRSR/pull/92) and [use incoming speeds to assign collision damage](https://github.com/L-K-M/RRSR/pull/93).
- The [two-column How to Play](https://github.com/L-K-M/RRSR/pull/94) is a design alternative to the single-column fix already on main. It adds instructions for launching with automatic throttle.
- [Separate circuit pagination from the list](https://github.com/L-K-M/RRSR/pull/95), [show takedowns on Quick Race results](https://github.com/L-K-M/RRSR/pull/96), and [make the podium legible](https://github.com/L-K-M/RRSR/pull/97).
- [Reuse indexed and rendered wall runs](https://github.com/L-K-M/RRSR/pull/98). The wall geometry and spatial index matched on all 19 circuits. In a noisy local run, the median of the per-circuit time differences was about −2 ms, within normal variation.
- [Share the ground-road survey](https://github.com/L-K-M/RRSR/pull/100). Road-wear and tyre-mark geometry matched on all 19 circuits. Bridge marks retain their own survey.

The 2026-12-11 Vibe review pass (working notes in its `tmp.md`) opened these PRs:

- [Settle ties in standings and race places](https://github.com/L-K-M/RRSR/pull/101). `Game.standings()` breaks equal points by money, then last place, then name; `Race.ranking()` tie-breaks equal distances by grid index.
- [Draw the menu background as one tiled rect](https://github.com/L-K-M/RRSR/pull/103). Replaces the per-tile draw loop in `Screen._draw`.
- [Queue-free the rolled-over tyre-mark chunk](https://github.com/L-K-M/RRSR/pull/105). `TyreMarks._Stream.add` no longer frees a canvas item mid-frame.
- [Give the credits screen a visible BACK row](https://github.com/L-K-M/RRSR/pull/107). The garage got its own BACK target in `4342ed5`; credits still had no drawn exit.

The 2026-12-11 MiniMax-M4 pass opened these pull requests:

- [Time finishes and laps to the crossing](https://github.com/L-K-M/RRSR/pull/109). Crossing time interpolated inside the step for laps and finishes, same-step finishers ranked by it, race time and gap columns on results, a photo-finish call under 0.05 s.
- [Keep a lap record for every circuit](https://github.com/L-K-M/RRSR/pull/110). `Records` in `user://records.cfg`, a record call-out in the race and on results, the time to beat on the circuit screen.
- [Warn a driver who is going the wrong way](https://github.com/L-K-M/RRSR/pull/111). `WRONG WAY` over the car and in its panel after a second against the road.
- [Tell shop players how to buy and what a part changes](https://github.com/L-K-M/RRSR/pull/114). Touch hints in the shop, `TOP SPEED +6%`-style info lines, part multipliers moved into `Catalog.PARTS`.
- [Feel a train hit and hear the first light](https://github.com/L-K-M/RRSR/pull/116). A train hit bumps like a hard wall hit; the first countdown light beeps.
- [Light menu rows under the mouse pointer](https://github.com/L-K-M/RRSR/pull/117). Hover highlight and pointing-hand cursor that never move the keyboard or pad selection.
- [Stop advising an uninstall when an Android update is refused](https://github.com/L-K-M/RRSR/pull/118). The build script names the data-preserving procedure instead of printing `adb uninstall`.
- [Stop re-rendering the world while a race is paused](https://github.com/L-K-M/RRSR/pull/121). The graded-course SubViewport drops to `UPDATE_DISABLED` while paused; a paused frame went from 4.19 ms to 2.03 ms in one loaded-machine run.
- [Free test races at once](https://github.com/L-K-M/RRSR/pull/123). `tests/unit.gd` `_drop()` frees immediately, so tests no longer share a physics space.

Its cup tie-break pull request (#113, count-back by wins, podiums, latest race, field order) was closed at once as a duplicate of #101 and #102.

## Correctness and interaction

### Record close finishes in crossing order (done by #109)

`Race._laps_and_places()` appended cars in grid order when two crossed in the same 60 Hz step, and timed every crossing to the end of the step. A probe showed a car 0.5 px from the line at 400 px/s losing to one 1.5 px away at 100 px/s, with identical times, although it had crossed 13.75 ms earlier. #109 interpolates the crossing from the distance driven in the step, ranks same-step finishers by it, uses it for lap times, never lets a teleport produce one, and shows race time and gap to the winner on the results table. #101 already keeps cars at exactly equal `race_distance` in grid order in `Race.ranking()`, instead of flickering between ticks.

Still open:

- The photo-finish threshold. #109 calls one under 0.05 s; an earlier note suggested prototyping 0.15 s. Compare both against the timing sheet alone with first-time players, and keep the call brief so the road stays clear.
- How timeout finishers and non-finishers read beside times and gaps (#81 adds a marker for distance-ranked racers; #109 prints `-`).
- Whether the gap's third decimal earns its place: it is a linear estimate inside one step.

### Give disconnected seats an exit path outside a race

The race pauses and accepts a replacement pad. Car choice, shop and press still wait for input from the owner of each seat, including one whose pad is gone — in the press room only the interviewed player can answer at all, so a lost pad there stalls the season until one returns (the third pass hit the same wall). Reuse device connectivity and preserve the player's state through reconnection. Prototype a host-only recovery sheet which exposes reconnect, reassign and drop seat with an explicit confirmation when that seat would forfeit. Verify a fresh pad, the same pad returning with another ID, and a full eight-player lobby where a spare pad must never hijack a healthy seat.

### Separate shop navigation from irreversible actions on touch

`shop.gd` uses a two-tap purchase for most rows. Give the car browser a visible Back control and keep row hit areas aligned with what the shop draws. Make item resale a distinct action with its price visible before input. Verify header taps, first and last visible rows, a scrolled panel, and all of the browser edges at phone size.

### Reconcile the old licence rules with the current cup format

`DESIGN.md` and the current cup test guarantee a start in every round even after poor finishes. Nothing in gameplay ever writes `Driver.out` or spends `licence`, so the shop's NEW LICENCE row and `can_buy_licence` are dead branches (only tests reach them). PR #60 already removed the last misleading surface — `Game.qualify_count()` and the gold/red half-field HUD place colours; places 1-3 are gold (the podium that wins cars), the rest plain ink. Remaining: trace live writers of `Driver.out` and the licence fields, their effects on the grid and shop buy-back, and any saved-data dependencies; decide which dormant branches can be retired together. Verify a last-place human reaches round four. `Driver.car_value()` is likewise unused and can go with the licence fields.

### Settle cup ties explicitly

A results marker for unfinished racers is tracked above. Before any fix, level points kept the field's order, which put every player ahead of every computer driver (probed: every driver on 10 points came out players first, on every call). For equal cup points, specify whether race wins, best finishes or a shared place decide the champion. Use the same rule in standings, podium and the prize-car award. Cover a two-way tie and an AI/human tie, including the last round. Done by #101: `Game.standings()` now sorts by points, then money, then the better last place (a driver who has not raced sorts last among ties), then name, with `test_standings_tiebreak`. Still open: the champion rule beyond that (race wins vs shared place) and its tests.

#102 offers the motorsport count-back (most wins, then most podiums, then the better finish in the latest race); the MiniMax-M4 pass wrote the same rule as #113 and closed it as a duplicate. Pick one, record it in DESIGN.md and the README, and say so on the standings screen when a tie was broken.

The first grid currently shuffles from `42 + series`, so a Quick Race with the same player count keeps assigning the same slots. Treat grid variety as a separate rule change. If repeats call for variety, derive the running seed per session and expose a fixed seed to simulation tests. Keep post-race standings and grid reversal consistent with the chosen tie rule.

### Decide whether swapping cars is a free repair

`shop.gd _buy_car` sets `d.damage = 0` on any purchase. The price is `max(0, new - 0.6 * old)`, so a swap between two cars of the same price costs 40 % of that price, not nothing; it is free only when the new car costs 60 % of the old one or less. The real quirk is a cheap full repair by downgrading to a cheaper car, which bypasses the REPAIR row. Either accept it as "a traded-in car arrives undamaged" and price the swap accordingly, or carry damage over and leave repair to the shop. Balance decision, not a crash; record the choice in DESIGN.md.

### Decide whether a stale hit still earns wreck credit

`Car._wreck()` credits `last_hit_by` however long ago the hit was: a light touch ten seconds before a car wrecks on a wall gives the other driver the "most wrecks caused" bonus and a `WRECKED BY` line (probed). Only the takedown turbo needs the three-second window, and `test_takedown_turbo_rewards_recent_hits` asserts the present rule ("stale contact awarded turbo or lost wreck credit"). Decide whether the bonus and the message should use the same window as the turbo; if so, change the test and the wording in DESIGN.md together.

### Reproduce a late results transition

`Race._end()` waits 0.6 s before opening Results. Test whether a scene change, a detached race or a synchronous `race_over` listener can leave a pending transition that opens Results over a newer scene. Reproduce through the scene lifecycle before adding a guard. Verify race awards are applied once and normal finishes still reach Results.

### Make menu actions audible across devices

Compare `Screen.nav()` with mouse selection in Title, Select, Options, Garage and Shop, and with the pause menu and Shop Ready action. Play the existing move and select sounds when a real action happens, including pointer taps. Keep unavailable actions quiet and ensure an action with more than one input event still plays once.

### Show settings for the available input devices

Options always displays Touch Auto Gas. Verify touch detection on a touchscreen desktop, the phone during fold/unfold, and the web export before removing the row from keyboard or pad-only sessions. Build visible rows and input actions from the same list so hiding a setting never shifts another action onto its label.

### Save settings on every change

`Game.save_settings()` runs only when Options is left via BACK, so toggling FULLSCREEN or a volume and then quitting the app (window close, QUIT) loses the change. Save on change (or on quit) and keep the wrong-type guards from `test_settings_type_check`.

### Decide what RESTART RACE resets

The pause menu's RESTART RACE restores the starting ammo (`Race._restore_starting_ammo`) but keeps the damage the cars accumulated in the aborted attempt. Decide whether a restart also returns damage to the grid state, and record the choice in DESIGN.md.

### Shorten the stuck-race stall guard

`Race._check_end()` ends a race only at `clock > laps * 150.0` — 22.5 minutes at 9 laps. Consider a shorter guard or a "no human has made progress in N seconds" rule; the FINISH_WAIT path after all humans finish is fine.

### Close small interface gaps

- The join screen's `PRESS A` prompt blinks off half the time, so an empty seat looks dead. Pulse its colour instead.
- A touch player in seat four gets the bottom-right HUD panel (492..636 x 293..356 at 640x360) directly under the touch buttons. Rare, since touch usually joins first, but the two layers fight.
- `Devices.touch_active` is written by the touch overlay and never read.
- Results still print `PLAYER 1 (P1)`, which says the same thing twice; standings, podium and unlock dropped the `(P1)` in `4342ed5`.
- Eight humans start eight identical engine loops at one level. Scale the level with the number of engines.
- A car shows damage only as smoke above 60 %. A darker body as damage rises would read at a glance.

### Give credits a drawn exit

Done by #107: the credits screen now draws the same tappable BACK row HELP has (the garage got its own BACK target in `4342ed5`). Verify on a phone that the row does not collide with the licence line at 640×360.

## Performance and presentation

### Measure transition stalls and live frame pacing

The title starts a full `Race` under a SubViewport, and every race synchronously builds terrain, patches, props, elevation and life in `Track.build()`. Existing headless unit timings for combinations of track builds reach several seconds in this run. Those timings include assertions and concurrent machine load. Repeat the initial measurements above with fresh-process and warm-run timings per track, separately measuring JSON/curve and wall building, terrain/scenery building, first rendered frame and first responsive menu frame. Then sample render/physics frame times (median, p95, p99) during a full eight-car pack and a spread pack, with and without scenery life and particles, on the Mac and Deck or a phone. The device runs above cover the full pack with effects on. The spread pack and the runs without life and particles remain. Use Greenfield, Pretzel Flyover and a dense themed track. Preserve race replay results when changing visuals. Compare measured savings with the proposed 16.7 ms budget for 60 fps.

`RoadReliefView` renders a padded world SubViewport in `UPDATE_ALWAYS`, rebuilds a 16-world-pixel mesh on race entry, then warps the world texture. Record cold and warm setup, first draw, shader/canvas and script times on level Tabletop Toys and graded Alpine Pass, then the busy Pretzel bridge. Capture nine cars both bunched and spread, with effects on and off, at 60 and 120 Hz. Compare p95/p99 and missed presentation intervals on a Mac and Deck or phone. #121 stops rendering the world while the race is paused: a paused frame went from 4.19 ms to 2.03 ms in one loaded-machine run. Whether the same idea helps a running race (update the source only when the camera or world changed) is untested. Keep a reference screenshot and compare world/bridge/lamp pixels before shipping.

Profile the remaining setup candidates individually. `Terrain._grain()` regenerates a 256×256 noise image on every build. Check reuse by seed and settings, with a bounded cache if it improves repeat transitions. In `TerrainRelief._grade_course()`, closely spaced road samples stamp overlapping cells. Measure the inner loop, try squared-distance rejection, and use terrain and collision fingerprints before considering coarser sampling. Quantify the allocation cost in `RoadReliefView._surface()` before pre-sizing the packed vertices and indices. Recheck bridge seams and deterministic lap results after each change.

### Design the menus around the paddock

Use the printed timing sheet for standings, the pit board for in-race updates and a scrutineering bay for the garage and car picker. The existing chrome logo and circuit art can carry the expressive parts. Keep Departure Mono for headings and numbers. Try the existing near-black ink panel (`#0C0E1C`) and warm text (`#F4F0E6`) as stable reading surfaces, timing-board yellow (`#FFD84A`) for focus, and player stripes for ownership. Keep each warning distinct through text or shape as well as hue. Let one clear moment own the motion on each screen, such as a moving car in the demo window or the podium reveal. Prototype the title and one information-dense shop panel before rolling the style through the game. Check contrast, mouse/focus states, crisp text at fractional window sizes and readability on the Deck before choosing the final density.

Give Results, Standings and Credits a single stable reading surface; verify that the sheet stays legible above both quiet and busy grass tiles. Follow the Help panel's treatment and align numbers by column. On the title, make the footer legible above any attract track, especially snow. Include Join and Shop in the player-color audit: put names in warm ink and reserve saturated blue and dark AI colors for ownership markers.

### Make grades and natural courses readable at driving speed

Review Alpine, kitchen and cloud courses in motion at the solo and farthest shared-camera zooms. Give a snow route a continuous pair of packed wheel lines through the blindest bend, with a repeatable shadow or silhouette on solid snowbanks. Keep bank mass legible in grayscale and leave the bright specular patch to ice where it means something. On the kitchen counter use the grain and crumbs to frame the narrow pass; avoid the same orange border everywhere. Test with first-time drivers: have them call the pending turn, shortcut entrance, hazard and safe landing before reaching each. Record the turns they misread, compare with route data and keep dressing aligned with collision.

### Cut repeated work from the shop

The shop reconstructs every driver's rows and sorts eligible garage cars during input and again when drawing. Profile the row and garage work at eight seats and 108 unlocked cars before caching further. If it matters, invalidate per-driver rows on a purchase, sale, car change, licence change or redisplay when the garage changes. Confirm prices, available rows and selected state still update on the same frame. Expect microseconds against a 10 ms frame: cache only if a profile says so.

### Menu background is one draw call (done by #103)

`Screen._draw` used to tile the scrolling dimmed grass with a loop of `draw_texture` calls — about 240 draws per frame at 1280×720 on every menu. It now fills the scrolled rect with a single tiled `draw_texture_rect`; the flow screenshots show the same background. Remaining menu cost is the per-frame `queue_redraw()` on every screen, which a static-menu option (see reduced motion) would remove.

### Stop redrawing scenery life when nothing visible moves (measured: not worth doing)

`Life.advance` walks every group each process frame and queues a redraw on every layer. Greenfield has 28 groups and 91 agents, 60 of them in view, and the walk takes 0.03 ms a frame. Gating the redraw would save nothing measurable, and neither would the per-tick beacon redraw or the per-tick array allocations in `Race._camera` and `Race._laps_and_places` (nine cars). Do these only if a quiet-machine profile points at them.

### Sample per-frame costs in a dense scene

In a dense scene, sample frame costs in `CarModel`, `Minimap` and `ParticleFx`. Compare allocations from per-face meshes, static minimap reprojection and empty particle redraws. Cache outline projection by viewport rectangle, keeping moving car dots live. Skip empty particle redraws only after flushing the last visible frame. Measure time at the 800-particle cap before replacing front removal. Preserve pixel output and check pause, resize and split road levels. A 2026-12-11 measurement could not attribute a frame's cost to any single layer while other jobs loaded the machine: repeat it quiet.

### Reuse the tyre-mark wheel buffers

`Car._update_visuals` calls `TyreMarks.lay` every physics step, which calls `Car.rear_wheels()` and allocates a fresh `PackedVector2Array`; eight cars at 60 Hz is about a thousand short-lived arrays a second. Keep a reusable buffer per car, or have `TyreMarks.lay` read the two wheel positions into caller-owned storage. Confirm the marks are pixel-identical before and after. All of a car's per-step visuals, tyre marks included, measured 0.14 ms a frame for eight cars: this is a cleanup, not a saving. The mid-frame `get_child(0).free()` half is done by #105 (`queue_free()`, with live-count/fade/points skipping queued chunks); the wheel-buffer reuse remains.

### Make the title interactive before starting the demo

The 800p title puts a moving, detailed road directly behind low-opacity rows. Pan and car motion draw attention through the currently selected label. Use a single opaque backing panel for the logo and menu, with the demo as a framed preview alongside or behind it. Keep one strong yellow selection shape and the striking existing logo. Show a still frame on first paint and enable the demo after the menu is usable. Use a private demo field instead of repeatedly calling `Game.start_quick()` on the real session. Consider a static mode for reduced motion and low-power hardware. Confirm keyboard focus is visible over the busiest track, and test Title → Garage → Title without a transition hitch.

### Offer a render-only high-refresh experiment

Cars and camera currently update during the 60 Hz simulation and art is sampled on a low-resolution viewport. High-refresh output may duplicate positions or show uneven pixel steps. Instrument a 60 Hz display and a 120 Hz display before choosing a fix. If pacing is the issue, interpolate presentation transforms only, including the scene camera, elevation centre and HUD tags together. Explicitly snap on teleports, bridge/z-order changes and scene start. Compare replay results and verify one-pixel art at 1280×720, 1280×800 and a non-integer macOS window scale.

### Test player tracking in a crowded race

Main now puts the same player identifier on corner panels, cars and offscreen markers. It also adjusts the place baseline and the ammo spacing and moves messages away from the middle of the track. Verify the nine-car field at the minimum shared-camera zoom, over grass, snow and dust, with similar paint colors and two offscreen players, and include foliage, a sand wash, an explosion and podium labels in the contrast check. Check maximum ammo counts, touch controls and the view at handheld distance. Time how quickly a driver reacquires their car after a wreck. If recovery is still hard to follow, try moving the rejoin countdown and personal pickup feedback into that driver's panel. With eight players the four 144x63 panels per side cover the outer 45 % of the width in the top and bottom quarters (eight-seat captures): the middle band is clear, the corners hide the track. A compact panel for five or more players is the open design question.

### Use the menu space for decisions

The join screen spends most of its pixels on eight empty cards and repeats the same join instruction. Keep the eight seats visible, and put the join call once above the lobby. Reserve the big header type for the current action. The single-car and two-car picker leave a large blank bottom half, while the dense shop offers little purchase context. Fill decision space with a short, data-driven handling trait and show before/after stats for a part or trade-in. Verify one, two, four and eight players.

Pair each device-specific leave hint with its confirm input. Check that a keyboard pair can discover the second layout after the first seat joins, and repeat with touch and a pad.

### Give quick-race hosts a better track and rules picker

Start with the existing minimap route geometry and one larger preview of the highlighted course. Include the meaningful choice for a first-timer, such as “timed gate cuts the last turn,” and a count of laps and entrants. Add dedicated pad and keyboard page jumps alongside pointer pagination and retain up/down navigation across page boundaries. Keep current rules above the circuit choice. Validate all three rules on a shorter last page. Derive the preview from route geometry without building the full track. Surface and hazard labels should explain choices such as snow grip, a train crossing or a low-gravity jump. Existing rematch and remembered-circuit proposals can reuse this picker.

### Test semantic controls and reduced motion on macOS

`Screen` draws nearly every menu and its hit targets on one Control. Prototype real focusable controls with the same pixel styling in Options first, retaining shared keyboard, pad and touch input. Check keyboard focus order and whether the platform exposes button names and values to VoiceOver on the shipped Godot build. Provide a static-menu option that freezes scroll and attract motion while preserving all text. Separately check standard macOS window behavior and Settings access, including Command-comma, focus loss during a race, reopening windowed mode and resizing on a Retina display. Keep native affordances at the window boundary and original game styling in the viewport. Prototype integer-scale window presets alongside reversible fullscreen changes. Measure click targets and text at 1×/2× and a fractional Retina resize. #90 pauses on focus loss; verify on a physical Mac that it requires an explicit resume and that resuming does not fire a weapon. Include camera shake in the reduced-motion setting.

Verify that the existing Effects bus controls engine loops, zero mutes music and effects, and step sizes are usable on keyboard, pad and touch. When Settings becomes available during a race, preserve pause ownership.

#117 adds a pointer hover highlight and pointing-hand cursor that leave the selection alone; verify with a real mouse on a Mac that it never moves the keyboard or pad focus and does not linger after a touch. Add visible Back and Continue actions to lobby, car choice and circuit selection as needed; a desktop click must never silently claim the touch seat. Use Control-Command-F for fullscreen if Godot receives the event cleanly. Restore the last valid window size on the current display. Prototype quick settings for volume, minimap and effects inside the existing pause overlay. Measure a short transition fade only after reducing track-build stalls, and skip it with reduced motion.

### Plan a clean macOS download experience

The documented macOS package is ad-hoc signed. When a verified Developer ID identity and notarization credentials are available, add an opt-in signed release package with hardened runtime, notarization and stapling. Keep local development exports usable. Verify the exact downloaded artifact on a clean macOS account, the signing team, and keyboard and controller input. Owner credentials are a release dependency.

### Sort exposed wheels by view depth

The buggy, hot rod, open-wheel and monster bodies draw all wheel faces before the hull. Render each at four headings under race tilt. Check whether the visible wheels need to draw above the hull. Sort the smallest groups that resolve the occlusion, then inspect both sides and the straight-on headings without changing collision geometry.

## Original additions worth prototyping

### Practice a circuit before committing to a cup

Add a repeatable solo trial reached from Quick Race, with a rolling restart, no AI or weapon economy, and one personal best per circuit and car class. Use `Race` lap validity rules and its own versioned file, not `Records` (#110), which holds one all-cars record per circuit. Start with sector splits and a time delta. Pilot a one-lap challenge around a fork using one fixed car. Give the player a split at the merge and a damage target. Verify the next restart starts from the same conditions and a beginner can tell where they improved across three attempts. A position-snapshot ghost can follow once the valid start/finish and time format are stable. Verify no writes to garage progress, invalid laps after recovery and restart speed.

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

Begin with a readable weather or light cue specific to each pilot world. Candidates include drifting snow on Alpine Pass, dusk on Sunset Harbor and sparse embers above Inferno Caldera. If the weather changes grip, seed it with the race and include it in replay verification.

### Give the cup a named rival

The press room already has named characters. A named computer rival who taunts in the press room and races a car one class above the player would make a four-race cup feel personal. Prototype one rival per cup, seeded from the season, with a fixed name and colour, and keep the existing difficulty and car-class matching underneath.

Try a small rival mark at the grid or in standings. Let a press question refer to the rival by name when the result warrants it. Compare a preselected rival with one earned through close points or repeated contact.

### Prototype optional split screen once the shared camera is stable

Start with a two-player option. The simulation already separates itself from rendering, but `RaceCamera` frames one target box and `Elevation.set_camera()` currently has one projection centre. Prototype two render views driven by the same simulation without duplicating physics or scenery state. Test correct bridge occlusion, independent HUD ownership, pause behavior, frame costs and a player crossing from one area of the track to another. Use the shared camera as the default for couch groups. Expand beyond two split views only after play and performance checks. (DESIGN.md already promises this as an option; the third pass confirmed it is still unimplemented.)

### Add a one-line commentator ticker during the race

The HUD message feed (`hud.message`) already prints pickups and wrecks at the centre. Feed it one-line race facts too — lead changes ("P2 TAKES THE LEAD"), a fastest lap from a lower place, a wreck streak — from data the race already records (`ranking()`, `best_lap`, `wrecks_caused`). Keep it to one line at a time and never during the countdown. Cheap, and makes the shared screen feel alive.

### Name the driver who wrecked you on the results screen

`Car.last_hit_by` already tracks who wrecked each car; the results screen could add a small "wrecked by X" note per human row (the most-wrecks bonus already names the leader of that table). Pairs with the named-rival idea and the press room's existing voice.

### Remember the last quick-race circuit and let players name themselves

Two one-line settings: store the last Quick Race circuit like `Garage.last_pick` for cars, and store a per-slot player name on the join screen (replacing PLAYER 1..8 in labels, standings and the press room). Both are `user://` config entries with the same wrong-type guards the settings loader already has.

Test a three-letter arcade tag as the compact form for car markers and HUD panels. Keep a default P-number so seats are easy to find. Give an optional lobby horn or rev its own input after joining. Keep it separate from Ready, throttle and launch boost, throttle repeated noises, and check eight simultaneous players.

### Keep garage stats per car

Show races/wins per car on the garage card (a small counter in `user://garage.cfg` next to `last`), so the collection screen tells a story. Cheap; pairs with the replay viewer below if lap times get recorded.

On the collection grid, pilot filters for All, Owned and classes D through S. Show how many liveries are unlocked per class and retain the readable locked silhouettes. Preserve selection as filters change. An Unlock screen or garage detail can also show a slow, low-cost turntable using the real `CarModel` and paint. Offer a static view for reduced motion.

### Prototype a replay viewer from the deterministic sim

The race is fully deterministic (seeded RNGs, fixed 60 Hz step, and `test_effects_do_not_change_race` guards it). A "WATCH REPLAY" on the results screen could re-run the same seed headlessly and render it — same track, grid, seeds. Start by capturing the seed and inputs per race; verify the replay matches the sim tests before rendering anything.

### Let the pit crew leave a calling card

Prototype one printable “pit receipt” after a shop or at the podium: each driver can see what they spent and the biggest consequence next race, such as new tyres raising the grip bar one segment. For the final receipt, print a nickname from a short deterministic set tied to counters the sim already records. Give “Rail Magnet” only to a driver whose hard rail impacts cleared a threshold. Skip it for incomplete evidence and place flavor below the finishing order. Start from in-memory cup stats, cover ties and repeats, and keep the player's name and real result readable.

### Make a good launch legible to the driver

Compare the existing HUD countdown and player-specific launch cue with the trackside lamps. Carry the same red-to-green order into the HUD if the current lights are hard to time. Verify the actual green-window constant in `Race` and exercise manual throttle, touch auto gas, two drivers launching together, and reduced motion.

### Show movement arrows on the standings sheet

Store the previous round's order in `Game` and draw up/down/– markers beside each row on the standings screen, so a four-round cup reads at a glance after each race.

### Lower the engine pitch in reverse

`Sfx.engine_update` maps `absf(speed)/max_speed` to pitch, so reversing sounds like driving forward. A lower pitch in reverse sells the gearbox. Cosmetic only: keep it out of the deterministic simulation.

### Summarize the circuit's hazards in the pause menu

List counts of gates, trains, ramps and gaps (`track.gates`, `trains`, `ramps`, `gaps`) on the pause screen, so a new player pausing on round one learns what the track does before the next start.

### Per-circuit best laps (done for one board by #110)

#110 keeps one record per circuit, whatever the car, in `user://records.cfg`; it is called out in the race and on the results screen and shown on the Quick Race circuit screen. Still open: boards per car class, the same records on the garage card, and a holder name once players can name themselves.

### More small additions

- **Print the fastest speed of the race.** Record each car's top speed and add `TOP SPEED 318: P2` to the results notes; later a bonus. It fills the empty lower half of the results screen with something to argue about.
- **Podium confetti** in chunky pixels. The podium is the one screen with room for a little celebration.
- **A profile line on the title**: `GARAGE 22/108 - HORIZON CUP: BEST 2ND`, from data the game already has.
- **A dimmed demo race behind every menu** instead of the scrolling grass tile. The title already runs one; menus would look far more finished, at the cost of rendering a race all the time.
- **Reset the garage from Options**, with a confirmation. A shared machine needs it.
- **Command-comma opens Options** on macOS.

## Historical evidence

- Ran the game's two-keyboard Horizon cup walkthrough at 1280×720 and 1280×800. Both reached the podium. An absent output directory during the first run left the early 720p captures missing. The 800p run captured the full flow from title through podium. Inspected the title, join, car picker, garage, race, results, shop and podium. Captured eight-driver Greenfield Ring and Pretzel Flyover race frames at 1280×800.
- The eight-car pack is readable at the grid. Once it spreads, tiny colored tags can be hard to match to cars, and center-screen pickup notices compete with the racing line. The overpass still reads clearly at race zoom. The shop makes prices legible but its quick exit and trade actions depend heavily on the bottom key legend.
- The baseline compile, full unit suite and two-lap AI simulations across all 18 circuits passed. The flow and screenshots use autopilot for driving. Physical pads, handheld viewing distance, Android touch and VoiceOver were outside this run.
- A second full read by DeepSeek V4.1 Flash on 2026-12-09 covered the same revision and ran the compile check, the unit suite and all 18 circuit sims green. It added the four open patches below and the smaller findings folded into the sections that follow.
- The third pass (2026-12-09) read all of `src/`, the tests, the build/CI scripts and the design docs; ran `tools/check.sh` (COMPILE OK), `tests/unit.tscn` (125 tests, failures=0 after a fresh `--import` — earlier failures were only a stale local import cache), `tests/sim.tscn` (all 18 circuits finish) and `tests/flow.tscn` locally ([flow] DONE); screenshotted six circuits via `tests/shot.tscn` and every menu via the flow captures; and measured an 8-car Pretzel Flyover race with vsync off on the M4 Max: ~2-4 ms average frame, 250-470 fps, process time peaking ~8-16 ms when zoomed out, and one ~140 ms first frame while the track builds. No stutter on this machine; the per-frame script costs worth watching on phones are the life-layer redraws, the per-tick beacon redraw and the camera's per-frame array churn (see Performance).

Six implementation patches from the second Mac review are tracked separately: [shop touch boundaries](https://github.com/L-K-M/RRSR/pull/41), [circuit names outside redraws](https://github.com/L-K-M/RRSR/pull/42), [results column alignment](https://github.com/L-K-M/RRSR/pull/43), [fresh flow screenshots](https://github.com/L-K-M/RRSR/pull/46), [valid preference ranges](https://github.com/L-K-M/RRSR/pull/50) and [touch input during pause](https://github.com/L-K-M/RRSR/pull/51). Their combined tree passed the unit suite and the rendered two-keyboard cup flow. To reproduce the stale screenshot failure, run the flow with `--disable-render-loop` and compare the last results, standings and podium images.

Four patches from the DeepSeek pass: [an optional minimap](https://github.com/L-K-M/RRSR/pull/55), [a live lap timer and best lap](https://github.com/L-K-M/RRSR/pull/56), [title menu and podium polish](https://github.com/L-K-M/RRSR/pull/57) and [an EFFECTS option](https://github.com/L-K-M/RRSR/pull/58). All four passed the compile check, the unit suite, the sim and the flow test.

Six patches from the third pass, all with CI (compile + unit + sim + flow, exports) green at writing; the GLM review workflow was startup-failing repo-wide, so no automated review comments exist on them: [volume sliders and persistent fullscreen in Options](https://github.com/L-K-M/RRSR/pull/53), [a minimap in the race HUD](https://github.com/L-K-M/RRSR/pull/54), [a HOW TO PLAY screen](https://github.com/L-K-M/RRSR/pull/59), [small menu fixes (1 LAP, garage card taps, podium-coloured places)](https://github.com/L-K-M/RRSR/pull/60), [race feel (last lap time in the HUD panels, camera shake, FINISHED banner)](https://github.com/L-K-M/RRSR/pull/61) and [no held/wreck-time button press firing on respawn](https://github.com/L-K-M/RRSR/pull/62). The approaches in #54 and #61 overlap the minimap and timing work. Current main includes both features through #55 and #56.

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

The shipped volume controls wrap across eleven steps, preview effects level and apply the music level live. The Effects bus also owns engine loops. The wreck input fix keeps previous controls current on both wrecked and finished paths. Its regression, `test_held_fire_does_not_fire_after_respawn`, checks a held button, a press during a wreck and a fresh press after respawn.
