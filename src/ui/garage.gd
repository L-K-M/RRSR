extends Screen
## The collection: every car in a grid (locked ones as grey shapes) and a card for the highlighted one. The grid
## shows ROWS rows at a time and scrolls to keep the highlighted car in view; a tap on the strip above or below it
## pages it, and the mouse wheel scrolls it.

const COLS := 12
const ROWS := 9                  ## rows on screen at once
const CELL := Vector2(24, 32)
const GRID_POS := Vector2(14, 44)
const STRIP := 10.0              ## height of the paging strips above and below the grid
const BACK_SIZE := Vector2(72, 20)
const LOCKED_PAINT := Color("5c6378")   ## a cool grey silhouette, the same for every unowned car

var sel := 0
var _ids: Array[String] = []
var _top := 0                    ## the first row on screen


func _enter() -> void:
	Sfx.music("title")
	_ids = Cars.sorted(Cars.ids())


func _input_screen() -> void:
	var to := sel
	if Devices.any_just_pressed("left") != "":
		to = posmod(sel - 1, _ids.size())
	elif Devices.any_just_pressed("right") != "":
		to = posmod(sel + 1, _ids.size())
	elif Devices.any_just_pressed("up") != "":
		to = _vertical(-1)
	elif Devices.any_just_pressed("down") != "":
		to = _vertical(1)
	if to != sel:
		sel = to
		_follow()
		Sfx.play("move", -6.0)
	if Devices.any_just_pressed("back") != "" and t > 0.3:
		Game.goto("ui/title")


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll(-1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()
		return
	super(event)


func _on_tap(pos: Vector2) -> void:
	if _back_rect(get_viewport_rect().size).has_point(pos):
		Game.goto("ui/title")
		return
	var grid := _grid_rect()
	if grid.has_point(pos):
		var cell := ((pos - GRID_POS) / CELL).floor()
		var i := (int(cell.y) + _top) * COLS + int(cell.x)
		if i < _ids.size():
			sel = i
		return
	# The strips above and below the grid page it, a tap on the details card does nothing, and only a tap in the
	# margins leaves the screen.
	if Rect2(grid.position.x, grid.position.y - STRIP, grid.size.x, STRIP).has_point(pos):
		_scroll(-ROWS)
	elif Rect2(grid.position.x, grid.end.y, grid.size.x, STRIP).has_point(pos):
		_scroll(ROWS)
	elif not _card_rect(get_viewport_rect().size).has_point(pos):
		Game.goto("ui/title")


## The car above or below the highlighted one, wrapping round within its column (the last row may be short).
func _vertical(step: int) -> int:
	var to := sel + step * COLS
	if to >= 0 and to < _ids.size():
		return to
	var col := sel % COLS
	if step > 0:
		return col
	return col + (_ids.size() - 1 - col) / COLS * COLS


func _row_count() -> int:
	return ceili(_ids.size() / float(COLS))


## Scrolls just far enough to show the highlighted car.
func _follow() -> void:
	var row := sel / COLS
	_top = clampi(_top, row - ROWS + 1, row)


## Scrolls by whole rows and takes the highlight along, so it stays on screen and the arrows carry on from there.
func _scroll(rows: int) -> void:
	var top := clampi(_top + rows, 0, maxi(_row_count() - ROWS, 0))
	if top == _top:
		return
	# The highlight keeps its row on screen; in a short last row it moves to the last car.
	var row := clampi(sel / COLS - _top, 0, ROWS - 1)
	sel = mini((top + row) * COLS + sel % COLS, _ids.size() - 1)
	_top = top
	Sfx.play("move", -6.0)


## The part of the grid on screen.
func _grid_rect() -> Rect2:
	return Rect2(GRID_POS, CELL * Vector2(COLS, ROWS))


## The details card to the right of the grid (same rect as drawn).
func _card_rect(size: Vector2) -> Rect2:
	return Rect2(GRID_POS.x + COLS * CELL.x + 8, 40, size.x - (GRID_POS.x + COLS * CELL.x + 8) - 10, size.y - 62)


## A visible way out for a touch player: a chip above the details card, clear of the title and grid.
func _back_rect(size: Vector2) -> Rect2:
	return Rect2(size.x - BACK_SIZE.x - 6.0, 4.0, BACK_SIZE.x, BACK_SIZE.y)


func _draw_screen(size: Vector2) -> void:
	title("GARAGE - %d OF %d CARS" % [Garage.count(), _ids.size()], 24)
	for i in range(_top * COLS, mini((_top + ROWS) * COLS, _ids.size())):
		var id: String = _ids[i]
		var cell := Rect2(GRID_POS + Vector2(i % COLS, i / COLS - _top) * CELL, CELL - Vector2(2, 2))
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
	var grid := _grid_rect()
	scroll_marks(grid, _top > 0, _top + ROWS < _row_count(), grid.position.y - 1, grid.end.y - 1)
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
