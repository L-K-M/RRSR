extends Screen
## Season: choose the series. Quick race: choose the circuit.

var sel := 0
var _tracks := ["greenfield", "red_mesa", "frostbite"]


func _labels() -> Array:
	if Game.quick:
		return _tracks.map(func(id): return Track.load_file(id).get("name", id).to_upper())
	return Catalog.SERIES.map(func(s): return "%s SERIES  -  %d CIRCUITS  -  PRIZES x%.1f" % [s.name, s.tracks.size(), s.prize])


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var items := _labels()
	var r := nav(items.size(), sel)
	sel = r[0]
	var tap := take_tap()
	if tap >= 0:
		sel = tap
		r[1] = "accept"
	if r[1] == "back":
		Game.goto("ui/join")
	elif r[1] == "accept":
		if Game.quick:
			Game.start_quick(_tracks[sel])
		else:
			Game.start_season(sel)
		Game.goto("race/race")


func _draw_screen(size: Vector2) -> void:
	title("CHOOSE A CIRCUIT" if Game.quick else "CHOOSE A SERIES")
	_rows = menu(_labels(), sel, 90.0, 420.0)
	if not Game.quick:
		var s: Dictionary = Catalog.SERIES[sel]
		centre("FINISH IN THE TOP HALF TO QUALIFY. MISS IT AND LOSE A LICENCE POINT (3 EACH).", 190, UI.DIM)
		centre("PRIZE MONEY BUYS REPAIRS, WEAPONS, PARTS AND FASTER CARS BETWEEN RACES.", 204, UI.DIM)
		var names := (s.tracks as Array).map(func(id): return Track.load_file(id).get("name", id).to_upper())
		centre(" > ".join(names), 228, UI.INK)
	centre("%d PLAYER%s  -  %d CARS  -  %d LAPS" % [Game.humans.size(), "" if Game.humans.size() == 1 else "S", maxi(int(Game.settings.cars), Game.humans.size() + 1), int(Game.settings.laps)], size.y - 24, UI.DIM)
