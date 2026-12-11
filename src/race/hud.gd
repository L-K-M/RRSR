extends CanvasLayer
## Race HUD: countdown, a panel per human (place, lap, damage, lap time, ammo), arrows to players off
## screen, short messages, the pause menu.

const PANEL := Vector2(144.0, 63.0)   ## a player's panel, and the step between stacked panels

signal pause_entered

var race: Race
var _draw_node: Control
var _messages: Array[Dictionary] = []
var _paused := false
var _pause_index := 0
var _pause_device := ""
var _confirming_quit := false  ## the pause menu asks before a cup is thrown away
var _best_seen := {}   ## car instance id -> the best lap already seen, for the new-best flash
var _best_flash := {}  ## car instance id -> seconds the best-lap flash still shows
var _finish_banner := ""
var _finish_time := 0.0
var _final_lap_time := 0.0
var _minimap: Minimap
const PAUSE_ITEMS := ["RESUME", "RESTART RACE", "QUIT TO TITLE"]
const PAUSE_ROW_HEIGHT := 26.0
const PAUSE_MARGIN := 14.0
const PAUSE_MENU_WIDTH := 166.0
const PAUSE_HEADER_HEIGHT := 38.0
## Quitting a cup loses everything the season built up except the cars won, which the garage keeps.
const QUIT_ITEMS := ["KEEP RACING", "QUIT TO TITLE"]
const QUIT_LINES := ["THIS CUP'S POINTS, MONEY AND PARTS ARE LOST.", "CARS YOU WON STAY IN YOUR GARAGE."]
const QUIT_ROWS_TOP := 80.0
const CONTROL_TABLE_HEIGHT := 137.0
const CONTROL_COLUMN_WIDTH := 112.0
const CONTROL_ACTIONS := ["STEER", "GAS", "BRAKE", "FIRE", "MINE / OIL", "ITEM / BOOST", "DRIFT", "PAUSE"]
const CONTROL_LAYOUTS := {
	"kb_a": ["WASD", "A / D", "W", "S", "SPACE", "C", "V", "LEFT SHIFT", "ESC"],
	"kb_b": ["ARROW KEYS", "LEFT / RIGHT", "UP", "DOWN", "L / .", "K / ,", "J / SLASH", "RIGHT SHIFT", "P / ESC"],
	"touch": ["TOUCH", "SLIDE ON LEFT", "GAS", "BRAKE", "FIRE", "MINE", "ITEM", "DRIFT", "II / BACK"],
}


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_draw_node = Control.new()
	_draw_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_node.draw.connect(_on_draw)
	add_child(_draw_node)


func message(s: String, c: Color) -> void:
	_messages.append({"text": s, "color": c, "t": 2.5})
	if _messages.size() > 4:
		_messages.pop_front()


func player_finished(car: Car) -> void:
	_finish_banner = "%s FINISHED" % car.driver.label()
	_finish_time = 1.5


func final_lap(car: Car) -> void:
	Sfx.play("beep", -7.0, 1.45, 0.6)
	if race.humans.size() == 1:
		_final_lap_time = 1.5
	else:
		message("%s FINAL LAP" % car.driver.label(), UI.GOLD)


func _process(dt: float) -> void:
	_finish_time = maxf(0.0, _finish_time - dt)
	_final_lap_time = maxf(0.0, _final_lap_time - dt)
	for m in _messages:
		m.t -= dt
	_messages = _messages.filter(func(m): return m.t > 0.0)
	for id in _best_flash:
		_best_flash[id] = maxf(0.0, _best_flash[id] - dt)
	_track_best_laps()
	_pause_input()
	_draw_node.queue_redraw()


## A driver's first lap or a faster one is a personal best: flash their time and, for a human,
## say so. The stored best updates either way, so only a real improvement flashes.
func _track_best_laps() -> void:
	for car in race.humans:
		var id := car.get_instance_id()
		var prev := float(_best_seen.get(id, 0.0))
		if not Car.is_new_best(prev, car.best_lap):
			continue
		if prev > 0.0:
			_best_flash[id] = 2.0
			message("%s BEST LAP %s" % [car.driver.label(), UI.time(car.best_lap)], car.driver.color)
		_best_seen[id] = car.best_lap


