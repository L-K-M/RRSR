extends Screen
## End of season: the top three on the podium and each player's final place.

func _enter() -> void:
	Sfx.play("fanfare")
	Sfx.music("ending")


func _input_screen() -> void:
	if t > 1.0 and (Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("start") != "" or take_tap() >= 0):
		Game.goto("ui/title")


func _on_tap(_p: Vector2) -> void:
	_tapped = 0


func _draw_screen(size: Vector2) -> void:
	var st := Game.standings()
	title("%s CUP - FINAL STANDINGS" % Catalog.SERIES[Game.series].name, 24)
	var base := Vector2(floorf(size.x / 2.0), 220)
	var trophy := Art.tex("trophy")
	draw_texture(trophy, Vector2(size.x / 2.0 - trophy.get_size().x / 2.0, 52))
	var spots := [[0, Vector2(0, -50)], [1, Vector2(-100, -34)], [2, Vector2(100, -20)]]
	for s in spots:
		if s[0] >= st.size():
			continue
		var d: Driver = st[s[0]]
		var top: Vector2 = base + s[1]
		var block := Rect2(top.x - 45, top.y, 90, base.y + 40 - top.y)
		draw_rect(block, Color(0.2, 0.22, 0.35))
		UI.text(self, Vector2(block.position.x, block.position.y + 24), str(s[0] + 1), UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 90)
		var tex := Art.painted_car(d.model, d.color)
		var car_size := tex.get_size() * 2.0
		draw_texture_rect(tex, Rect2(top - Vector2(car_size.x / 2.0, car_size.y), car_size), false)
		draw_rect(Rect2(block.position, Vector2(block.size.x, 2)), d.color)
		UI.text(self, Vector2(block.position.x - 30, block.end.y - 6), d.name, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, 150)
	var summary_width := 580.0
	var summary_left := floorf((size.x - summary_width) / 2.0)
	panel(Rect2(summary_left, 268, summary_width, 10 + 13 * mini(Game.humans.size(), 4)))
	if Game.humans.size() <= 4:
		var y := 284.0
		for h in Game.humans:
			var place := st.find(h) + 1
			centre("%s (%s): %s WITH %d POINTS, %s IN THE BANK" % [h.name, h.label(), UI.ordinal(place), h.points, UI.money(h.money)], y, UI.INK)
			y += 13
	else:
		for i in Game.humans.size():
			var h: Driver = Game.humans[i]
			var place := st.find(h) + 1
			var x := summary_left + (i % 2) * summary_width / 2.0
			var y := 280.0 + (i / 2) * 13.0
			UI.text(self, Vector2(x, y), "%s: %s, %d PTS, %s" % [h.label(), UI.ordinal(place), h.points, UI.money(h.money)], UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, summary_width / 2.0)
	centre("PRESS A / ENTER", size.y - 12, UI.DIM)
