# Track design: what makes a race fun

Research notes and the plan that follows from them. DESIGN.md is the specification; this file explains why
the tracks are built the way they are and what to add next. Everything here is about mechanics and layout.
No track, name or art from an existing game is copied.

## What the research says

1. **Racing against people, not the clock.** In kart racers and top-down combat racers, the fun comes from
   being near other cars: overtakes, ramming, weapons, a crash in front of you. Tracks and rules should keep
   cars meeting each other. Catch-up works best when the player can see and use it (items, routes, a
   respawn next to the pack). Hidden speed boosts for computer drivers feel like cheating when players notice
   them ([Game Developer, "Rubber-banding as a design requirement"][rubber]; the Sonic Racing developers
   describe item-based catch-up instead of rubber-banding ([Automaton][sonic])).
2. **Shared space creates stories.** Real figure-of-eight racing exists because the crossover makes crashes
   likely ([Wikipedia][fig8]). A road that crosses itself, a train, a gate or a bridge over the road is a
   place where things happen to other cars, not just to you.
3. **Readable before surprising.** The road must contrast with what is off it. The more surprising a hazard,
   the clearer it must be. Never put an obstacle where it is only visible as you hit it, especially a
   moving one ([SuperTuxKart, gameplay fundamentals][stk1]).
4. **Rhythm.** Mix easy and tricky sections, so there is room to use a boost, fire, or recover. Put easier
   corners before tight ones and make compound corners tighten progressively. Give each corner a clear entry
   and exit so players can learn the lap ([Game Developer, "A rational approach to racing game track
   design"][rational]; [Magnopus][magnopus]).
5. **Choices with a price.** Alternative routes and shortcuts should carry risk (water, a narrow line,
   rough ground) or be slower but easier, and stay within about one second of the main line, never more
   than two. Reward players who try something unusual ([SuperTuxKart][stk1], [advanced design][stk2]).
6. **Jumps.** Jumps everyone must clear need a straight run-up and a wide landing, or a guaranteed speed.
   Optional jumps should pay off, for example by cutting a corner ([SuperTuxKart, advanced design][stk2]).
7. **A signature moment per track.** A bridge, a crossing, a vista or a set piece makes a track memorable.
   Keep these few and spaced out so each one counts ([Magnopus][magnopus]).
8. **Lap length.** About 40 to 70 seconds per clean lap suits 3D kart racers ([SuperTuxKart][stk1]). Our
   laps are 20 to 35 seconds over four laps, which suits a shared screen where the pack must stay together.

## What RRSR does with it

| Idea | In the game |
| --- | --- |
| Cars meet each other | Up to eight cars, ramming and weapons; laggards come back next to the pack |
| Shared-space hazards | Level crossings with trains, timed gates, **crossings where the road crosses itself** |
| Readable hazards | Flashing lights at train crossings and gates; **warning lamps at crossings** that flash when traffic is coming on the other road |
| Jumps | Ramps and water gaps, with a safe respawn past a gap |
| A signature moment | **Bridges** that carry the road over itself |
| The brave line pays | **Boost pads** on the inside of corners and before jumps |
| Surfaces | Dirt, sand, ice, snow, oil and unpaved sections, with off-road cars; a slow runoff before the walls |

### Crossings (done)

A track whose centre line crosses itself gets a crossing at road level: both roads stay open, the walls and
kerbs stop at the other road, and a yellow box marks the shared square. Around it the walls hug the verge (no
runoff), so the corners close up. Each approach has a warning lamp that flashes when cars are coming on the other
road. Careful computer drivers lift off when it flashes; aggressive
ones go for the gap. Nobody is put back on the road inside a crossing.

The crossing only matters if cars arrive there at the same time. With two equal loops, cars meet only when
they are half a lap apart, which is rare. **Scissor Junction** has a big fast loop and a small tight one, so
the leaders cut across the back of the field once it has spread by about a third of a lap. In a two-lap
computer race this gave several seconds of meetings at the crossing, where equal loops gave none.

### Bridges (done)

A bridge raises a stretch of road to a second level. Where it passes over the track, cars on top and cars
underneath do not collide, the deck and its shadow hide the cars below, and weapons, blasts, dust and oil stay
on the level they were used on. **Pretzel Flyover** is a three-lobed knot with three meetings: the first, just
after the start, is a flyover; the other two are crossings at road level. It is a quick-race circuit.

### Boost pads (done)

A pad is a short chevron strip on one line of the road that gives 0.9 s of boost: on the inside of a tight corner
(hard to hit at speed), the run-up to a jump, the approach to a gate or a crossing, or the bridge. Every track has
two. Bolder computer drivers steer for a pad; in a two-lap sim with eight cars they drove onto one 16 to 26 times
out of the 32 possible passes per track, a pad that tops up a boost already running included.

## Next

In order of value for the effort:

1. **Shortcuts and split routes** with a price: a narrow path past water, a rough-surface cut that suits
   off-road cars, a gate that is only sometimes open.
2. **Pickups on risky lines.** Supply pickups are on the track now; putting some on the riskier lines, and
   tying them into the shop economy, would give players behind something to aim for.
3. **Variety within a lap:** chicanes, a long straight for weapons, a hairpin for ramming. Width changes and
   unpaved sections are in.

## Checklist for a new track

- One signature moment (crossing, bridge, train, gate) and no more than three hazards in a lap.
- The road contrasts with the verge and ground, and every hazard is visible before it matters.
- A straight before every jump, and room after every hazard to recover.
- An easy stretch where boosts and rockets are useful.
- Two boost pads on the riskier lines, on plain road (`test_boost_pads_lie_on_clear_road` checks this).
- A crossing or flyover closes a loop of at least about 630 px of road either way round (more on a wider road), so
  that cars keep to their own road through it; building the track reports a shorter loop.
- Check meetings and wrecks in the headless sim (`crossing_meet_ticks`, `train_hits`, `wrecks`), and look
  at a 2-player screenshot of each feature.

[rubber]: https://gamedeveloper.com/design/rubber-banding-as-a-design-requirement
[sonic]: https://automaton-media.com/en/interviews/sonic-racing-crossworlds-is-like-a-party-game-on-the-outside-but-tuned-like-a-fully-skill-based-racing-game-on-the-inside-developers-say/
[fig8]: https://en.wikipedia.org/wiki/Figure_8_racing
[stk1]: https://supertuxkart.net/Making_Tracks:_Gameplay_Fundamentals
[stk2]: https://supertuxkart.net/Making_Tracks:_Advanced_Gameplay_Design
[rational]: https://gamedeveloper.com/design/a-rational-approach-to-racing-game-track-design
[magnopus]: https://www.magnopus.com/blog/the-art-of-designing-a-memorable-race-track
