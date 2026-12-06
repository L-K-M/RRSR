# Changelog

## Unreleased

- Scenery has height: buildings show their walls, trees their crowns, and
  both lean away from the camera as it passes; landmarks lean too, and the
  sky under the cloud roads drifts behind them. Scenery is denser and closer
  to the track, with grandstands at the start and tyre stacks at sharp bends.
- Cars can leave the road: the walls stand back from the verge where there is
  room, and the runoff slows every car (off-road cars less). Ten tracks have
  new dirt or sand sections, some only on the inside line of a bend.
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
