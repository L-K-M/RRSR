extends Screen
## Cup selection, or paged circuit and rules selection for a quick race.

const RULE_NAMES := ["CLASSIC", "STOCK", "MAYHEM", "KNOCKOUT"]
const RULE_DESCRIPTIONS := [
	"STANDARD COMBAT AND SUPPLIES",
	"NO WEAPONS. TURBO SUPPLIES.",
	"MORE AMMO, RAM PLATES, FASTER REFILLS",
	"PLAYERS ONLY. LAST CAR ON THE SCREEN WINS EACH ROUND.",
]

var sel := 0
const PAGE_SIZE := 8
var _tracks := Catalog.all_tracks()
var _track_names := {}
var _rules_row := Rect2()
var _displayed_page_start := 0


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
	if Game.quick:
		if Devices.any_just_pressed("left") != "":
			_select_rules(Game.quick_rules - 1)
		elif Devices.any_just_pressed("right") != "":
			_select_rules(Game.quick_rules + 1)
	var tap := take_tap()
	if tap >= 0:
		if Game.quick:
			sel = _displayed_page_start + tap
			r[1] = "accept"
		else:
			sel = tap
			r[1] = "accept"
	if r[1] == "back":
		Game.goto("ui/join")
	elif r[1] == "accept":
		if Game.quick:
			if not _rules_playable():
				Sfx.play("error", -4.0)
				return
			Game.start_quick(_tracks[sel], Game.quick_rules)
		else:
			Game.start_season(sel)
		Game.goto("ui/cars")


func _draw_screen(size: Vector2) -> void:
	if Game.quick:
		title("CHOOSE A CIRCUIT", 22)
		_rules_row = Rect2((size.x - 420.0) / 2.0, 38, 420, 28)
		var width := _rules_row.size.x / RULE_NAMES.size()
		for i in RULE_NAMES.size():
			var tab := Rect2(_rules_row.position + Vector2(i * width, 0), Vector2(width - 2, _rules_row.size.y))
			var selected := i == Game.quick_rules
			draw_rect(tab, UI.GOLD if selected else UI.PANEL)
			var label: String = RULE_NAMES[i]
			if selected:
				label = "<  %s  >" % label
				draw_string(UI.font(), tab.position + Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, UI.S, UI.BG)
			else:
				UI.text(self, tab.position + Vector2(0, 18), label, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x)
		centre(RULE_DESCRIPTIONS[Game.quick_rules], 82, UI.INK)
		var start := int(sel / PAGE_SIZE) * PAGE_SIZE
		var end := mini(start + PAGE_SIZE, _tracks.size())
		_displayed_page_start = start
		_rows = menu(_labels().slice(start, end), sel - start, 94.0, 420.0)
		_draw_pagination(size.x, start, end)
		if Records.best(_tracks[sel]) > 0.0:
			centre("LAP RECORD %s  %s" % [UI.time(Records.best(_tracks[sel])), Records.holder(_tracks[sel])], 296, UI.GOLD)
	else:
		title("CHOOSE A CUP")
		_rows = menu(_labels(), sel, 90.0, 420.0)
	if not Game.quick:
		var s: Dictionary = Catalog.SERIES[sel]
		centre("FOUR RACES. SCORE POINTS IN EVERY ROUND TO WIN THE CUP.", 190, UI.DIM)
		centre("PRIZE MONEY BUYS REPAIRS, WEAPONS, PARTS AND CARS BETWEEN RACES.", 204, UI.DIM)
		var names := (s.tracks as Array).map(func(id): return _track_names[id])
		centre(" > ".join(names.slice(0, 2)), 228, UI.INK)
		centre(" > ".join(names.slice(2, 4)), 242, UI.INK)
	if not _rules_playable():
		centre("KNOCKOUT NEEDS %d OR MORE PLAYERS" % Game.KNOCKOUT_MIN_PLAYERS, size.y - 24, UI.BAD)
		return
	var laps: int = int(Game.settings.laps)
	centre("%d PLAYER%s  -  %d CARS  -  %d LAP%s" % [Game.humans.size(), "" if Game.humans.size() == 1 else "S", Game.field_size(), laps, "" if laps == 1 else "S"], size.y - 24, UI.DIM)


## Knockout is a contest between players; the other rule sets work for anyone.
func _rules_playable() -> bool:
	return not Game.quick or Game.quick_rules != Game.QuickRules.KNOCKOUT or Game.humans.size() >= Game.KNOCKOUT_MIN_PLAYERS


func _page_button(width: float, index: int) -> Rect2:
	var left := floorf((width - 420.0) / 2.0)
	return Rect2(left + index * 305.0, 248, 115, 24)


func _draw_pagination(width: float, start: int, end: int) -> void:
	var labels := ["< PREV PAGE", "NEXT PAGE >"]
	for i in labels.size():
		var button := _page_button(width, i)
		var enabled := start > 0 if i == 0 else end < _tracks.size()
		if enabled:
			panel(button)
		UI.text(self, button.position + Vector2(0, 16), labels[i], UI.S,
			UI.INK if enabled else UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, button.size.x)
	centre("CIRCUITS %d-%d OF %d" % [start + 1, end, _tracks.size()], 264, UI.INK)


func _on_tap(pos: Vector2) -> void:
	if not Game.quick:
		return
	if _rules_row.has_point(pos):
		var fraction := (pos.x - _rules_row.position.x) / _rules_row.size.x
		_select_rules(floori(fraction * RULE_NAMES.size()))
		accept_event()
		return
	for i in 2:
		if not _page_button(get_viewport_rect().size.x, i).has_point(pos):
			continue
		var start := int(sel / PAGE_SIZE) * PAGE_SIZE
		var next := start + (-PAGE_SIZE if i == 0 else PAGE_SIZE)
		if next >= 0 and next < _tracks.size():
			sel = next
			Sfx.play("move", -6.0)
		accept_event()
		return


func _select_rules(index: int) -> void:
	var rules := posmod(index, RULE_NAMES.size()) as Game.QuickRules
	if Game.quick_rules == rules:
		return
	Game.quick_rules = rules
	Sfx.play("move", -6.0)