func _pause_input() -> void:
	if race.state == "done":
		return
	var lost := _lost_controller()
	if lost != "" and not _paused:
		_pause("")
	if not _paused:
		for c in race.humans:
			if Devices.just_pressed(c.driver.device, "pause"):
				_pause(c.driver.device)
				return
		if race.humans.is_empty() and Devices.any_just_pressed("pause") != "":
			_pause(Devices.any_just_pressed("pause"))
		return
	# The menu belongs to whoever paused. Anyone may use it when nobody owns it: paused for a lost controller,
	# or the owner's own pad went away. RESUME waits until every joined controller is back.
	if _pause_device != "" and not Devices.is_connected_device(_pause_device):
		_pause_device = ""
	var d := _pause_device
	var count := _menu_items().size()
	if _menu_pressed(d, "down"):
		_pause_index = (_pause_index + 1) % count
	elif _menu_pressed(d, "up"):
		_pause_index = (_pause_index + count - 1) % count
	elif _menu_pressed(d, "back") or _menu_pressed(d, "pause"):
		_choose(0)
	elif _menu_pressed(d, "accept"):
		_choose(_pause_index)


func _menu_pressed(device: String, action: String) -> bool:
	return Devices.just_pressed(device, action) if device != "" else Devices.any_just_pressed(action) != ""


func _pause(device: String) -> void:
	_paused = true
	_confirming_quit = false
	_pause_device = device
	_pause_index = 0
	pause_entered.emit()
	get_tree().paused = true


## Row `i` of the menu on screen. B, ESC and the pause button choose row 0: RESUME, or KEEP RACING when asked
## about quitting.
func _choose(i: int) -> void:
	if _confirming_quit:
		_confirming_quit = false
		if i == 1:
			Game.goto("ui/title")
		else:
			_pause_index = PAUSE_ITEMS.find("QUIT TO TITLE")
		return
	match i:
		0:
			if _lost_controller() == "":
				_resume()
		1: race.restart()
		2: _quit()


## A cup builds up points, money and parts over several races, so quitting one asks first, with KEEP RACING
## selected. A quick race is only this race, and goes straight to the title.
func _quit() -> void:
	if Game.quick:
		Game.goto("ui/title")
		return
	_confirming_quit = true
	_pause_index = 0


func _menu_items() -> Array:
	return QUIT_ITEMS if _confirming_quit else PAUSE_ITEMS


## Taps (and mouse clicks) on the pause menu rows: the touch player has no up/down/accept.
func _input(event: InputEvent) -> void:
	if not _paused or race.state == "done":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var panel := _menu_rect(_draw_node.get_viewport_rect().size)
		var top := QUIT_ROWS_TOP if _confirming_quit else PAUSE_HEADER_HEIGHT
		for i in _menu_items().size():
			if _row_rect(i, panel.position, top).has_point(event.position):
				_pause_index = i
				get_viewport().set_input_as_handled()
				_choose(i)
				return


## The panel on screen while paused: the pause menu, or the question about quitting the cup.
func _menu_rect(view: Vector2) -> Rect2:
	if not _confirming_quit:
		return _pause_rect(view, not _control_layouts().is_empty())
	var width := PAUSE_MENU_WIDTH
	for line in QUIT_LINES:
		width = maxf(width, UI.text_width(line, UI.S))
	var size := Vector2(width + 2.0 * PAUSE_MARGIN, QUIT_ROWS_TOP + QUIT_ITEMS.size() * PAUSE_ROW_HEIGHT + PAUSE_MARGIN)
	return Rect2(((view - size) * 0.5).floor(), size)


func _pause_rect(view: Vector2, has_table: bool) -> Rect2:
	var width := PAUSE_MENU_WIDTH + PadDiagram.SIZE.x + 2.0 * PAUSE_MARGIN
	var height := PAUSE_HEADER_HEIGHT + PadDiagram.SIZE.y + PAUSE_MARGIN
	if has_table:
		height += CONTROL_TABLE_HEIGHT
	var size := Vector2(width, height)
	return Rect2(((view - size) * 0.5).floor(), size)


func _row_rect(i: int, at: Vector2, top := PAUSE_HEADER_HEIGHT) -> Rect2:
	return Rect2(at + Vector2(PAUSE_MARGIN, top + i * PAUSE_ROW_HEIGHT),
		Vector2(PAUSE_MENU_WIDTH - PAUSE_MARGIN, PAUSE_ROW_HEIGHT))


func _control_layouts() -> Array[String]:
	var active: Array[String] = []
	for car in race.humans:
		var device := car.driver.device.get_slice(":", 0)
		if CONTROL_LAYOUTS.has(device) and device not in active:
			active.append(device)
	if race.humans.is_empty():
		var device := _pause_device.get_slice(":", 0)
		if CONTROL_LAYOUTS.has(device):
			active.append(device)
	return active


func _lost_controller() -> String:
	if Game.autopilot:
		return ""
	for c in race.humans:
		if c.driver.device.begins_with("joy:") and not Devices.is_connected_device(c.driver.device):
			return c.driver.label()
	return ""


