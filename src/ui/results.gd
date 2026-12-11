extends Screen
## Race results: finishing order, prize money, points, and race bonuses. A Knockout race is ordered by rounds
## won, so it shows them in place of the best lap.

## Each numeric column is its left edge and width, measured from the table's left edge.
## The pixel font is 7 px a character: the widest heading or value of a column is 8 characters.
const NAME_CHARS := 13
const TIME_COLUMN := Vector2(159, 56)
const GAP_COLUMN := Vector2(219, 49)
const LAP_COLUMN := Vector2(276, 56)
const PRIZE_COLUMN := Vector2(336, 49)
const POINTS_COLUMN := Vector2(389, 21)
const TABLE_WIDTH := 410.0
const STATUS_X := 416.0   ## DNF marker, just past the table's right edge
const TAKEDOWNS_COLUMN := Vector2(336, 74)   ## Quick Race only: the space a cup uses for prize and points

var _notes: Array[Dictionary] = []
var _track_name := ""


func _enter() -> void:
	Sfx.music("title")
	var name_on_track: String = Track.load_file(Game.last_track).get("name", Game.last_track)
	_track_name = name_on_track.to_upper()
	var fastest := Game.fastest_lap(Game.last_order)
	if fastest != null:
		var line := "FASTEST LAP %.2f: %s" % [fastest.best_lap, _who(fastest)]
		_notes.append({"text": _bonus(line, Catalog.FASTEST_LAP_BONUS), "c": UI.GOLD})
	var hitter := Game.most_hits(Game.last_order)
	if hitter != null:
		var line := "MOST WRECKS CAUSED (%d): %s" % [hitter.last_hits, _who(hitter)]
		_notes.append({"text": _bonus(line, Catalog.MOST_HITS_BONUS), "c": UI.GOLD})
	for record in Game.new_records:
		var was := "" if float(record.previous) <= 0.0 else "  (WAS %.2f)" % float(record.previous)
		_notes.append({"text": "NEW LAP RECORD %.2f: %s%s" % [record.time, _who(record.driver), was], "c": UI.GOLD})


func _bonus(line: String, amount: int) -> String:
	if Game.quick:
		return line
	return "%s  +%s" % [line, UI.money(int(amount * Catalog.SERIES[Game.series].prize))]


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
	title("RESULTS - " + _track_name, 24)
	var x0 := floorf(size.x / 2.0 - TABLE_WIDTH / 2.0)
	var y := 50.0
	var has_dnf := Game.last_order.any(func(d): return not d.last_finished)
	UI.text(self, Vector2(x0, y), "POS", UI.S, UI.DIM)
	UI.text(self, Vector2(x0 + 64, y), "DRIVER", UI.S, UI.DIM)
	var knockout := Game.quick and Game.quick_rules == Game.QuickRules.KNOCKOUT
	_number(Vector2(x0, y), TIME_COLUMN, "TIME", UI.DIM)
	_number(Vector2(x0, y), GAP_COLUMN, "GAP", UI.DIM)
	_number(Vector2(x0, y), LAP_COLUMN, "ROUNDS" if knockout else "BEST LAP", UI.DIM)
	if Game.quick:
		_number(Vector2(x0, y), TAKEDOWNS_COLUMN, "TAKEDOWNS", UI.DIM)
	else:
		_number(Vector2(x0, y), PRIZE_COLUMN, "PRIZE", UI.DIM)
		_number(Vector2(x0, y), POINTS_COLUMN, "PTS", UI.DIM)
	if has_dnf:
		UI.text(self, Vector2(x0 + STATUS_X, y), "STATUS", UI.S, UI.DIM)
	y += 6
	# The winner's time is the reference for everyone else's gap; nobody has one without a finisher.
	var winner := Game.last_order[0] if not Game.last_order.is_empty() else null
	if winner != null and winner.finish_time <= 0.0:
		winner = null
	for d in Game.last_order:
		y += 15
		var row := Rect2(x0 - 4, y - 11, TABLE_WIDTH + 8.0, 14)
		if d.human:
			draw_rect(row, Color(d.color, 0.25))
		draw_rect(Rect2(x0 + 30, y - 9, 8, 10), d.color)
		var lap := "%.2f" % d.best_lap if d.best_lap > 0.0 else "-"
		var nm: String = (d.name if not d.human else "%s (%s)" % [d.name, d.label()]).substr(0, NAME_CHARS)
		var ink := UI.INK if d.human else Color(0.8, 0.82, 0.9)
		var at := Vector2(x0, y)
		var points: int = Catalog.POINTS[mini(d.last_pos - 1, Catalog.POINTS.size() - 1)]
		var finished := d.finish_time > 0.0
		var gap := ""
		if finished and d != winner:
			gap = "+%.3f" % (d.finish_time - winner.finish_time)
		UI.text(self, at, UI.ordinal(d.last_pos), UI.S, ink)
		UI.text(self, at + Vector2(64, 0), nm, UI.S, ink)
		_number(at, TIME_COLUMN, UI.race_time(d.finish_time) if finished else "-", ink)
		_number(at, GAP_COLUMN, gap, ink)
		_number(at, LAP_COLUMN, str(d.last_rounds) if knockout else lap, ink)
		if Game.quick:
			_number(at, TAKEDOWNS_COLUMN, str(d.last_hits), ink)
		else:
			_number(at, PRIZE_COLUMN, UI.money(d.last_prize + d.last_bonus), ink)
			_number(at, POINTS_COLUMN, str(points), ink)
		if not d.last_finished:
			UI.text(self, at + Vector2(STATUS_X, 0), "DNF", UI.S, UI.DIM)
	y += 20
	for n in _notes:
		centre(n.text, y, n.c)
		y += 13
	if has_dnf:
		centre("DNF: DID NOT FINISH", y, UI.DIM)
	if t > 0.8:
		centre("PRESS A / ENTER TO CONTINUE", size.y - 14, UI.GOLD if int(t * 2) % 2 == 0 else UI.DIM)


# Each numeric column stores its left edge and width for both the heading and rows.
func _number(at: Vector2, column: Vector2, value: String, ink: Color) -> void:
	UI.text(self, at + Vector2(column.x, 0), value, UI.S, ink, HORIZONTAL_ALIGNMENT_RIGHT, column.y)
