extends Screen
## Race results: finishing order, prize money, points, and who qualified.

var _notes: Array[Dictionary] = []


func _enter() -> void:
	Sfx.music("title")
	var fastest := Game.fastest_lap(Game.last_order)
	if fastest != null:
		_notes.append({"text": "FASTEST LAP %.2f: %s  +%s" % [fastest.best_lap, _who(fastest), UI.money(int(Catalog.FASTEST_LAP_BONUS * _mult()))], "c": UI.GOLD})
	var hitter := Game.most_hits(Game.last_order)
	if hitter != null:
		_notes.append({"text": "MOST WRECKS CAUSED (%d): %s  +%s" % [hitter.last_hits, _who(hitter), UI.money(int(Catalog.MOST_HITS_BONUS * _mult()))], "c": UI.GOLD})
	var q := ceili(Game.last_order.size() / 2.0)
	for d in Game.last_order:
		if not d.human or Game.quick:
			continue
		if d.last_pos > q:
			if d.out:
				_notes.append({"text": "%s FAILED TO QUALIFY - NO LICENCE POINTS LEFT" % d.label(), "c": UI.BAD})
			else:
				_notes.append({"text": "%s FAILED TO QUALIFY - %d LICENCE POINT%s LEFT" % [d.label(), d.licence, "" if d.licence == 1 else "S"], "c": UI.BAD})


func _mult() -> float:
	return Catalog.SERIES[Game.series].prize


func _who(d: Driver) -> String:
	return d.label() if d.human else d.name


func _input_screen() -> void:
	if t < 0.8:
		return
	if Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("start") != "" or take_tap() >= 0:
		if Game.quick:
			Game.goto("ui/title")
		else:
			Game.goto("ui/standings" if Game.new_unlocks.is_empty() else "ui/unlock")


func _on_tap(_p: Vector2) -> void:
	_tapped = 0


func _draw_screen(size: Vector2) -> void:
	var name: String = Track.load_file(Game.last_track).get("name", Game.last_track).to_upper()
	title("RESULTS - " + name, 24)
	var x0 := size.x / 2.0 - 200
	var y := 50.0
	UI.text(self, Vector2(x0, y), "POS  DRIVER              BEST LAP    PRIZE   PTS", UI.S, UI.DIM)
	y += 6
	var q := ceili(Game.last_order.size() / 2.0)
	for d in Game.last_order:
		y += 15
		if d.last_pos == q + 1:
			draw_line(Vector2(x0, y - 11), Vector2(x0 + 400, y - 11), Color(1, 0.4, 0.3, 0.6))
		var row := Rect2(x0 - 4, y - 11, 408, 14)
		if d.human:
			draw_rect(row, Color(d.color, 0.25))
		draw_rect(Rect2(x0 + 30, y - 9, 8, 10), d.color)
		var lap := "%.2f" % d.best_lap if d.best_lap > 0.0 else "-"
		var nm: String = (d.name if not d.human else "%s (%s)" % [d.name, d.label()]).substr(0, 18)
		var line := "%-4s     %-18s  %8s  %7s  %4d" % [UI.ordinal(d.last_pos), nm, lap, UI.money(d.last_prize + d.last_bonus), Catalog.POINTS[mini(d.last_pos - 1, 7)]]
		UI.text(self, Vector2(x0, y), line, UI.S, UI.INK if d.human else Color(0.8, 0.82, 0.9))
	y += 20
	if not Game.quick:
		centre("TOP %d QUALIFY" % q, y, UI.DIM)
		y += 14
	for n in _notes:
		centre(n.text, y, n.c)
		y += 13
	if t > 0.8:
		centre("PRESS A / ENTER TO CONTINUE", size.y - 14, UI.GOLD if int(t * 2) % 2 == 0 else UI.DIM)
