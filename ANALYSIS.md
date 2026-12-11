# RRSR development backlog

Reviewed on 2026-12-09 at main revision `12e8676` with Godot 4.7.2 on macOS. The design target is a fast local arcade game for a solo driver or a couch of up to eight. The track should supply the spectacle, and the UI should tell each player where they are, what they can do, and what they are about to commit to. Keep the original circuits, pixel art, deliberately physical hazards and the short race-to-shop loop.

The 2026-12-11 review used main revision `3d77604` with Godot 4.7.2 on macOS. See the historical evidence for measurements and PRs from the earlier reviews. The active items below reflect the current source where it was checked.

The 2026-12-11 MiniMax-M4 pass read the same tree at `195c0d9` with Godot 4.7.2 on macOS (M4 Max), ran the compile check, the unit suite, all 19 circuit simulations and the full cup flow, probed four suspected defects with throwaway scenes, and measured the simulation tick by part. Its working notes were kept in `tmp.md` (in its own worktree) and are folded into this document; its pull requests are listed under "Implementation proposed in this review".

The 2026-12-11 Opus 5.5 pass read the simulation, HUD, menus, input, sound and CI at `3d77604` itself, ran six helper reviews (one per subsystem) with a second helper trying to refute each bug, and re-checked every kept finding against the code. Its working notes (`tmp.md`) are folded in below and its pull requests are listed under "Implementation proposed in this review".

## Current evidence

- The follow-up ran the Godot 4.7.2 project compile and unit checks on an Apple M4 Max, drove a full Horizon season through the UI and inspected fixed-FPS captures from Greenfield, Pretzel Flyover, Alpine Pass, Countertop Dash, Tabletop Toys, Clockwork Works, Ember Abyss, Cloud Palace and Storm Spire with two to eight seats. Use the live timings below to investigate pacing.

- A 1280×800 keyboard-driven Horizon cup reached the podium with two autopilot seats. At 1280×720 the baseline capture reached race four before its wall-clock limit. The three patches together completed the cup at that size. The capture is the game's internal low-resolution viewport. A fresh import passed all 187 unit tests. All 19 circuits passed the two-lap headless simulation.
- The chrome title and low-poly race cars give the game a recognisable identity. In the Greenfield capture, small saturated car tags and centre-screen pickup text compete with the racing line. On Alpine the terrain and car shadows sell the grade, while textured drivable snow and solid banks can look alike in a busy bend. The two-car pick leaves ample space below each car's stats. The shop uses that space for twelve decisions and relies on small text.
- Current main includes volume buses, persisted fullscreen, Help, minimap, live/best lap times, countdown lamps, shop header hit testing, restart ammo and held-button tracking through wrecks. The previous device measurements predate the graded-race compositor. Fixed-FPS captures and headless simulations cannot measure presentation pacing. Physical controllers, Android touch, VoiceOver and viewing distance on a handheld still need a pass.

- In a 1280×800 Tabletop Toys run with eight autopilot seats, Godot reported 54–115 fps across the first 20 racing seconds. This quick read used default VSync and concurrent local work. It covers throughput at one-second intervals. Collect frame-time percentiles with a quiet machine before attributing the lows to a specific layer.

Main includes HUD ownership, ammo spacing and garage Back fixes from `4342ed5`, plus the How to Play overflow fix and layout regression from `48d20f9`. Verify the HUD and garage on the Deck and phone.

The 2026-12-11 DeepSeek pass re-ran `tools/check.sh` (COMPILE OK), the 188-test unit suite (`failures=0`, 2m45s headless) and the full cup flow, and read the HUD, garage, help, press-room, collision and device code. Its HUD and HELP fixes are merged (`4342ed5`, `48d20f9`). Its press-fine, injected-input, ramp-landing and ram-damage fixes are open as PRs #99 and #104; the concurrent pass proposed the same fixes as #88, #89, #92 and #93, so keep one of each pair. The GLM review workflow startup-failed repo-wide, so none of those PRs has automated review comments.

