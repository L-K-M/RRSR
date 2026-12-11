extends Screen
## Season standings after each race; then the press room and shop, or the podium when the season is over.

var _footer := "PRESS A / ENTER - CUP COMPLETE"


func season_over() -> bool:
	return Game.season_over()


func _enter() -> void:
	Sfx.music("title")
	if not season_over():
		var next_id: String = Catalog.SERIES[Game.series].tracks[Game.round_index + 1]
		_footer = "PRESS A / ENTER - NEXT: " + Track.load_file(next_id).get("name", "").to_upper()


func _input_screen() -> void:
	if t < 0.6:
		return
	if Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("start") != "" or take_tap() >= 0:
		if season_over():
			Game.goto("ui/podium")
		elif not Press.pick().is_empty():
			Game.goto("ui/press")
		else:
			Game.goto("ui/shop")


func _on_tap(_p: Vector2) -> void:
	_tapped = 0


func _draw_screen(size: Vector2) -> void:
	var s: Dictionary = Catalog.SERIES[Game.series]
	title("%s CUP - AFTER ROUND %d OF %d" % [s.name, Game.round_index + 1, Game.series_length()], 24)
	var x0 := size.x / 2.0 - 190
	var y := 52.0
	UI.text(self, Vector2(x0, y), "     %-18s  %6s  %9s" % ["DRIVER", "POINTS", "MONEY"], UI.S, UI.DIM)
	var i := 0
	var level := false
	var previous: Driver = null
	for d in Game.standings():
		i += 1
		y += 15
		level = level or (previous != null and previous.points == d.points)
		previous = d
		if d.human:
			draw_rect(Rect2(x0 - 4, y - 11, 388, 14), Color(d.color, 0.25))
		draw_rect(Rect2(x0 + 12, y - 9, 8, 10), d.color)
		var nm: String = d.name.substr(0, 18)
		UI.text(self, Vector2(x0, y), "%-2d   %-18s  %6d  %9s" % [i, nm, d.points, UI.money(d.money) if d.human else ""], UI.S, UI.INK)
	if level:
		centre("LEVEL POINTS: MOST WINS, THEN MOST PODIUMS, THEN THE LATEST RACE", size.y - 30, UI.DIM)
	centre(_footer, size.y - 14, UI.GOLD)
