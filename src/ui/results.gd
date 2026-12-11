extends Screen
## Race results: finishing order, prize money, points, and race bonuses.

const LAP_COLUMN := Vector2(195, 71)
const PRIZE_COLUMN := Vector2(277, 62)
const POINTS_COLUMN := Vector2(350, 50)
const STATUS_X := 416.0

var _notes: Array[Dictionary] = []
var _track_name := ""


func _enter() -> void:
	Sfx.music("title")
	var name_on_track: String = Track.load_file(Game.last_track).get("name", Game.last_track)
	_track_name = name_on_track.to_upper()
	var fastest := Game.fastest_lap(Game.last_order)
	if fastest != null:
		_notes.append({"text": "FASTEST LAP %.2f: %s  +%s" % [fastest.best_lap, _who(fastest), UI.money(int(Catalog.FASTEST_LAP_BONUS * _mult()))], "c": UI.GOLD})
	var hitter := Game.most_hits(Game.last_order)
	if hitter != null:
		_notes.append({"text": "MOST WRECKS CAUSED (%d): %s  +%s" % [hitter.last_hits, _who(hitter), UI.money(int(Catalog.MOST_HITS_BONUS * _mult()))], "c": UI.GOLD})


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
	title("RESULTS - " + _track_name, 24)
	var x0 := size.x / 2.0 - 228.0
	var y := 50.0
	var has_dnf := Game.last_order.any(func(d): return not d.last_finished)
	UI.text(self, Vector2(x0, y), "POS", UI.S, UI.DIM)
	UI.text(self, Vector2(x0 + 64, y), "DRIVER", UI.S, UI.DIM)
	_number(Vector2(x0, y), LAP_COLUMN, "BEST LAP", UI.DIM)
	_number(Vector2(x0, y), PRIZE_COLUMN, "PRIZE", UI.DIM)
	_number(Vector2(x0, y), POINTS_COLUMN, "PTS", UI.DIM)
	if has_dnf:
		UI.text(self, Vector2(x0 + STATUS_X, y), "STATUS", UI.S, UI.DIM)
	y += 6
	for d in Game.last_order:
		y += 15
		var row := Rect2(x0 - 4, y - 11, 464, 14)
		if d.human:
			draw_rect(row, Color(d.color, 0.25))
		draw_rect(Rect2(x0 + 30, y - 9, 8, 10), d.color)
		var lap := "%.2f" % d.best_lap if d.best_lap > 0.0 else "-"
		var nm: String = (d.name if not d.human else "%s (%s)" % [d.name, d.label()]).substr(0, 18)
		var ink := UI.INK if d.human else Color(0.8, 0.82, 0.9)
		var at := Vector2(x0, y)
		var points: int = Catalog.POINTS[mini(d.last_pos - 1, Catalog.POINTS.size() - 1)]
		UI.text(self, at, UI.ordinal(d.last_pos), UI.S, ink)
		UI.text(self, at + Vector2(64, 0), nm, UI.S, ink)
		_number(at, LAP_COLUMN, lap, ink)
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
