extends CanvasLayer
## On-screen controls for the touch player: the left thumb steers by sliding sideways from where it lands,
## the right thumb has FIRE, MINE, ITEM, DRIFT (hold) and BRAKE. The car accelerates by itself unless braking
## (setting "touch_gas"); with that off, a GAS button appears. Hidden while a controller is in use.

const STEER_RANGE := 36.0
var _fingers := {}      ## index -> {role, x0, x, y}
var _buttons: Array[Dictionary] = []
var _canvas: Control


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	get_viewport().size_changed.connect(_reflow)
	_layout()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_reflow)
	clear_input()


func clear_input() -> void:
	_fingers.clear()
	Devices.touch.clear()
	Devices.touch_presses.clear()


func _reflow() -> void:
	# Finger positions refer to the old viewport. Start fresh at the new size.
	clear_input()
	_layout()


func _layout() -> void:
	var s := _canvas.get_viewport_rect().size
	_buttons = [
		{"role": "fire_front", "label": "FIRE", "pos": Vector2(s.x - 44, s.y - 70), "r": 22.0},
		{"role": "fire_rear", "label": "MINE", "pos": Vector2(s.x - 96, s.y - 40), "r": 19.0},
		{"role": "item", "label": "ITEM", "pos": Vector2(s.x - 92, s.y - 92), "r": 15.0},
		{"role": "drift", "label": "DRIFT", "pos": Vector2(s.x - 148, s.y - 84), "r": 17.0},
		{"role": "brake", "label": "BRAKE", "pos": Vector2(s.x - 40, s.y - 22), "r": 17.0},
		{"role": "pause", "label": "II", "pos": Vector2(s.x / 2.0, 14), "r": 11.0},
	]
	if not Game.settings.get("touch_gas", true):
		_buttons.append({"role": "throttle", "label": "GAS", "pos": Vector2(s.x - 146, s.y - 30), "r": 19.0})


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	# Match the coordinates used to draw the overlay, including its canvas transform.
	var p: Vector2 = _canvas.make_input_local(event).position
	var size := _canvas.get_viewport_rect().size
	# The overlay stays live for the pause button. Other touches belong to the menu.
	if get_tree().paused:
		if event is InputEventScreenTouch and event.pressed and _button_at(p) == "pause":
			_toggle_pause()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var role := "steer" if p.x < size.x * 0.45 else _button_at(p)
			if role == "pause":
				_toggle_pause()
				return
			_fingers[event.index] = {"role": role, "x0": p.x, "y0": p.y, "x": p.x, "y": p.y}
			_latch(role)
		else:
			_fingers.erase(event.index)
	else:
		if _fingers.has(event.index):
			var f: Dictionary = _fingers[event.index]
			f.x = p.x
			f.y = p.y
			if f.role != "steer":
				var role := _button_at(p)
				if role != f.role:
					_latch(role)
				f.role = role
	Devices.touch_active = true
	_apply()


func _toggle_pause() -> void:
	var hud = get_parent().hud
	if hud != null:
		hud.toggle_pause_from_touch()


func _latch(role: String) -> void:
	if role in ["fire_front", "fire_rear", "item"]:
		Devices.touch_presses[role] = true


func _button_at(p: Vector2) -> String:
	for b in _buttons:
		if p.distance_to(b.pos) < b.r + 8.0:
			return b.role
	return ""


func _apply() -> void:
	var c := Devices.touch
	c.clear()
	var steering := false
	for f in _fingers.values():
		match f.role:
			"steer":
				steering = true
				c.steer = clampf((f.x - f.x0) / STEER_RANGE, -1.0, 1.0)
			"fire_front": c.fire_front = true
			"fire_rear": c.fire_rear = true
			"item": c.item = true
			"brake": c.brake = 1.0
			"drift": c.drift = true
			"throttle": c.throttle = 1.0
	if Game.settings.get("touch_gas", true) and c.brake == 0.0:
		c.throttle = 1.0
	if not steering:
		c.steer = 0.0


func _process(_dt: float) -> void:
	if not get_tree().paused:
		_apply()   # auto gas works before the first touch too
	_canvas.queue_redraw()


func _on_draw() -> void:
	var paused := get_tree().paused
	for b in _buttons:
		if paused and b.role != "pause":
			continue
		var held := _fingers.values().any(func(f): return f.role == b.role)
		_canvas.draw_circle(b.pos, b.r, Color(1, 1, 1, 0.28 if held else 0.12))
		_canvas.draw_arc(b.pos, b.r, 0, TAU, 24, Color(1, 1, 1, 0.5), 1.0)
		UI.text(_canvas, b.pos + Vector2(-UI.text_width(b.label) / 2.0, 3), b.label, UI.S, Color(1, 1, 1, 0.8))
	for f in _fingers.values():
		if f.role == "steer":
			_canvas.draw_arc(Vector2(f.x0, f.y0), STEER_RANGE, 0, TAU, 32, Color(1, 1, 1, 0.5), 1.5)
			_canvas.draw_circle(Vector2(f.x, f.y), 10, Color(1, 1, 1, 0.55))
