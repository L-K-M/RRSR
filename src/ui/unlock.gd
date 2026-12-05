extends Screen
## After a season race: the cars just won for the garage (Game.new_unlocks), one page each.

var page := 0


func _enter() -> void:
	Sfx.play("fanfare")
	Sfx.music("title")
	if Game.new_unlocks.is_empty():
		_next()


func _input_screen() -> void:
	if t < 0.8:
		return
	if Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("start") != "" or take_tap() >= 0:
		page += 1
		t = 0.4
		if page >= Game.new_unlocks.size():
			_next()
		else:
			Sfx.play("buy", -4.0)


func _next() -> void:
	set_process(false)
	Game.goto("ui/title" if Game.quick else "ui/standings")


func _on_tap(_p: Vector2) -> void:
	_tapped = 0


func _draw_screen(size: Vector2) -> void:
	if page >= Game.new_unlocks.size():
		return
	var u: Dictionary = Game.new_unlocks[page]
	var d: Driver = u.driver
	var id: String = u.id
	var c := Cars.get_car(id)
	title("NEW CAR FOR THE GARAGE!", 26, UI.GOLD if int(t * 3) % 2 == 0 else UI.INK)
	centre("%s (%s): %s" % [d.name, d.label(), u.why], 46, d.color)
	var r := Rect2(size.x / 2.0 - 150, 58, 300, 250)
	panel(r, d.color)
	# A slow turntable.
	var tex := Art.painted_car(id, d.color)
	var sc := CarCard.fit(id, Vector2(110, 110), 4)
	draw_set_transform(r.position + Vector2(r.size.x / 2.0, 72), sin(t * 1.4) * 0.5, Vector2(sc, sc))
	draw_texture(tex, -tex.get_size() / 2.0)
	draw_set_transform(Vector2.ZERO)
	UI.text(self, Vector2(r.position.x, r.position.y + 152), c.name, UI.M, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	UI.text(self, Vector2(r.position.x, r.position.y + 166), "%s  -  %s" % [CarCard.kind(id), UI.money(c.price)], UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	CarCard.stats(self, r.position + Vector2(40, 174), r.size.x - 80, id)
	centre("COLLECTION %d / %d" % [Garage.count(), Cars.ids().size()], size.y - 34, UI.INK)
	var more := " (%d OF %d)" % [page + 1, Game.new_unlocks.size()] if Game.new_unlocks.size() > 1 else ""
	centre("PRESS A / ENTER" + more, size.y - 14, UI.GOLD if t > 0.8 else UI.DIM)
