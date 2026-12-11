extends Screen
## How to play: goal, controls for every device, drifting, weapons, and what happens between races.

## [text, colour]; header lines are gold. Lines are wrapped well inside the 640-wide view.
## The layout keeps the last line clear of the BACK row at 640x360, the smallest view the game uses.
const TOP_Y := 38.0
const LINE_H := 10.0
const HEAD_GAP := 2.0      ## a little air before each section header
const PAD_X := 12.0
const LINES := [
	["GOAL", UI.GOLD],
	["RACE CUPS OF FOUR CIRCUITS - EVERYONE RACES EVERY ROUND;", UI.INK],
	["MOST POINTS WINS. QUICK RACE: ANY CIRCUIT. 8 PLAYERS, ONE SCREEN.", UI.INK],
	["CONTROLS", UI.GOLD],
	["PAD: STICK/DPAD STEER - RT/A GAS - LT/B BRAKE - X FIRE - Y MINE", UI.INK],
	["     LB/RIGHT STICK PRESS ITEM/BOOST - RB DRIFT - START PAUSE", UI.INK],
	["WASD: W/S GAS BRAKE - A/D STEER - SPACE FIRE - C MINE - V ITEM", UI.INK],
	["     LEFT SHIFT DRIFT - ESC PAUSE", UI.INK],
	["ARROWS: UP/DOWN GAS BRAKE - LEFT/RIGHT STEER - L FIRE - K MINE", UI.INK],
	["       J ITEM - RIGHT SHIFT DRIFT - P PAUSE", UI.INK],
	["TOUCH: LEFT THUMB STEERS; BUTTONS FIRE MINE ITEM DRIFT BRAKE", UI.INK],
	["STANDING START: GAS UP WITHIN 0.3S OF GREEN FOR A LAUNCH BOOST.", UI.INK],
	["DRIFT", UI.GOLD],
	["HOLD DRIFT + STEER INTO A BEND AT SPEED TO SLIDE AND CHARGE;", UI.INK],
	["SPARKS GO BLUE, ORANGE, VIOLET - LET GO FOR A BOOST.", UI.INK],
	["WEAPONS", UI.GOLD],
	["ROCKETS FORWARD, MINES/OIL BEHIND, ITEM = BOOST OR SEEKER.", UI.INK],
	["SUPPLY BEACONS SHOW THEIR ITEM. BOOST PADS GIVE A SHORT TURBO.", UI.INK],
	["TAKEDOWNS AND FAST, STRAIGHT LANDINGS EARN A TURBO BURST.", UI.INK],
	["BETWEEN RACES", UI.GOLD],
	["PRESS-ROOM QUESTIONS PAY OR FINE; THE SHOP SELLS REPAIRS, AMMO,", UI.INK],
	["PARTS AND GARAGE CARS (TRADE-IN). STANDINGS DECIDE THE CUP.", UI.INK],
	["CAMERA", UI.GOLD],
	["THE CAMERA ZOOMS AS YOU SPREAD; THE MINIMAP IS ON UNLESS TURNED OFF.", UI.INK],
	["OFF SCREEN 3S: BACK ON THE ROAD BEHIND THE PACK.", UI.INK],
]


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var tapped := take_tap() >= 0
	if t > 0.3 and (tapped or Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("back") != ""):
		Game.goto("ui/title")


## Panel, text x and baselines for a view of `size`. Pure so a test can hold every view size to it.
static func _layout(size: Vector2) -> Dictionary:
	var width := 0.0
	for l in LINES:
		width = maxf(width, UI.text_width(l[0], UI.S))
	var w := minf(size.x - 16.0, width + PAD_X * 2.0)
	var ys := PackedFloat32Array()
	var y := TOP_Y
	for l in LINES:
		if l[1] == UI.GOLD:
			y += HEAD_GAP
		ys.append(y)
		y += LINE_H
	var bottom: float = ys[ys.size() - 1] + 4.0
	return {
		"panel": Rect2((size.x - w) * 0.5, TOP_Y - 12.0, w, bottom - (TOP_Y - 12.0)),
		"x": (size.x - w) * 0.5 + PAD_X,
		"ys": ys,
	}


func _draw_screen(size: Vector2) -> void:
	title("HOW TO PLAY", 24)
	var l := _layout(size)
	panel(l.panel)
	for i in LINES.size():
		UI.text(self, Vector2(l.x, l.ys[i]), LINES[i][0], UI.S, LINES[i][1])
	_rows = menu(["BACK"], 0, size.y - 25.0)