- The 2026-12-11 Vibe pass reviewed the same source tree (at `195c0d9`, since advanced by concurrent PRs) with Godot 4.7.2 headless: compile check green, unit suite `failures=0`, plus a font-metric probe for the HUD findings that `4342ed5` then fixed. Its full working notes were kept in `tmp.md` and are folded into this document; its four PRs are listed under "Implementation proposed in this review" above.
- The 2026-12-11 MiniMax-M4 pass ran `tools/check.sh` (COMPILE OK), the unit suite (failures=0, 4m40s under load), all 19 circuits in the two-lap simulation (failures=0, 1m05s) and the full Horizon cup through the menus (`[flow] DONE`, 1m19s), and captured eight-seat races on Greenfield, Pretzel Flyover, Countertop Dash and Neon Skyway.
- **The simulation tick is cheap; the frame is the world.** One tick for eight cars measured 0.72 ms on Greenfield and 0.59 ms on Pretzel Flyover: cars 0.36 to 0.41 ms (track progress 0.13, visuals 0.14, movement 0.01 to 0.04), AI 0.11, particles 0.06, track and pickups 0.04. With vsync off the same races ran at 80 to 100 frames a second (about 10 ms a frame) while other jobs loaded the machine; hiding the world took that to 2.3 ms, and hiding any single layer changed nothing that survived the noise. Measure on a quiet machine before attributing cost to a layer.
- **Scenery life is not a cost.** Greenfield has 28 groups and 91 agents (60 in view) and `Life.advance` takes 0.03 ms a frame. The per-tick beacon redraw, the tyre-mark wheel buffers (0.14 ms a frame for all visuals of eight cars) and the shop's per-frame rows are the same kind of microsecond.
- **The unit suite shares one physics space.** It runs inside the first frame, so `_drop`'s queued deletion left every earlier race's cars and walls in place; two new tests collided with cars from an earlier test until they switched collisions off (#123 frees races at once).
- **CI's unit job is at its limit.** On GitHub's runners main's serial unit step took 3:32 on `5a6ea70` and 4:12 on `0d3c88a`. On `3d77604` `timeout 300` killed it (run 48801501198, exit 124), and the sim, flow and export jobs never ran. One run of PR #104 (188 tests) hit the same limit, as did three runs of the MiniMax-M4 pass's pull requests (#111, #117 twice, #118) between 85 % and 92 % of the way through, although those trees passed locally in 2m45s to 4m40s. 44 tests take over a second each, 186 s of the 3 min 36 s serial run on the M4 Max. Almost all of that is building every circuit: `tests/unit.gd` has 93 `Track.new()` calls. With #83's sharding the unit step takes about 83 s on CI with eight shards, and 47 s locally with four. Main now runs the serial step with `timeout 600` (`9c6e1e6`), which is enough for it; #83 remains the better fix, and the budget will need raising again if more end-to-end cases are added before #83 lands.
- **The GLM review workflow still fails at startup for every pull request** ("This run likely failed because of a workflow file issue"), so none of the open pull requests has automated review comments. `zai-code-review.yml` ends in `startup_failure` with zero jobs, and the Actions permissions API answers 403 to the agent account. The cause (most likely an allowed-actions or workflow-approval policy) can only be checked by the owner under Settings → Actions. Until then, reviews come from helper models run by hand.
- **The Opus 5.5 pass** ran the compile check and the serial unit suite (187 tests, `failures=0`, 3 min 36 s on the M4 Max). It captured the full two-keyboard Horizon cup at 1280×720, and races with 1, 2, 3, 4, 6 and 8 players on eight circuits at 1280×800.

### Frame intervals on the graded build

A follow-up Mac run used a fresh process per circuit at 1280×800 on the M4 Max. The combined review patches were applied over `3d77604`. Default VSync and effects were on and eight autopilot seats shared the camera. Setup measures synchronous race construction. First draw includes setup. Frame intervals come from Godot's draw callbacks during race seconds 2–12.

| Circuit | Setup | First draw | Frame p50 | Frame p95 | Frame p99 | Max |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Tabletop Toys | 142 ms | 210 ms | 10.19 ms | 11.93 ms | 12.47 ms | 20.39 ms |
| Alpine Pass | 265 ms | 324 ms | 12.74 ms | 14.33 ms | 14.97 ms | 17.96 ms |
| Pretzel Flyover | 293 ms | 365 ms | 12.23 ms | 16.22 ms | 17.19 ms | 30.04 ms |

These single samples covered 797–1,081 frames with other machine work in progress. Pretzel's longer tail is a lead for the isolated profiling pass below. Platform presentation timing and the share of cost attributable to the hill compositor remain unmeasured. A separate nine-car results capture at 640×360 verified readable ninth-place status alongside points and prizes.

### Mid-race frame pacing, 11 December 2026

On an M4 Max with Godot 4.7.2 Compatibility, Pretzel Flyover slowed as the shared camera showed more moving cars. Across alternating 12-frame windows in the same race, hiding just the car models reduced the mean frame interval from 13.56 to 5.25 ms. Hiding all four particle layers gave 13.71 ms. A native sample showed the main thread spending time creating GPU buffers inside OpenGL draw calls. Each moving car had been submitting its visible body and wheel faces separately.

The table compares the original renderer at `9594d5d` with batching the solid faces between livery overlays. Each run used a fresh process, a 1280×720 window, VSync off, a fixed 60 Hz step, dummy audio, effects on and AI driving each player seat in Mayhem. Intervals are wall time between post-draw callbacks for the first 55 racing seconds, excluding setup and countdown. Each cell gives before → after for one run per revision.

| Circuit | Player seats | Median (ms) | p99 (ms) | Frames over 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Greenfield | 1 | 8.44 → 3.85 | 13.04 → 6.75 | 0 → 1 |
| Pretzel Flyover | 8 | 13.33 → 5.59 | 19.75 → 8.19 | 597 → 0 |
| Enchanted Wood | 8 | 13.47 → 6.41 | 17.87 → 10.57 | 444 → 2 |

The slowest 60-frame block on Pretzel averaged 18.37 ms before and 6.56 ms after. Individual outliers remain, and other workloads were running on this Mac. On a physical Steam Deck, release builds replayed the same 55 seconds of Pretzel Flyover in a private gamescope session with a 1280×720 headless output on the AMD GPU. Median frame time fell from 12.63 to 8.32 ms, p99 from 16.20 to 12.09 ms, and frames over 16.67 ms from 28 to 8. The worst individual frame stayed near 28 ms. Both platforms measured engine frame delivery. Display presentation remains unmeasured.

Run `godot --fixed-fps 60 res://tests/car_draw_calls.tscn` to check the submission cost independently of machine speed. In a separate 640×360 capture, all 108 cars at varied headings, grades and lifts rendered pixel-identically before and after batching.

### Implementation proposed in this review

Status at `7eabc76` (2026-12-11): none of the pull requests listed below is merged. Of this round's pull requests, only #87 (`4342ed5`) and #91 (`48d20f9`) are on main. A section marked "done by #N" describes what that open pull request does. Treat it as done only once the pull request merges, and re-check its entry then.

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

Its CI budget pull request (#126, `timeout 300` to `timeout 600`) was closed after the same change reached main as `9c6e1e6`. #117 and #118 had been stacked on it so that their unit step could finish; both were rebased on main afterwards and carry only their own change again.

The 2026-12-11 Opus 5.5 pass opened these pull requests. All except #83 branch from #83's commit `07ad7b4`, because without the sharding main's unit step overruns CI. They merge cleanly with #83 in either order. Reviews came from StepFun Step 5 through OpenCode in place of the failing GLM workflow, and each PR body records its review rounds.

- [Run the unit tests in parallel shards](https://github.com/L-K-M/RRSR/pull/83). `tests/unit.gd` accepts `-- --shard=K/N`, and each shard has its own garage file. `tests/unit.sh [N]` runs one shard per CPU (at most eight) and fails when a test fails or a shard stops without reporting. CI and `scripts/build.sh` use it under a 600 s ceiling.
- [Drive finished cars round a cool-down lap](https://github.com/L-K-M/RRSR/pull/84). A finished car used to brake to a stop on the racing line just past the finish, then reverse for the rest of the race, still solid. Rockets, seekers, blasts and trains still hit it. It now cruises at 55 % under a computer driver, its own or a new seeded one for a human. It collides only with walls, is drawn at 60 % alpha, and takes no pads or pickups. Weapons, trains, crossings and the catch-up target skip it, and a finished car that lands in the water goes back on the road undamaged.
- [Keep the resume key from firing a weapon](https://github.com/L-K-M/RRSR/pull/86). SPACE (WASD), and L and K (arrows), are both pause-menu keys and weapon keys, so resuming fired a rocket or dropped a mine. `Car.hold_inputs()` treats held controls as already pressed on the first step after `HUD._resume()`.
- [Settle cup ties by countback](https://github.com/L-K-M/RRSR/pull/102). `Driver.places` records every race. One comparator orders by points, then countback (wins, then seconds and so on), then the better place in the latest race both drove, then the field order. It decides the standings, champion, prize car and podium, and the grid in reverse.
- [Ask before quitting a cup from the pause menu](https://github.com/L-K-M/RRSR/pull/112). QUIT TO TITLE in a cup race asks QUIT THE CUP? and says what is lost and that won cars stay. KEEP RACING is selected first. A quick race still leaves at once.
- [Sell shop ammunition with LEFT, not with B](https://github.com/L-K-M/RRSR/pull/115). Before, `back` (ESC, Q, BACKSPACE, K, pad B) sold the highlighted ammunition at half price. Ammunition lines are now a stepper: RIGHT or A buys, LEFT sells, and an empty line says NONE TO SELL. B only steps out of READY. Touch is unchanged.
- [Add a fullscreen shortcut and save Options on change](https://github.com/L-K-M/RRSR/pull/122). F11 and Control-Command-F call `Game.set_fullscreen()`, the same function as the Options row. Alt+Enter is left out because ENTER is the arrow layout's accept. Options saves after every change, so quitting from Options no longer loses a change.
- [Add a COMPUTER DRIVERS difficulty option](https://github.com/L-K-M/RRSR/pull/125). `Game.DriverLevel` EASY, NORMAL or HARD. EASY drivers hold their throttle to 85 % of top speed, except within 260 px of a gap or a jump. HARD adds 0.04 skill. Aggression scales by 0.7, 1 or 1.15. In all-computer two-lap races on all 19 circuits, EASY's mean finishing time was 6.1 % above NORMAL's and HARD's 1.9 % below. The first version lowered EASY skill instead, which left a damaged slow car looping at Pretzel Flyover's drop jump (see below). The seeded draws are the same at every level, NORMAL reproduces today's field exactly, and the level applies when a field is made, so it never changes a cup in progress.

It closed [Fit How to Play above its BACK row](https://github.com/L-K-M/RRSR/pull/119) as a duplicate of `48d20f9` (#91). It left out two items. A staged podium waits for #97, which reworks that screen, and is folded into the podium idea below. The focus-loss pause is already #90.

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

`shop.gd` uses a two-tap purchase for most rows. Give the car browser a visible Back control and keep row hit areas aligned with what the shop draws. Make item resale a distinct action with its price visible before input. Verify header taps, first and last visible rows, a scrolled panel, and all of the browser edges at phone size. #115 does this for keyboards and pads: B no longer sells, LEFT sells one and RIGHT buys one. Touch has never had a way to sell, because its `back` is the Android Back gesture. A touch resale control is still needed.

### Reconcile the old licence rules with the current cup format

`DESIGN.md` and the current cup test guarantee a start in every round even after poor finishes. Nothing in gameplay ever writes `Driver.out` or spends `licence`, so the shop's NEW LICENCE row and `can_buy_licence` are dead branches (only tests reach them). PR #60 already removed the last misleading surface — `Game.qualify_count()` and the gold/red half-field HUD place colours; places 1-3 are gold (the podium that wins cars), the rest plain ink. Remaining: trace live writers of `Driver.out` and the licence fields, their effects on the grid and shop buy-back, and any saved-data dependencies; decide which dormant branches can be retired together. Verify a last-place human reaches round four. `Driver.car_value()` is likewise unused and can go with the licence fields.

### Settle cup ties explicitly

A results marker for unfinished racers is tracked above. Before any fix, level points kept the field's order, which put every player ahead of every computer driver (probed: every driver on 10 points came out players first, on every call). For equal cup points, specify whether race wins, best finishes or a shared place decide the champion. Use the same rule in standings, podium and the prize-car award. Cover a two-way tie and an AI/human tie, including the last round. Done by #101: `Game.standings()` now sorts by points, then money, then the better last place (a driver who has not raced sorts last among ties), then name, with `test_standings_tiebreak`. Still open: the champion rule beyond that (race wins vs shared place) and its tests.

#102 offers the motorsport count-back (most wins, then most podiums, then the better finish in the latest race); the MiniMax-M4 pass wrote the same rule as #113 and closed it as a duplicate. Pick one, record it in DESIGN.md and the README, and say so on the standings screen when a tie was broken.

The first grid currently shuffles from `42 + series`, so a Quick Race with the same player count keeps assigning the same slots. Treat grid variety as a separate rule change. If repeats call for variety, derive the running seed per session and expose a fixed seed to simulation tests. Keep post-race standings and grid reversal consistent with the chosen tie rule.

### Decide whether swapping cars is a free repair

`shop.gd _buy_car` sets `d.damage = 0` on any purchase. The price is `max(0, new - 0.6 * old)`, so a swap between two cars of the same price costs 40 % of that price, not nothing; it is free only when the new car costs 60 % of the old one or less. The real quirk is a cheap full repair by downgrading to a cheaper car, which bypasses the REPAIR row. Either accept it as "a traded-in car arrives undamaged" and price the swap accordingly, or carry damage over and leave repair to the shop. Balance decision, not a crash; record the choice in DESIGN.md.

### Decide whether a stale hit still earns wreck credit

`Car._wreck()` credits `last_hit_by` however long ago the hit was: a light touch ten seconds before a car wrecks on a wall gives the other driver the "most wrecks caused" bonus and a `WRECKED BY` line (probed). Only the takedown turbo needs the three-second window, and `test_takedown_turbo_rewards_recent_hits` asserts the present rule ("stale contact awarded turbo or lost wreck credit"). Decide whether the bonus and the message should use the same window as the turbo; if so, change the test and the wording in DESIGN.md together. The same count feeds the steward's `YOU WRECKED %d CARS OUT THERE` question in the press room, which can fine the driver. A concrete rule: `Car._wreck()` credits `last_hit_by` only within `TAKEDOWN_WINDOW` (or a slightly longer credit window), and otherwise reports a crash with no `BY`. Tests: a wreck inside the window credits the attacker and prints `WRECKED BY`, and one after it credits nobody.

### Reproduce a late results transition

`Race._end()` waits 0.6 s before opening Results. Test whether a scene change, a detached race or a synchronous `race_over` listener can leave a pending transition that opens Results over a newer scene. Reproduce through the scene lifecycle before adding a guard. Verify race awards are applied once and normal finishes still reach Results.

### Make menu actions audible across devices

Compare `Screen.nav()` with mouse selection in Title, Select, Options, Garage and Shop, and with the pause menu and Shop Ready action. Play the existing move and select sounds when a real action happens, including pointer taps. Keep unavailable actions quiet and ensure an action with more than one input event still plays once.

### Show settings for the available input devices

Options always displays Touch Auto Gas. Verify touch detection on a touchscreen desktop, the phone during fold/unfold, and the web export before removing the row from keyboard or pad-only sessions. Build visible rows and input actions from the same list so hiding a setting never shifts another action onto its label.

### Save settings on every change (proposed by #122)

`Game.save_settings()` runs only when Options is left via BACK, so toggling FULLSCREEN or a volume and then quitting the app (window close, QUIT) loses the change. Save on change (or on quit) and keep the wrong-type guards from `test_settings_type_check`. #122 saves after every Options change and after the fullscreen shortcut, and lets tests point `Game.settings_path` at a scratch file.

### Decide what RESTART RACE resets

The pause menu's RESTART RACE restores the starting ammo (`Race._restore_starting_ammo`) but keeps the damage the cars accumulated in the aborted attempt. Decide whether a restart also returns damage to the grid state, and record the choice in DESIGN.md.

### Shorten the stuck-race stall guard

`Race._check_end()` ends a race only at `clock > laps * 150.0` — 22.5 minutes at 9 laps. Consider a shorter guard or a "no human has made progress in N seconds" rule; the FINISH_WAIT path after all humans finish is fine.

### Give the last finisher a moment, or drop the dead timer

In `Race._check_end()`, `end_timer = FINISH_WAIT if finish_order.size() < cars.size() else 1.5`. The 1.5 s branch can never run: it is chosen only when every car has finished, and the next line ends the race on that same condition. So when the last car crosses, Results open after `_end()`'s 0.6 s, and the final finisher's crossing and the "P2 FINISHED" banner barely show. The cool-down lap in #84 makes a short wait worthwhile. Decide whether the last finish deserves the 1.5 s (end on `end_timer` alone once it is set), or delete the branch. Test that a human finishing last still reaches Results, and how long it takes.

### Make the train hit box match the drawn train

`Track._tick_trains()` hits a car between `head + 20` and `head - (cars + 1) * 44 - 20` along the line. The train draws `cars + 1` bodies 40 px long at 44 px spacing, so its tail is at `head - cars * 44 - 20`. The hit box runs one whole carriage (44 px) past the visible tail. A car that crosses just behind the last carriage is hit by nothing visible: 60 damage and a 240 px/s shove. The same length makes `blocks_shot()` stop a rocket at the invisible carriage. `_train_near()` also keeps a crossing busy for one more carriage, which is a harmless margin for respawns and waiting drivers. Give collision and shots one shared tail helper. Add a regression test: a car just behind the drawn tail is not hit, a rocket fired through that gap flies on, and a car on the last carriage is hit.

### Keep respawned cars apart

`Car._respawn()` puts a wrecked car at `Track.safe_respawn(offset - 70)` and restores its car collisions at once. Neither it nor `Track.respawn_clear()` (which avoids gaps, gates and busy crossings) looks for other cars. Two cars wrecked together (a mine, a pile-up, the same water gap) come back on the same spot. In a helper's probe, two cars wrecked in the same gap respawned at the same point and were still 1 px apart after a second of driving. A car can also land on one driving past. Stagger respawns sideways or backwards when the spot is taken. Alternatively, keep a respawned car off the car layer until it no longer overlaps anything. Test two simultaneous wrecks at one offset, on the ground and on a bridge deck.

### Stop computer drivers firing a seeker when they meant to boost

`AIDriver._weapons()` presses ITEM whenever it holds boost ammo on a straight. It never checks `car.boost_timer`. `Car._handle_weapons()` boosts only when `boost_timer <= 0`, and otherwise falls through to a seeker, then oil. So a computer driver that is already boosting fires a homing rocket or drops oil it never chose to (probe: `boost_timer = 1.0` with boost, homing and oil held fired a homing rocket). Skip the ITEM press while `boost_timer > 0`. Keep the AI's other weapon choices unchanged, and check the sim's finish times.

### Hit long cars at their ends

`Weapon.step()` counts a hit when `position.distance_to(car.global_position) < radius + car.size.x * 0.6`. That is a circle sized by the car's width, about 13 to 15 px. A GT body is 14 × 34, so a rocket that strikes its nose or tail corners passes through. Coupes and saloons (14 × 30) lose part of their ends the same way. The limousine (12 × 40) and streamliner (11 × 40) are worst: the circle is about 12 px against a half-length of 20 px. In a helper's probe, a rocket crossing a limousine's bonnet 14 px from its centre did no damage. Test the rocket against the car's oriented rectangle grown by the rocket radius. Mines and blasts stay round. Probe straight, glancing and corner hits on a hatchback and a GT before and after.

### Rescale the pad triggers like the stick (no longer needed after #128)

`Devices.read()` used to pass the raw trigger value once it exceeded 0.08, so a worn trigger resting at 0.1 crept throttle or brake. #128 moved pads to the classic kart layout (A gas, B brake), and the triggers no longer drive the car, so there is nothing left to rescale.

### Signal every place a railway crosses the road

`Track._build_train()` runs each railway `bounds.size.length() * 0.6` each way from its crossing, across the whole map, and draws the sleepers end to end. `Track._tick_trains()` hits any car on that line. Only the crossing at `tr.at` has lamps, and only there do computer drivers wait and `respawn_clear()` look for trains. So where the line passes over another stretch of road, a train runs through traffic with no warning. A probe on 2026-12-11 recorded the location of every train hit in two-lap all-computer races. On Alpine Pass (`frostbite`, 1 hit) and Ember Abyss (`inferno_caldera`, 3 hits), every hit was 355 to 945 px from the signalled crossing, at points 473 to 2,639 px along the lap from it. A track-data audit flagged the line crossing a second stretch of road on seven circuits: `frostbite`, `red_mesa`, `inferno_caldera`, `kitchen_chaos`, `clockwork`, `sunset_harbor` and `storm_spire`. It also found a boost pad (`kitchen_chaos` pad 1, at 0.744 of the lap) and a pickup box (`clockwork` box 5, at 0.514) lying on the rails. There are two fixes:

- End each line before it meets another road (tunnel mouths or the map edge).
- Find every place the line crosses the road, then light each one, make the AI wait there and have `respawn_clear()` check it.

Make the sim report train hits away from a signalled crossing and expect none.

### Decide which side of a bend computer drivers aim for

`AIDriver.line()` is documented as aiming for "the inside of a bend", but it returns the outside. `bend_ahead()` is positive for a right-hander (Godot's y-down `angle_to`), positive lateral is to the right (`Track.right_at()`), and `line()` computes `lane - signf(bend) * …`, which aims left on a right-hander. A helper's probe saw `bend 0.517 → want −0.465` on a right-hander. `tyre_marks.gd` lays its rubber along the same line, so the rubber also sits on the outside. Turning in from the outside is a valid line, so either fix the comment, or flip the sign and re-tune. Before choosing, compare all-circuit sim times, wrecks and drift entries with the sign flipped, and check that the rubber lines still look right.

### Keep a damaged slow car from looping at Pretzel Flyover's drop jump

Damage cuts top speed by up to 30 % (`1 - 0.3 * clamp((damage - 40) / 60)`), and computer drivers never repair during a race. A car that takes off from Pretzel Flyover's elevated ramp below roughly 160 px/s falls through the opening onto the road below (lap offset 1472) and must drive most of the lap again, on every lap. The first version of #125 found this: an EASY computer car (skill 0.747, top speed 214) reached 95 % damage after a wreck and later hits. It then ran at 155 px/s on level road and fell from the bridge on every lap (probed). At NORMAL the slowest quick-race car is skill 0.81 in the slowest D-class body (258.6), which is 209 px/s and about 152 px/s near 95 % damage. So the same loop is possible, although no sim run has shown it. Options:

- Give the drop ramp enough hang time to clear the opening above a floor speed.
- Let a car that has fallen through twice in a row take the next jump at a guaranteed speed.

Test a damaged slow car on the ramp, and check that every circuit's sim results are unchanged when no car falls.

### Check the track-data audit flags

A scratch audit of all 19 circuits (2026-12-11) printed these heuristic flags, not yet confirmed:

- Course landmarks that may not have been placed: `frostbite` snowrock (0.640); `kitchen_chaos` toaster (0.207), plate (0.300) and board (0.550); `tabletop_toys` block castles (0.220 and 0.675); `giant_garden` boulder (0.540); `clockwork` gear train (0.470) and pipes (0.780). The audit looked for a fixture of that kind within 120 px of the expected spot, so one placed further out would also be flagged.
- `giant_garden` patch 2 is dirt on a dirt road (0.850), so it has no effect.
- `lunar_loop` sand sections 1 (0.000 to 0.043) and 2 (0.973 to 1.000) overlap across the start line, and three samples there read concrete inside the sand.

Check each in the track builder and a capture before changing data.

### Close small interface gaps

- The join screen's `PRESS A` prompt blinks off half the time, so an empty seat looks dead. Pulse its colour instead.
- A touch player in seat four gets the bottom-right HUD panel (492..636 x 293..356 at 640x360) directly under the touch buttons. Rare, since touch usually joins first, but the two layers fight.
- `Devices.touch_active` is written by the touch overlay and never read. `Devices`' `signal joined` is never emitted or connected (the join screen polls `Devices.list()`), and `Car.hits` is declared and never incremented. Remove all three, or wire them up if a listener needs them.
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

A per-step probe on the M4 Max (headless, 2026-12-11, `3d77604`) put `Track.build()` at 65 ms on Photon Skyway and 244 ms on Ember Abyss. Summed over all 19 circuits, the largest steps were:

| Step | Time |
| --- | ---: |
| Terrain relief | 789 ms |
| Wall planning | 669 ms |
| Wall drawing | 307 ms |
| Scenery | 249 ms |
| Tyre marks | 239 ms |
| Surface dressing | 209 ms |
| Life | 190 ms |

A separate cold and warm run built all 19 circuits in 3.23 s and 3.08 s, so the cost is the work itself, not first-use loading: caching results would help, warming up would not. #98 and #100 target the wall and road-survey shares. The build runs at every race start, every time the title opens (its demo race), and again whenever the demo race ends, so on a phone each visit likely freezes the screen for a noticeable fraction of a second. Options, cheapest first:

- Start the demo after the menu's first frame.
- Keep one demo race alive across the title's sub-screens.
- Cache the deterministic parts of a build per circuit (terrain relief first), keyed by circuit and settings.

Measure on the Mate XT before choosing.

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

Per-player panels still name pad buttons to keyboard players. The car picker shows `A: PICK` (`cars.gd`), and the shop shows `READY (B: BACK)` and `A: BUY  B: BACK` in the car browser (`shop.gd`). A WASD player confirms with SPACE and backs out with ESC or Q; an arrows player uses ENTER and BACKSPACE. Add one helper, `Devices.glyph(device, action)`, that returns `A`, `B` or `START` for pads, `SPACE`, `ESC` or `TAB` for WASD, `ENTER`, `BKSP` or `P` for arrows, and `TAP` for touch. Use it for every per-player hint, the join cards included (#82). Check that the longest label fits the compact eight-seat panels.

### Give quick-race hosts a better track and rules picker

Start with the existing minimap route geometry and one larger preview of the highlighted course. Include the meaningful choice for a first-timer, such as “timed gate cuts the last turn,” and a count of laps and entrants. Add dedicated pad and keyboard page jumps alongside pointer pagination and retain up/down navigation across page boundaries. Keep current rules above the circuit choice. Validate all three rules on a shorter last page. Derive the preview from route geometry without building the full track. Surface and hazard labels should explain choices such as snow grip, a train crossing or a low-gravity jump. Existing rematch and remembered-circuit proposals can reuse this picker.

### Test semantic controls and reduced motion on macOS

`Screen` draws nearly every menu and its hit targets on one Control. Prototype real focusable controls with the same pixel styling in Options first, retaining shared keyboard, pad and touch input. Check keyboard focus order and whether the platform exposes button names and values to VoiceOver on the shipped Godot build. Provide a static-menu option that freezes scroll and attract motion while preserving all text. Separately check standard macOS window behavior and Settings access, including Command-comma, focus loss during a race, reopening windowed mode and resizing on a Retina display. Keep native affordances at the window boundary and original game styling in the viewport. Prototype integer-scale window presets alongside reversible fullscreen changes. Measure click targets and text at 1×/2× and a fractional Retina resize. #90 pauses on focus loss; verify on a physical Mac that it requires an explicit resume and that resuming does not fire a weapon (#86 stops the keyboard resume keys from firing). Include camera shake in the reduced-motion setting.

Verify that the existing Effects bus controls engine loops, zero mutes music and effects, and step sizes are usable on keyboard, pad and touch. When Settings becomes available during a race, preserve pause ownership.

#117 adds a pointer hover highlight and pointing-hand cursor that leave the selection alone; verify with a real mouse on a Mac that it never moves the keyboard or pad focus and does not linger after a touch. Add visible Back and Continue actions to lobby, car choice and circuit selection as needed; a desktop click must never silently claim the touch seat. Use Control-Command-F for fullscreen if Godot receives the event cleanly. #122 adds it, with F11 elsewhere. Verify on a physical Mac that the key reaches the game and that the window and the saved setting agree afterwards. Restore the last valid window size on the current display. Prototype quick settings for volume, minimap and effects inside the existing pause overlay. Measure a short transition fade only after reducing track-build stalls, and skip it with reduced motion.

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

Today any key on the Quick Race results goes to the title, and the group has to rejoin, choose rules, circuit and cars again. The title's demo race also calls `Game.start_quick()` on the real session, which overwrites `quick_track` with the demo's random circuit and resets `quick_rules` to CLASSIC. So a rematch and a remembered circuit both need the private demo field from "Make the title interactive" first. Tests: RACE AGAIN keeps seats and cars and resets ammo and damage, and the circuit picker opens on the last circuit and rules.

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

Two one-line settings: store the last Quick Race circuit and rules like `Garage.last_pick` for cars, and store a per-slot player name on the join screen (replacing PLAYER 1..8 in labels, standings and the press room). Both are `user://` config entries with the same wrong-type guards the settings loader already has.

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

### Show what each weapon button will fire

`Car._handle_weapons()` picks by fixed priority:

- FIRE shoots rockets, and seekers only when no rockets are left.
- MINE drops mines, then oil.
- ITEM boosts if the car is not already boosting, then fires a seeker, then drops oil.

Nothing on screen says what a press will do, and a player holding rockets cannot save a seeker for the right moment. Start with a readout. A pure `Car.planned_action(button)` would be shared by `_handle_weapons()` and a compact panel line such as `FIRE>ROCKET  ITEM>BOOST`. A real choice would need per-driver preferences in `Driver` (default: today's order) and an input to cycle them. No device has an obvious spare button, so prototype the readout first. Tests: every loadout, an empty type, ITEM while boosting, and the AI unchanged.

### Warn a driver when a seeker locks on

`Weapon.step()` re-picks a homing rocket's target every tick: the nearest active car within 420 px, inside 1.1 rad of its heading, on its level. It keeps that choice in a local variable. Store it on the weapon and flash `INCOMING` in the target's panel when the target is a human. Add an edge arrow toward the rocket when it is off screen, and optionally a quiet beep when the lock starts. Keep it in the HUD, with `test_effects_do_not_change_race` green. Check bridge levels (no warning across them), a wall between rocket and car, and a shooter wrecked before impact.

### Show wrecks caused in each driver's panel

`Car.wrecks_caused` and `Car.wrecks` are counted all race, but a player sees them only at the end (MOST WRECKS CAUSED) or in the passing message feed. A compact count in each human's panel makes the brawl readable while it happens. Keep the feed, and label the number for what it counts: attribution is `last_hit_by`, so settle the stale-credit item above first. Check the compact eight-seat panels at 640×360.

### Show the drift charge in each driver's panel

Drift tiers (`Car.DRIFT_TIERS`, 0.55, 1.5 and 2.4 s of charge, for boosts of 0.45, 0.85 and 1.3 s) show only as sparks at the rear wheels. At the far zoom or behind another car they are easy to lose. While `drift_dir != 0`, draw a thin bar with tier pips in the spark colours, with pips only in compact panels. Optionally flash DRIFT LOST when a charged drift is cancelled. Charge speed varies with steering and surface, so do not present the bar as time.

### Rumble for the good moments too

`Devices.rumble` fires for joins, shop purchases, explosions, the victim of a wreck and bumps. Pickups, the attacker's takedown, turbo, drift and landing boosts, and a good launch are silent in the hands. Add short, low pulses for human drivers through the existing `Car.fired` and pickup signals. Respect the RUMBLE setting and cap overlapping pulses so an eight-player scrap does not saturate the motors. Test on a pad, on the phone, and with RUMBLE off.

### More small additions

- **Print the fastest speed of the race.** Record each car's top speed and add `TOP SPEED 318: P2` to the results notes; later a bonus. It fills the empty lower half of the results screen with something to argue about.
- **Podium confetti** in chunky pixels. The podium is the one screen with room for a little celebration. Stage it over about three seconds: third, then second, then the winner rise in, and the trophy drops onto the top block with a glint. Then seeded confetti in the players' colours falls for a few seconds. Build on #97's legible podium, keep the text readable throughout, and let any input skip the reveal.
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
- The Opus 5.5 pass (2026-12-11, `3d77604`) split the source among six helper reviews: race simulation (GLM 5.4), track builder (GLM 5.3), rendering (GLM 5.3), flow and menus (StepFun Step 5), input, HUD and build (Mistral Large 4), and design ideas (Seaglass). Each bug was given to a second helper to refute, then re-read against the code. Its probes:
  - A one-lap Greenfield race: the winner finished at 23.98 s, went from 231 to −36 px/s within a second, reversed for the rest of the race, and was off the track three seconds after finishing (#84).
  - Holding SPACE across pause and resume fired a rocket (#86).
  - On the base commit, a human with no wins took a title on equal points from a computer driver with one win (#102).

  Checked and not a problem: a helper claimed that every export ships the 195 MB `art/raw` source tree because no preset excludes it. `art/.gdignore` already keeps Godot from importing or exporting anything under `art/`.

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
