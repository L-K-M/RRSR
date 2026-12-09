extends CanvasLayer
## Race HUD: countdown, a panel per human (place, lap, damage, ammo), arrows to players off screen,
## short messages, the pause menu.

var race: Race
var _draw_node: Control
var _messages: Array[Dictionary] = []
var _paused := false
var _pause_index := 0
var _pause_device := ""
var _map := PackedVector2Array()   ## the track's centre samples, for the minimap
const PAUSE_ITEMS := ["RESUME", "RESTART RACE", "QUIT TO TITLE"]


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


func _process(dt: float) -> void:
	for m in _messages:
		m.t -= dt
	_messages = _messages.filter(func(m): return m.t > 0.0)
	_pause_input()
	_draw_node.queue_redraw()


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
	if _menu_pressed(d, "down"):
		_pause_index = (_pause_index + 1) % PAUSE_ITEMS.size()
	elif _menu_pressed(d, "up"):
		_pause_index = (_pause_index + PAUSE_ITEMS.size() - 1) % PAUSE_ITEMS.size()
	elif _menu_pressed(d, "back") or _menu_pressed(d, "pause"):
		_choose(0)
	elif _menu_pressed(d, "accept"):
		_choose(_pause_index)


func _menu_pressed(device: String, action: String) -> bool:
	return Devices.just_pressed(device, action) if device != "" else Devices.any_just_pressed(action) != ""


func _pause(device: String) -> void:
	_paused = true
	_pause_device = device
	_pause_index = 0
	get_tree().paused = true


func _choose(i: int) -> void:
	match i:
		0:
			if _lost_controller() == "":
				_resume()
		1: Game.goto("race/race")
		2: Game.goto("ui/title")


## Taps (and mouse clicks) on the pause menu rows: the touch player has no up/down/accept.
func _input(event: InputEvent) -> void:
	if not _paused or race.state == "done":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var size := _draw_node.get_viewport_rect().size
		for i in PAUSE_ITEMS.size():
			if _row_rect(i, size).has_point(event.position):
				_pause_index = i
				_choose(i)
				get_viewport().set_input_as_handled()
				return


func _row_rect(i: int, size: Vector2) -> Rect2:
	return Rect2(size.x / 2.0 - 90.0, size.y / 2.0 - 8.0 + i * 14.0 - 11.0, 180.0, 14.0)


func _lost_controller() -> String:
	if Game.autopilot:
		return ""
	for c in race.humans:
		if c.driver.device.begins_with("joy:") and not Devices.is_connected_device(c.driver.device):
			return c.driver.label()
	return ""


