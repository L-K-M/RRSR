extends Screen
## Join: each player presses A/Start (or SPACE / ENTER on a keyboard layout, or taps) to take a slot.
## Back leaves a joined seat. Any joined player presses START (or A again) to go on.

func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	for d in Devices.list():
		var joined := Game.humans.any(func(h): return h.device == d)
		if not joined and (Devices.just_pressed(d, "accept") or Devices.just_pressed(d, "start")):
			Game.join(d)
			Devices.rumble(d, 0.3, 0.3, 0.15)
		elif joined and Devices.just_pressed(d, "back"):
			Game.leave(d)
		elif joined and (Devices.just_pressed(d, "start") or Devices.just_pressed(d, "accept")):
			if Game.humans.size() > 0 and t > 0.3:
				Game.goto("ui/select")
				return
	var any_back := Devices.any_just_pressed("back")
	if any_back != "" and Game.humans.is_empty():
		Game.goto("ui/title")
	if Input.is_physical_key_pressed(KEY_ESCAPE) and Game.humans.is_empty() and t > 0.3:
		Game.goto("ui/title")


func _on_tap(pos: Vector2) -> void:
	# Only a real touch screen joins the touch player; a desktop mouse click would add a car nobody can drive.
	if not DisplayServer.is_touchscreen_available():
		return
	var joined := Game.humans.any(func(h): return h.device == "touch")
	if not joined:
		Game.join("touch")
	elif pos.y > get_viewport_rect().size.y - 60:
		Game.goto("ui/select")


func _draw_screen(size: Vector2) -> void:
	title("CUP - JOIN IN" if not Game.quick else "QUICK RACE - JOIN IN")
	var cols := 4
	var gap := 8.0
	var w := (size.x - 20.0 - gap * (cols - 1)) / cols
	var hgt := 112.0
	for i in Game.MAX_HUMANS:
		var row := i / cols
		var col := i % cols
		var r := Rect2(10 + col * (w + gap), 52 + row * (hgt + gap), w, hgt)
		var h: Driver = null
		for x in Game.humans:
			if x.slot == i:
				h = x
		panel(r, Catalog.PLAYER_COLORS[i] if h != null else Color.TRANSPARENT)
		UI.text(self, r.position + Vector2(0, 20), "PLAYER %d" % (i + 1), UI.M, Catalog.PLAYER_COLORS[i] if h != null else UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		if h == null:
			var blink := int(t * 2.0) % 2 == 0
			UI.text(self, r.position + Vector2(0, 54), "PRESS A" if blink else "", UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, w)
			UI.text(self, r.position + Vector2(0, 68), "SPACE / ENTER", UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
			if DisplayServer.is_touchscreen_available():
				UI.text(self, r.position + Vector2(0, 82), "OR TAP", UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		else:
			var tex := Art.painted_car("hatch", h.color)
			var k := 2.0
			draw_set_transform(r.position + Vector2(w / 2.0, 58), 0.0, Vector2(k, k))
			draw_texture(tex, -tex.get_size() / 2.0)
			draw_set_transform(Vector2.ZERO)
			UI.text(self, r.position + Vector2(0, 92), Devices.label(h.device), UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, w)
			UI.text(self, r.position + Vector2(0, 105), _leave_hint(h.device), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
	if Game.humans.size() > 0:
		centre("START OR A: GO ON" + ("   (TAP HERE)" if DisplayServer.is_touchscreen_available() else ""), size.y - 50, UI.GOLD)
	centre("WASD: W/S GAS BRAKE, A/D STEER, SPACE FIRE, C MINE, V ITEM, LEFT SHIFT DRIFT", size.y - 34, UI.DIM)
	centre("ARROWS: UP/DOWN GAS BRAKE, L FIRE, K MINE, J ITEM, RIGHT SHIFT DRIFT", size.y - 22, UI.DIM)
	centre("PADS: RT/A GAS, LT/B BRAKE, X FIRE, Y MINE, LB DRIFT, RB/R3 ITEM/BOOST", size.y - 10, UI.DIM)


func _leave_hint(device: String) -> String:
	match device:
		"kb_a": return "Q: LEAVE"
		"kb_b": return "BACKSPACE: LEAVE"
		"touch": return "BACK: LEAVE"
	return "B: LEAVE"
