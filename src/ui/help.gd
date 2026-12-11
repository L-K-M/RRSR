extends Screen
## How to play, from choosing a race to driving and making a pit stop.

const COLUMNS := [
	[
		["RACE FORMAT",
			"Quick Race plays one circuit.",
			"A Cup runs four races. Everyone",
			"starts every round. Most points wins.",
			"Up to 8 players share one screen."],
		["CONTROLS",
			"Pad: stick / D-pad steers",
			"RT / A gas, LT / B brake, LB drift",
			"X fire, Y mine, RB / R3 item",
			"Start pauses",
			"",
			"WASD: A/D steer, W gas, S brake",
			"Space fire, C mine, V item",
			"Left Shift drifts, Esc pauses",
			"",
			"Arrows: Left/Right steer",
			"Up gas, Down brake, L fire, K mine",
			"J item, Right Shift drift, P pause",
			"",
			"Touch: steer with your left thumb.",
			"Buttons control gas, brake and weapons."],
	],
	[
		["START AND DRIFT",
			"Wait for green, then press the gas",
			"for a boost. With auto gas, hold the",
			"brake through red and release on green.",
			"At speed, hold drift and steer.",
			"Sparks go blue, orange, violet.",
			"Release drift for a boost."],
		["WEAPONS AND BOOSTS",
			"Fire rockets ahead. Drop mines or oil",
			"behind. Use Item for turbo or a seeker.",
			"Beacons show their supplies.",
			"Pads, takedowns and clean landings",
			"can all give you a burst of speed."],
		["CAMERA",
			"The camera zooms as the pack spreads.",
			"After 3 seconds offscreen, you rejoin",
			"behind the pack."],
		["BETWEEN CUP RACES",
			"Press answers can earn cash or a fine.",
			"Buy repairs, ammo, parts and trade-in",
			"cars at the shop."],
	],
]

const CONTENT_WIDTH := 590.0
const COLUMN_STEP := 295.0
const LINE_STEP := 12.0


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var tapped := take_tap() >= 0
	if t > 0.3 and (tapped or Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("back") != ""):
		Game.goto("ui/title")


func _draw_screen(size: Vector2) -> void:
	title("HOW TO PLAY", 24)
	var x := floorf((size.x - CONTENT_WIDTH) / 2.0)
	panel(Rect2(x, 37, CONTENT_WIDTH, 287))
	for column in COLUMNS:
		var y := 54.0
		for section in column:
			for i in section.size():
				UI.text(self, Vector2(x + 12, y), section[i], UI.S, UI.GOLD if i == 0 else UI.INK)
				y += LINE_STEP
			y += 4.0
		x += COLUMN_STEP
	_rows = menu(["BACK"], 0, size.y - 25.0)
