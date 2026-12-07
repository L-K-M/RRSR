extends Screen
## Every player picks a car from the garage at the same time, in their own panel. A season limits the class
## (Catalog.SERIES start); a quick race takes any car in the garage.

var panels: Array[Dictionary] = []   ## {driver, list, sel, ready}


func _enter() -> void:
	Sfx.music("title")
	for h in Game.humans:
		var list := choices()
		var sel := list.find(Garage.last_pick(h.slot))
		if sel < 0:
			sel = maxi(0, list.find(Catalog.DEFAULT_CAR))
		panels.append({"driver": h, "list": list, "sel": sel, "ready": false})


## The cars a player may start in: unlocked, and in a season no better than the series allows.
static func choices() -> Array[String]:
	var ids: Array = Garage.unlocked()
	if not Game.quick:
		var classes := Cars.classes_up_to(Catalog.SERIES[Game.series].start)
		ids = ids.filter(func(id): return Cars.get_car(id).class in classes)
	return Cars.sorted(ids)


func _input_screen() -> void:
	for p in panels:
		var d: Driver = p.driver
		if p.ready:
			if Devices.just_pressed(d.device, "back"):
				p.ready = false
			continue
		if Devices.just_pressed(d.device, "left") or Devices.just_pressed(d.device, "up"):
			_move(p, -1)
		elif Devices.just_pressed(d.device, "right") or Devices.just_pressed(d.device, "down"):
			_move(p, 1)
		elif (Devices.just_pressed(d.device, "accept") or Devices.just_pressed(d.device, "start")) and t > 0.3:
			_pick(p)
		elif Devices.just_pressed(d.device, "back"):
			Game.goto("ui/select")
			return
	if not panels.is_empty() and panels.all(func(p): return p.ready):
		_done()


func _move(p: Dictionary, dir: int) -> void:
	p.sel = posmod(p.sel + dir, p.list.size())
	Sfx.play("move", -6.0)


func _pick(p: Dictionary) -> void:
	p.ready = true
	Sfx.play("select", -4.0)


func _on_tap(pos: Vector2) -> void:
	for i in panels.size():
		var p: Dictionary = panels[i]
		var r := _panel_rect(i)
		if p.driver.device != "touch" or not r.has_point(pos):
			continue
		if p.ready:
			p.ready = false
		elif pos.x < r.position.x + r.size.x / 3.0:
			_move(p, -1)
		elif pos.x > r.end.x - r.size.x / 3.0:
			_move(p, 1)
		else:
			_pick(p)


func _done() -> void:
	set_process(false)
	for p in panels:
		var d: Driver = p.driver
		d.model = p.list[p.sel]
		Garage.set_last_pick(d.slot, d.model)
	Game.fit_quick_field()
	Game.goto("race/race")


func _panel_rect(i: int) -> Rect2:
	return player_panel_rect(i, maxi(panels.size(), 1), 40.0, get_viewport_rect().size.y - 24.0)


func _draw_screen(size: Vector2) -> void:
	title("CHOOSE YOUR CAR", 22)
	if Game.quick:
		centre("ANY CAR IN THE GARAGE", 34, UI.DIM)
	else:
		var s: Dictionary = Catalog.SERIES[Game.series]
		centre("%s CUP: CLASS %s%s" % [s.name, s.start, "" if s.start == "D" else " AND BELOW"], 34, UI.DIM)
	for i in panels.size():
		var p: Dictionary = panels[i]
		var d: Driver = p.driver
		var r := _panel_rect(i)
		panel(r, d.color)
		var id: String = p.list[p.sel]
		var c := Cars.get_car(id)
		UI.text(self, r.position + Vector2(8, 14), d.label(), UI.S, d.color)
		UI.text(self, r.position + Vector2(0, 14), "%d/%d  " % [p.sel + 1, p.list.size()], UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
		var compact := panels.size() > 4   # two rows of panels: see Shop._compact
		if compact:
			var box := Vector2(58, 64)
			CarCard.sprite(self, id, d.color, r.position + Vector2(35, 58), CarCard.fit(id, box, 2))
			CarCard.mini_stats(self, r.position + Vector2(68, 24), r.size.x - 76, id)
			if not p.ready:
				UI.text(self, r.position + Vector2(5, 64), "<", UI.S, UI.GOLD)
				UI.text(self, r.position + Vector2(56, 64), ">", UI.S, UI.GOLD)
			UI.text(self, Vector2(r.position.x, r.position.y + 105), c.name, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			UI.text(self, Vector2(r.position.x, r.position.y + 117), CarCard.kind(id).replace("  ", " "), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		else:
			var box := Vector2(r.size.x - 40, 84)
			CarCard.sprite(self, id, d.color, r.position + Vector2(r.size.x / 2.0, 26 + box.y / 2.0), CarCard.fit(id, box, 3))
			if not p.ready:
				UI.text(self, r.position + Vector2(6, 72), "<", UI.M, UI.GOLD)
				UI.text(self, r.position + Vector2(0, 72), "> ", UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
			UI.text(self, Vector2(r.position.x, r.position.y + 126), c.name, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			UI.text(self, Vector2(r.position.x, r.position.y + 139), CarCard.kind(id), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			CarCard.stats(self, r.position + Vector2(8, 146), r.size.x - 16, id)
		var foot := Vector2(r.position.x, r.end.y - 10)
		if not Devices.is_connected_device(d.device):
			UI.text(self, foot, "CONNECT A CONTROLLER", UI.S, UI.BAD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		elif p.ready:
			UI.text(self, foot, "READY", UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		else:
			UI.text(self, foot, "TAP: < PICK >" if d.device == "touch" else "A: PICK", UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	centre("LEFT / RIGHT: CHANGE CAR   A / SPACE / ENTER: PICK   B / ESC / BACKSPACE: BACK", size.y - 10, UI.DIM)