func _resume() -> void:
	_paused = false
	_confirming_quit = false
	get_tree().paused = false


func toggle_pause_from_touch() -> void:
	if _paused:
		_choose(0)
	else:
		_pause("touch")


func _on_draw() -> void:
	var ci := _draw_node
	var size := ci.get_viewport_rect().size
	# Name tags over human cars, arrows for those off screen.
	var xf := ci.get_viewport().get_canvas_transform()
	for car in race.humans:
		var p: Vector2 = xf * race.track.road_relief.project(car.global_position)
		var tag := car.driver.label()
		if car.launch_start and race.clock < 0.9:
			tag += " LAUNCH!"
		if Rect2(Vector2.ZERO, size).grow(-6).has_point(p):
			var height := car.size.y * 0.6 - RaceProjection.height_offset(car.visual_height()).y
			UI.text(ci, p + Vector2(-UI.text_width(tag) / 2.0, -height * race.camera.zoom.y - 4), tag, UI.S, car.driver.color)
		else:
			var c := size / 2.0
			var dir := (p - c).normalized()
			var edge := c + dir * minf(absf((size.x / 2.0 - 12) / maxf(absf(dir.x), 0.001)), absf((size.y / 2.0 - 12) / maxf(absf(dir.y), 0.001)))
			var pts := PackedVector2Array([edge + dir * 8, edge + dir.rotated(2.5) * 7, edge + dir.rotated(-2.5) * 7])
			ci.draw_colored_polygon(pts, car.driver.color)
			UI.text(ci, edge - dir * 14 + Vector2(-6, 3), tag, UI.S, car.driver.color)
			if car.offscreen_time > 0.0:
				UI.text(ci, edge - dir * 26 + Vector2(-2, 3), str(maxi(ceili(Race.OFFSCREEN_LIMIT - car.offscreen_time), 0)), UI.S, UI.GOLD)
	# Player panels in the corners. Slots 1-4 keep their original corners; slots 5-8 stack beside them.
	for car in race.humans:
		_panel(ci, _panel_position(car.driver.slot, size), car)
	_draw_minimap(ci, size)
	if race.humans.is_empty():
		UI.text(ci, Vector2(4, 12), "ATTRACT  %s" % race.track.display_name, UI.S, UI.DIM)
	# Countdown and finish.
	if race.state == "countdown":
		var n := ceili(-race.clock)
		if race.quick_rules != Game.QuickRules.CLASSIC:
			var rules: String = Game.QuickRules.keys()[race.quick_rules]
			UI.text(ci, Vector2(0, size.y / 2.0 - 76), rules, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		var lamp_pos := Vector2(size.x * 0.5 - 31.0, size.y * 0.5 - 67.0).floor()
		ci.draw_rect(Rect2(lamp_pos, Vector2(62, 45)), UI.BG)
		for i in 3:
			var lamp := UI.GOLD if i <= 3 - n else Color("5d4328")
			ci.draw_rect(Rect2(lamp_pos + Vector2(3 + 19 * i, 42), Vector2(18, 3)), lamp)
		UI.text(ci, Vector2(0, size.y / 2.0 - 30), str(n), UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.text(ci, Vector2(0, size.y / 2.0 + 4), race.track.display_name.to_upper(), UI.M, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		var tagline: String = race.track.data.get("tagline", "")
		if n <= 2:
			tagline = "Gas on green"
			if Game.settings.get("touch_gas", true) and race.humans.any(func(c): return c.driver.device == "touch"):
				tagline = "Hold brake, release on green" if race.humans.size() == 1 else "Gas on green / Auto gas: release brake"
		if not tagline.is_empty():
			UI.text(ci, Vector2(0, size.y / 2.0 + 22), tagline.to_upper(), UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	elif _finish_time > 0.0:
		_race_call(ci, size, _finish_banner, UI.INK, true)
	elif _final_lap_time > 0.0:
		_race_call(ci, size, "FINAL LAP", UI.GOLD, true)
	elif race.clock < 1.0:
		_race_call(ci, size, "GO!", Color("9df078"), false)
	var y := size.y / 2.0 + 40
	for m in _messages:
		var alpha := clampf(m.t, 0.0, 1.0)
		var width := ceilf(UI.text_width(m.text)) + 12.0
		ci.draw_rect(Rect2(Vector2((size.x - width) * 0.5, y - 10).floor(), Vector2(width, 13)), Color(UI.BG, 0.90 * alpha))
		UI.text(ci, Vector2(0, y), m.text, UI.S, Color(m.color, alpha), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 14
	if _paused:
		_draw_pause(ci, size)


func _draw_pause(ci: Control, size: Vector2) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	if _confirming_quit:
		_draw_quit_question(ci, size)
		return
	var layouts := _control_layouts()
	var panel := _pause_rect(size, not layouts.is_empty())
	var at := panel.position
	var lost := _lost_controller()
	ci.draw_rect(panel, UI.BG)
	UI.text(ci, at + Vector2(PAUSE_MARGIN, 27), "PAUSED", UI.M, UI.GOLD)
	for i in PAUSE_ITEMS.size():
		_draw_row(ci, _row_rect(i, at), PAUSE_ITEMS[i], i == _pause_index, not (i == 0 and lost != ""))
	if lost != "":
		UI.text(ci, at + Vector2(PAUSE_MARGIN, 136), "%s PAD DISCONNECTED" % lost, UI.S, UI.BAD)
		UI.text(ci, at + Vector2(PAUSE_MARGIN, 151), "RECONNECT TO RESUME", UI.S, UI.DIM)
	var diagram := at + Vector2(PAUSE_MENU_WIDTH + PAUSE_MARGIN, PAUSE_HEADER_HEIGHT)
	UI.text(ci, diagram + Vector2(4, -12), "GAMEPAD", UI.S, UI.GOLD)
	PadDiagram.draw(ci, diagram)
	if not layouts.is_empty():
		_draw_controls(ci, panel, layouts)


func _draw_quit_question(ci: Control, size: Vector2) -> void:
	var panel := _menu_rect(size)
	var at := panel.position
	ci.draw_rect(panel, UI.BG)
	UI.text(ci, at + Vector2(PAUSE_MARGIN, 27), "QUIT THE CUP?", UI.M, UI.GOLD)
	UI.text(ci, at + Vector2(PAUSE_MARGIN, 52), QUIT_LINES[0], UI.S, UI.BAD)
	UI.text(ci, at + Vector2(PAUSE_MARGIN, 67), QUIT_LINES[1], UI.S, UI.DIM)
	for i in QUIT_ITEMS.size():
		_draw_row(ci, _row_rect(i, at, QUIT_ROWS_TOP), QUIT_ITEMS[i], i == _pause_index, true)


func _draw_row(ci: Control, row: Rect2, label: String, selected: bool, enabled: bool) -> void:
	if selected:
		ci.draw_rect(row, Color("222637"))
		ci.draw_rect(Rect2(row.position, Vector2(2, row.size.y)), UI.GOLD)
	UI.text(ci, row.position + Vector2(10, 17), label, UI.S, UI.INK if selected and enabled else UI.DIM)


func _draw_controls(ci: Control, panel: Rect2, layouts: Array[String]) -> void:
	var table_width := (layouts.size() + 1) * CONTROL_COLUMN_WIDTH + 8.0
	var top := panel.end.y - CONTROL_TABLE_HEIGHT
	var at := Vector2(floorf(panel.get_center().x - table_width * 0.5), top)
	ci.draw_rect(Rect2(panel.position.x + PAUSE_MARGIN, top, panel.size.x - 2 * PAUSE_MARGIN, 1), Color("383d52"))
	UI.text(ci, at + Vector2(12, 16), "CONTROLS", UI.S, UI.GOLD)
	for i in CONTROL_ACTIONS.size():
		UI.text(ci, at + Vector2(12, 33 + i * 13), CONTROL_ACTIONS[i], UI.S, UI.DIM)
	for col in layouts.size():
		var layout := layouts[col]
		var bindings: Array = CONTROL_LAYOUTS[layout]
		var x := 12 + (col + 1) * CONTROL_COLUMN_WIDTH
		UI.text(ci, at + Vector2(x, 16), bindings[0], UI.S, UI.GOLD)
		for i in CONTROL_ACTIONS.size():
			var binding: String = bindings[i + 1]
			if layout == "touch" and binding == "GAS" and Game.settings.get("touch_gas", true):
				binding = "AUTOMATIC"
			UI.text(ci, at + Vector2(x, 33 + i * 13), binding)


func _race_call(ci: Control, size: Vector2, label: String, ink: Color, checkered: bool) -> void:
	var width := ceilf(UI.text_width(label, UI.M)) + 56.0
	var at := Vector2((size.x - width) * 0.5, size.y * 0.5 - 58.0).floor()
	var depth := 32.0
	ci.draw_colored_polygon(PackedVector2Array([
		at + Vector2(10, 0), at + Vector2(width, 0),
		at + Vector2(width - 10, depth), at + Vector2(0, depth),
	]), UI.BG)
	ci.draw_rect(Rect2(at + Vector2(10, 0), Vector2(width - 10, 2)), ink)
	if checkered:
		for row in 2:
			for column in 3:
				var col := UI.INK if (row + column) % 2 == 0 else Color("4c5268")
				ci.draw_rect(Rect2(at + Vector2(16 + column * 4, 12 + row * 4), Vector2(4, 4)), col)
	UI.text(ci, at + Vector2(8 if checkered else 0, 23), label, UI.M, ink, HORIZONTAL_ALIGNMENT_CENTER, width)


## The circuit map, when the option is on: built once per race, then drawn with the cars and the view.
func _draw_minimap(ci: Control, size: Vector2) -> void:
	if not Game.settings.minimap or race.track == null or race.camera == null:
		return
	if _minimap == null:
		_minimap = Minimap.new()
		_minimap.setup(race.track)
	var touch := race.humans.any(func(c): return c.driver.device == "touch")
	var view := race.camera.visible_rect()
	view.position += race.track.road_relief.unproject(view.get_center()) - view.get_center()
	_minimap.draw_map(ci, Minimap.box_for(size, touch), race.cars, view, race.pickups.boxes)


## Corner position for a player slot. Extra slots stack inward without covering the centre of the screen.
func _panel_position(slot: int, size: Vector2) -> Vector2:
	var side := slot % 2
	var rank := slot / 2
	var top := rank % 2 == 0
	var extra := rank / 2 == 1
	var x := 4.0 if side == 0 else size.x - PANEL.x - 4.0
	var y := 4.0 if top else size.y - PANEL.y - 4.0
	if extra:
		y += (PANEL.y + 4.0) if top else -(PANEL.y + 4.0)
	return Vector2(x, y)


func _panel(ci: Control, at: Vector2, car: Car) -> void:
	var d := car.driver
	ci.draw_rect(Rect2(at, PANEL), UI.PANEL)
	ci.draw_rect(Rect2(at, Vector2(3, PANEL.y)), d.color)
	var place := UI.ordinal(car.place)
	# Gold for the podium: the places that win cars. Nobody is eliminated mid-cup, so the
	# lower places are plain ink, not the red an elimination would imply.
	UI.text(ci, at + Vector2(7, 14), place, UI.M, UI.GOLD if car.place <= 3 else UI.INK)
	var lap_text := "FINISHED" if car.finished else "LAP %d/%d" % [mini(car.lap + 1, race.laps), race.laps]
	var final_lap_now := not car.finished and race.laps > 1 and car.lap == race.laps - 1
	UI.text(ci, at + Vector2(52, 10), lap_text, UI.S, UI.GOLD if final_lap_now else UI.INK)
	# Damage bar
	ci.draw_rect(Rect2(at + Vector2(52, 15), Vector2(84, 5)), Color(0.15, 0.15, 0.2))
	var dmg := car.damage / 100.0
	ci.draw_rect(Rect2(at + Vector2(52, 15), Vector2(84 * dmg, 5)), Color.GREEN.lerp(Color.RED, dmg))
	# The current lap time, flashing gold when it is a new personal best, and the best so far.
	var flash := float(_best_flash.get(car.get_instance_id(), 0.0))
	if not car.finished:
		UI.text(ci, at + Vector2(7, 30), _lap_time(car), UI.S, UI.INK)
	UI.text(ci, at + Vector2(7, 43), "LAST %s" % UI.time(car.last_lap), UI.S, UI.DIM)
	if car.wreck_timer > 0.0:
		UI.text(ci, at + Vector2(55, 30), "WRECKED %ds" % ceili(car.wreck_timer), UI.S, UI.BAD, HORIZONTAL_ALIGNMENT_RIGHT, 81)
	else:
		UI.text(ci, at + Vector2(55, 30), "BEST %s" % UI.time(car.best_lap), UI.S, UI.GOLD if flash > 0.0 else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 81)
	var a: Dictionary = d.ammo
	var x := at.x + 7
	for k in ["rocket", "mine", "homing", "oil", "boost"]:
		if a[k] <= 0 and k != "rocket" and k != "mine":
			continue
		ci.draw_texture_rect(Art.tex("icon_" + k), Rect2(x, at.y + 48, 10, 10), false, Color(1, 1, 1, 1.0 if a[k] > 0 else 0.35))
		UI.text(ci, Vector2(x + 11, at.y + 57), str(a[k]), UI.S, UI.INK if a[k] > 0 else UI.DIM)
		x += 22


## The current lap timer shows a dash before the start and until an interrupted lap is complete.
func _lap_time(car: Car) -> String:
	if race.clock < 0.0 or not car.lap_timed:
		return UI.time(0.0)
	return UI.time(race.clock - car.lap_start)
