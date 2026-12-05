# Changelog

## Unreleased

- Tracks may cross themselves: both roads stay open at the crossing, warning lamps flash when traffic is
  coming on the other road, and cars keep to their own road through it. New track: Scissor Junction, a
  lopsided figure of eight, in every series.
- Bridges: a raised stretch of road can pass over the track. Cars above and below do not collide, the
  deck hides the cars under it, and weapons, blasts and oil stay on their level. New track: Pretzel
  Flyover, a three-lobed knot with a flyover and two crossings, in the Pro and Ace series.
- Boost pads: two per track, on the inside of corners, before the water jump, before a crossing and on
  the bridge. Bolder computer drivers take their line.
- docs/TRACK_DESIGN.md: research on what makes races and tracks fun, and the plan for track features.

- `scripts/build.sh` finds Godot outside PATH (`GODOT_BIN`, `/Applications/Godot*.app`)
  and `--install android` (or `--install` with `ANDROID_SERIAL` set) installs the
  debug APK on a phone with adb.

## 0.1.0

- Initial playable RRSR implementation with season racing, shops, weapons,
  press interviews and one-screen multiplayer for up to four players.
- 108 original cars in five classes, a persistent garage collection, trading
  and prize cars.
- Title logo, app icons, original pixel-art assets, tracker-style music,
  sound effects and a licensed pixel font.
- CI compile checks, unit tests, headless race simulation, menu-flow testing,
  multi-platform exports and tag-triggered GitHub releases.
