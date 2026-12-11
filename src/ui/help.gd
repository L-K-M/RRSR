extends Screen
## How to play: goal, controls for every device, drifting, weapons, and what happens between races.

## The text sits between the title and the BACK row of the smallest view, 640 x 360.
const TOP := 42.0              ## baseline of the first line, under the title
const LINE_HEIGHT := 11.5
const SECTION_GAP := 4.0       ## air above each section header but the first
const BACK_FROM_BOTTOM := 25.0 ## the BACK row's top, up from the bottom of the view

## [text, colour]; header lines are gold. Lines are wrapped to fit the 640-wide view.
const LINES := [
	["GOAL", UI.GOLD],
	["RACE CUPS OF FOUR CIRCUITS - EVERYONE RACES EVERY ROUND;", UI.INK],
	["MOST POINTS WINS. QUICK RACE: ANY CIRCUIT. 8 PLAYERS, ONE SCREEN.", UI.INK],
	["CONTROLS", UI.GOLD],
	["PAD: STICK/DPAD STEER - RT/A GAS - LT/B BRAKE - X FIRE - Y MINE", UI.INK],
	["     LB DRIFT - RB/RIGHT STICK PRESS ITEM/BOOST - START PAUSE", UI.INK],
	["WASD: W/S GAS BRAKE - A/D STEER - SPACE FIRE - C MINE - V ITEM", UI.INK],
	["     LEFT SHIFT DRIFT - ESC PAUSE", UI.INK],
	["ARROWS: UP/DOWN GAS BRAKE - LEFT/RIGHT STEER - L FIRE - K MINE", UI.INK],
	["       J ITEM - RIGHT SHIFT DRIFT - P PAUSE", UI.INK],
	["TOUCH: LEFT THUMB STEERS; BUTTONS FIRE MINE ITEM DRIFT BRAKE", UI.INK],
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
	["THE CAMERA ZOOMS AS YOU SPREAD. ENABLE MINIMAP IN OPTIONS.", UI.INK],
	["OFF SCREEN 3S: BACK ON THE ROAD BEHIND THE PACK.", UI.INK],
]


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var tapped := take_tap() >= 0
	if t > 0.3 and (tapped or Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("back") != ""):
		Game.goto("ui/title")


func _draw_screen(size: Vector2) -> void:
	title("HOW TO PLAY", 24)
	var ys := baselines()
	for i in LINES.size():
		UI.text(self, Vector2(30, ys[i]), LINES[i][0], UI.S, LINES[i][1])
	_rows = menu(["BACK"], 0, size.y - BACK_FROM_BOTTOM)


## The baseline of each line in LINES.
static func baselines() -> Array[float]:
	var out: Array[float] = []
	var y := TOP
	for i in LINES.size():
		if i > 0 and LINES[i][1] == UI.GOLD:
			y += SECTION_GAP
		out.append(y)
		y += LINE_HEIGHT
	return out
