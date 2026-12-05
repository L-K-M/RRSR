extends CanvasLayer
## Race HUD: countdown, a panel per human (place, lap, damage, ammo), arrows to players off screen,
## short messages, the pause menu.

var race: Race
var _draw_node: Control
var _messages: Array[Dictionary] = []
var _paused := false
var _pause_index := 0
var _pause_device := ""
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
	if lost != "" and not _paused and race.state == "racing":
		_paused = true
		_pause_device = ""
		get_tree().paused = true
	if not _paused:
		for c in race.humans:
			if Devices.just_pressed(c.driver.device, "pause"):
				_paused = true
				_pause_device = c.driver.device
				_pause_index = 0
				get_tree().paused = true
				return
		if race.humans.is_empty() and Devices.any_just_pressed("pause") != "":
			_paused = true
			_pause_device = Devices.any_just_pressed("pause")
			get_tree().paused = true
		return
	var d := _pause_device
	if d == "":
		# Paused for a lost controller: any joined player can take over the menu once it is back.
		if lost != "":
			return
		for c in race.humans:
			if Devices.just_pressed(c.driver.device, "accept") or Devices.just_pressed(c.driver.device, "pause"):
				_resume()
		return
	if Devices.just_pressed(d, "down"):
		_pause_index = (_pause_index + 1) % PAUSE_ITEMS.size()
	elif Devices.just_pressed(d, "up"):
		_pause_index = (_pause_index + PAUSE_ITEMS.size() - 1) % PAUSE_ITEMS.size()
	elif Devices.just_pressed(d, "back") or Devices.just_pressed(d, "pause"):
		_resume()
	elif Devices.just_pressed(d, "accept"):
		match _pause_index:
			0: _resume()
			1: Game.goto("race/race")
			2: Game.goto("ui/title")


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
		_resume()
	else:
		_paused = true
		_pause_device = "touch"
		_pause_index = 0
		get_tree().paused = true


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
	# Player panels in the corners.
	var corners := [Vector2(4, 4), Vector2(size.x - 124, 4), Vector2(4, size.y - 44), Vector2(size.x - 124, size.y - 44)]
	for car in race.humans:
		_panel(ci, corners[car.driver.slot], car)
	if race.humans.is_empty():
		UI.text(ci, Vector2(4, 12), "ATTRACT  %s" % race.track.display_name, UI.S, UI.DIM)
	# Countdown and finish.
	if race.state == "countdown":
		var n := ceili(-race.clock)
		UI.text(ci, Vector2(0, size.y / 2.0 - 30), str(n), UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.text(ci, Vector2(0, size.y / 2.0 + 4), race.track.display_name.to_upper(), UI.M, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	elif race.clock < 1.0:
		UI.text(ci, Vector2(0, size.y / 2.0 - 30), "GO!", UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var y := size.y / 2.0 + 40
	for m in _messages:
		UI.text(ci, Vector2(0, y), m.text, UI.S, Color(m.color, clampf(m.t, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 11
	if _paused:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		UI.text(ci, Vector2(0, size.y / 2.0 - 40), "PAUSED", UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if _pause_device == "":
			var lost := _lost_controller()
			var msg := ("%s: CONTROLLER DISCONNECTED - CONNECT A PAD" % lost) if lost != "" else "CONTROLLER BACK - PRESS A TO GO ON"
			UI.text(ci, Vector2(0, size.y / 2.0), msg, UI.S, UI.BAD if lost != "" else UI.INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
			return
		for i in PAUSE_ITEMS.size():
			var col := UI.INK if i == _pause_index else UI.DIM
			var label: String = ("> %s <" if i == _pause_index else "%s") % PAUSE_ITEMS[i]
			UI.text(ci, Vector2(0, size.y / 2.0 - 8 + i * 14), label, UI.S, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)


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
