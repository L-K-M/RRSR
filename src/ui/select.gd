extends Screen
## Cup selection, or paged circuit selection for a quick race.

var sel := 0
const PAGE_SIZE := 8
var _tracks := Catalog.all_tracks()
var _track_names := {}


func _labels() -> Array:
	if Game.quick:
		return _tracks.map(func(id): return _track_names[id])
	return Catalog.SERIES.map(func(s): return "%s CUP  -  %d RACES  -  PRIZES x%.1f" % [s.name, s.tracks.size(), s.prize])


func _enter() -> void:
	Sfx.music("title")
	for id in _tracks:
		_track_names[id] = Track.load_file(id).get("name", id).to_upper()


func _input_screen() -> void:
	var items := _labels()
	var r := nav(items.size(), sel)
	sel = r[0]
	var tap := take_tap()
	if tap >= 0:
		if Game.quick:
			var start := int(sel / PAGE_SIZE) * PAGE_SIZE
			var count := mini(PAGE_SIZE, _tracks.size() - start)
			if tap == count:
				sel = maxi(0, start - PAGE_SIZE)
			elif tap == count + 1:
				sel = mini(_tracks.size() - 1, start + PAGE_SIZE)
			else:
				sel = start + tap
				r[1] = "accept"
		else:
			sel = tap
			r[1] = "accept"
	if r[1] == "back":
		Game.goto("ui/join")
	elif r[1] == "accept":
		if Game.quick:
			Game.start_quick(_tracks[sel])
		else:
			Game.start_season(sel)
		Game.goto("ui/cars")


func _draw_screen(size: Vector2) -> void:
	title("CHOOSE A CIRCUIT" if Game.quick else "CHOOSE A CUP")
	if Game.quick:
		var start := int(sel / PAGE_SIZE) * PAGE_SIZE
		var items := _labels().slice(start, mini(start + PAGE_SIZE, _tracks.size()))
		items.append("< PREVIOUS PAGE")
		items.append("NEXT PAGE >")
		_rows = menu(items, sel - start, 65.0, 420.0)
		centre("CIRCUITS %d-%d OF %d" % [start + 1, mini(start + PAGE_SIZE, _tracks.size()), _tracks.size()], 258, UI.DIM)
	else:
		_rows = menu(_labels(), sel, 90.0, 420.0)
	if not Game.quick:
		var s: Dictionary = Catalog.SERIES[sel]
		centre("FOUR RACES. SCORE POINTS IN EVERY ROUND TO WIN THE CUP.", 190, UI.DIM)
		centre("PRIZE MONEY BUYS REPAIRS, WEAPONS, PARTS AND CARS BETWEEN RACES.", 204, UI.DIM)
		var names := (s.tracks as Array).map(func(id): return _track_names[id])
		centre(" > ".join(names.slice(0, 2)), 228, UI.INK)
		centre(" > ".join(names.slice(2, 4)), 242, UI.INK)
	var laps: int = int(Game.settings.laps)
	centre("%d PLAYER%s  -  %d CARS  -  %d LAP%s" % [Game.humans.size(), "" if Game.humans.size() == 1 else "S", maxi(int(Game.settings.cars), Game.humans.size() + 1), laps, "" if laps == 1 else "S"], size.y - 24, UI.DIM)