func _resume() -> void:
	_paused = false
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
		var p: Vector2 = xf * car.global_position
		var tag := car.driver.label()
		if Rect2(Vector2.ZERO, size).grow(-6).has_point(p):
			UI.text(ci, p + Vector2(-UI.text_width(tag) / 2.0, -car.size.y * race.camera.zoom.y * 0.6 - 4), tag, UI.S, car.driver.color)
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
	if race.humans.is_empty():
		UI.text(ci, Vector2(4, 12), "ATTRACT  %s" % race.track.display_name, UI.S, UI.DIM)
	_draw_minimap(ci, size)
	# Countdown and finish.
	if race.state == "countdown":
		var n := ceili(-race.clock)
		UI.text(ci, Vector2(0, size.y / 2.0 - 30), str(n), UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.text(ci, Vector2(0, size.y / 2.0 + 4), race.track.display_name.to_upper(), UI.M, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		var tagline: String = race.track.data.get("tagline", "")
		if not tagline.is_empty():
			UI.text(ci, Vector2(0, size.y / 2.0 + 22), tagline.to_upper(), UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	elif race.clock < 1.0:
		UI.text(ci, Vector2(0, size.y / 2.0 - 30), "GO!", UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var y := size.y / 2.0 + 40
	for m in _messages:
		UI.text(ci, Vector2(0, y), m.text, UI.S, Color(m.color, clampf(m.t, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 11
	if _paused:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		UI.text(ci, Vector2(0, size.y / 2.0 - 40), "PAUSED", UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		var lost := _lost_controller()
		if lost != "":
			UI.text(ci, Vector2(0, size.y / 2.0 - 24), "%s: CONTROLLER DISCONNECTED - CONNECT A PAD" % lost, UI.S, UI.BAD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		for i in PAUSE_ITEMS.size():
			var col := UI.INK if i == _pause_index else UI.DIM
			if i == 0 and lost != "":
				col = Color(UI.DIM, 0.4)
			var label: String = ("> %s <" if i == _pause_index else "%s") % PAUSE_ITEMS[i]
			UI.text(ci, Vector2(0, size.y / 2.0 - 8 + i * 14), label, UI.S, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Corner position for a player slot. Extra slots stack inward without covering the centre of the screen.
func _panel_position(slot: int, size: Vector2) -> Vector2:
	var side := slot % 2
	var rank := slot / 2
	var top := rank % 2 == 0
	var extra := rank / 2 == 1
	var x := 4.0 + side * (size.x - 128.0)
	var y := 4.0 if top else size.y - 44.0
	if extra:
		y += 44.0 if top else -44.0
	return Vector2(x, y)


## The track map in the free bottom centre: outline, supply beacons, every car (humans in their colour).
func _draw_minimap(ci: Control, size: Vector2) -> void:
	if race.track == null:
		return
	if _map.is_empty():
		_map = race.track.centre.duplicate()   # one sample every Track.STEP along the lap
	var bounds: Rect2 = race.track.bounds
	var r := UI.minimap_rect(size, bounds)
	if r.size.x < 8.0 or r.size.y < 8.0:
		return
	ci.draw_rect(r, UI.PANEL)
	ci.draw_rect(r, Color(1, 1, 1, 0.12), false, 1.0)
	var pts := PackedVector2Array()
	for p in _map:
		pts.append(UI.minimap_point(r, bounds, p))
	pts.append(pts[0])   # the lap is closed
	ci.draw_polyline(pts, UI.DIM, 1.0, true)
	for b in race.pickups.boxes:
		if b.cooldown <= 0.0:
			ci.draw_circle(UI.minimap_point(r, bounds, b.pos), 1.5, UI.GOLD)
	for car in race.cars:
		if not car.driver.human:
			ci.draw_circle(UI.minimap_point(r, bounds, car.global_position), 1.0, Color(0.8, 0.82, 0.9, 0.55))
	for car in race.humans:
		var p := UI.minimap_point(r, bounds, car.global_position)
		ci.draw_circle(p, 2.0, car.driver.color)
		ci.draw_arc(p, 2.0, 0, TAU, 8, Color(0, 0, 0, 0.6), 1.0)


func _panel(ci: Control, at: Vector2, car: Car) -> void:
	var d := car.driver
	ci.draw_rect(Rect2(at, Vector2(120, 40)), UI.PANEL)
	ci.draw_rect(Rect2(at, Vector2(3, 40)), d.color)
	var place := UI.ordinal(car.place)
	UI.text(ci, at + Vector2(7, 14), place, UI.M, UI.GOLD if car.place <= Game.qualify_count() else UI.BAD)
	var lap_text := "FINISHED" if car.finished else "LAP %d/%d" % [mini(car.lap + 1, race.laps), race.laps]
	UI.text(ci, at + Vector2(52, 10), lap_text, UI.S, UI.INK)
	# Damage bar
	ci.draw_rect(Rect2(at + Vector2(52, 14), Vector2(64, 5)), Color(0.15, 0.15, 0.2))
	var dmg := car.damage / 100.0
	ci.draw_rect(Rect2(at + Vector2(52, 14), Vector2(64 * dmg, 5)), Color.GREEN.lerp(Color.RED, dmg))
	if car.wreck_timer > 0.0:
		UI.text(ci, at + Vector2(52, 19), "WRECKED", UI.S, UI.BAD)
	var a: Dictionary = d.ammo
	var x := at.x + 7
	for k in ["rocket", "mine", "homing", "oil", "boost"]:
		if a[k] <= 0 and k != "rocket" and k != "mine":
			continue
		ci.draw_texture_rect(Art.tex("icon_" + k), Rect2(x, at.y + 25, 10, 10), false, Color(1, 1, 1, 1.0 if a[k] > 0 else 0.35))
		UI.text(ci, Vector2(x + 11, at.y + 34), str(a[k]), UI.S, UI.INK if a[k] > 0 else UI.DIM)
		x += 22
