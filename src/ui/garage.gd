extends Screen
## The collection: every car in a grid (locked ones as dark shapes) and a card for the highlighted one.

const COLS := 12
const CELL := Vector2(24, 32)
const GRID_POS := Vector2(14, 44)
const BACK_SIZE := Vector2(72, 20)
const LOCKED_PAINT := Color("5c6378")   ## a cool grey silhouette, the same for every unowned car

var sel := 0
var _ids: Array[String] = []


func _enter() -> void:
	Sfx.music("title")
	_ids = Cars.sorted(Cars.ids())


func _input_screen() -> void:
	var n := _ids.size()
	var dir := 0
	if Devices.any_just_pressed("left") != "":
		dir = -1
	elif Devices.any_just_pressed("right") != "":
		dir = 1
	elif Devices.any_just_pressed("up") != "":
		dir = -COLS
	elif Devices.any_just_pressed("down") != "":
		dir = COLS
	if dir != 0:
		sel = posmod(sel + dir, n)
		Sfx.play("move", -6.0)
	if Devices.any_just_pressed("back") != "" and t > 0.3:
		Game.goto("ui/title")


func _on_tap(pos: Vector2) -> void:
	var cell := ((pos - GRID_POS) / CELL).floor()
	if _back_rect(get_viewport_rect().size).has_point(pos):
		Game.goto("ui/title")
		return
	var i := int(cell.y) * COLS + int(cell.x)
	if cell.x >= 0 and cell.x < COLS and cell.y >= 0 and i < _ids.size():
		sel = i
		return
	# A tap on the details card does nothing; only a tap in the margins leaves the screen.
	if not _card_rect(get_viewport_rect().size).has_point(pos):
		Game.goto("ui/title")


## The details card to the right of the grid (same rect as drawn).
func _card_rect(size: Vector2) -> Rect2:
	return Rect2(GRID_POS.x + COLS * CELL.x + 8, 40, size.x - (GRID_POS.x + COLS * CELL.x + 8) - 10, size.y - 62)


## A visible way out for a touch player: a chip above the details card, clear of the title and grid.
func _back_rect(size: Vector2) -> Rect2:
	return Rect2(size.x - BACK_SIZE.x - 6.0, 4.0, BACK_SIZE.x, BACK_SIZE.y)


func _draw_screen(size: Vector2) -> void:
	title("GARAGE - %d OF %d CARS" % [Garage.count(), _ids.size()], 24)
	for i in _ids.size():
		var id: String = _ids[i]
		var cell := Rect2(GRID_POS + Vector2(i % COLS, i / COLS) * CELL, CELL - Vector2(2, 2))
		var c := Cars.get_car(id)
		var on := i == sel
		var have := Garage.is_unlocked(id)
		# A locked slot is a cool grey shape on a slightly lighter cell, not a black hole on black.
		draw_rect(cell, Color(1, 0.85, 0.3, 0.3) if on else (Color(0.11, 0.12, 0.18) if not have else Color(0, 0, 0, 0.35)))
		var tex := Art.painted_car(id, c.show_color if have else LOCKED_PAINT)
		var sc := minf(1.0, minf((cell.size.x - 4) / tex.get_width(), (cell.size.y - 4) / tex.get_height()))
		draw_set_transform(cell.get_center(), 0.0, Vector2(sc, sc))
		draw_texture(tex, -tex.get_size() / 2.0, Color.WHITE if have else Color(0.78, 0.82, 0.95))
		draw_set_transform(Vector2.ZERO)
	var r := _card_rect(size)
	panel(r)
	var id: String = _ids[sel]
	var c := Cars.get_car(id)
	var have := Garage.is_unlocked(id)
	CarCard.sprite(self, id, c.show_color, r.position + Vector2(r.size.x / 2.0, 60), CarCard.fit(id, Vector2(r.size.x - 30, 96), 3), not have)
	UI.text(self, Vector2(r.position.x, r.position.y + 128), c.name if have else "? ? ?", UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	UI.text(self, Vector2(r.position.x, r.position.y + 141), CarCard.kind(id), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	UI.text(self, Vector2(r.position.x, r.position.y + 154), UI.money(c.price) if have else "LOCKED", UI.S, UI.GOLD if have else UI.BAD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	CarCard.stats(self, r.position + Vector2(10, 162), r.size.x - 20, id, "", not have)
	if not have:
		UI.text(self, Vector2(r.position.x, r.end.y - 22), "WIN IT: FINISH IN THE TOP 3", UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		UI.text(self, Vector2(r.position.x, r.end.y - 10), "OF A CUP RACE", UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var back := _back_rect(size)
	draw_rect(back, Color(0.02, 0.03, 0.07, 0.82))
	draw_rect(back, Color(1, 0.85, 0.3, 0.5), false, 1.0)
	UI.text(self, back.position + Vector2(0, 14), "<  BACK", UI.S, UI.GOLD if not DisplayServer.is_touchscreen_available() else UI.INK, HORIZONTAL_ALIGNMENT_CENTER, back.size.x)
	centre("ARROWS / STICK: BROWSE   TAP BACK OR B / ESC: LEAVE" if DisplayServer.is_touchscreen_available() else "ARROWS / STICK: BROWSE   B / ESC: BACK", size.y - 10, UI.DIM)
