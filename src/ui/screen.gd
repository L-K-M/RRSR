class_name Screen
extends Control
## Base for the menu screens: draws everything itself (crisp at 640x360), menus driven by any device.
## Subclasses override _draw_screen() and _input_screen(), and use menu() for simple vertical lists.

var t := 0.0
var _bg: Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg = Art.tex("grass")
	_enter()


func _enter() -> void:
	pass


func _process(dt: float) -> void:
	t += dt
	_input_screen()
	# A pointer over a row says it can be clicked.
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
	queue_redraw()


func _input_screen() -> void:
	pass


func _draw() -> void:
	var size := get_viewport_rect().size
	# Slowly scrolling dimmed ground behind every menu, tiled by one draw call instead of a loop of
	# draw_texture over every tile (about 240 draws at 1280x720 before).
	var ts := _bg.get_size()
	var off := Vector2(fmod(t * 12.0, ts.x), fmod(t * 6.0, ts.y))
	draw_texture_rect(_bg, Rect2(-off, size + off), true, Color(0.32, 0.34, 0.45))
	_draw_screen(size)


func _draw_screen(_size: Vector2) -> void:
	pass


func title(s: String, y := 30.0, c := UI.GOLD) -> void:
	UI.text(self, Vector2(0, y), s, UI.M, c, HORIZONTAL_ALIGNMENT_CENTER, get_viewport_rect().size.x)


func centre(s: String, y: float, c := UI.INK, size := UI.S) -> void:
	UI.text(self, Vector2(0, y), s, size, c, HORIZONTAL_ALIGNMENT_CENTER, get_viewport_rect().size.x)


func panel(r: Rect2, accent := Color.TRANSPARENT) -> void:
	draw_rect(r, UI.PANEL)
	draw_rect(r, Color(1, 1, 1, 0.12), false, 1.0)
	if accent.a > 0.0:
		draw_rect(Rect2(r.position, Vector2(3, r.size.y)), accent)


## Rectangles for simultaneous per-player panels. Up to four share one row; more use two centred rows.
func player_panel_rect(i: int, count: int, top: float, bottom: float) -> Rect2:
	var size := get_viewport_rect().size
	var rows := 1 if count <= 4 else 2
	var cols := ceili(float(count) / rows)
	var row := i / cols
	var col := i % cols
	var in_row := mini(cols, count - row * cols)
	var gap := 10.0 if rows == 1 else 8.0
	var w := minf((size.x - gap * (in_row + 1)) / in_row, 230.0)
	var total := w * in_row + gap * (in_row - 1)
	var h := (bottom - top - gap * (rows - 1)) / rows
	return Rect2((size.x - total) / 2.0 + col * (w + gap), top + row * (h + gap), w, h)


## A list or grid that scrolls: small arrows above and below it show that rows are hidden there.
func scroll_marks(r: Rect2, above: bool, below: bool, top: float, bottom: float) -> void:
	var x := r.position.x + r.size.x / 2.0
	if above:
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, top - 1), Vector2(x + 4, top - 1), Vector2(x, top - 5)]), UI.GOLD)
	if below:
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, bottom + 1), Vector2(x + 4, bottom + 1), Vector2(x, bottom + 5)]), UI.GOLD)


## A vertical list; returns the row rectangles for touch hit tests.
func menu(items: Array, selected: int, top: float, width := 220.0) -> Array[Rect2]:
	var size := get_viewport_rect().size
	var rows: Array[Rect2] = []
	for i in items.size():
		var r := Rect2((size.x - width) / 2.0, top + i * 18.0, width, 16.0)
		rows.append(r)
		var on := i == selected
		# The pointer's row is lit a little, the selected row (keyboard, pad or touch) stays gold.
		draw_rect(r, Color(1, 0.85, 0.3, 0.22) if on else (Color(1, 1, 1, 0.14) if i == _hover else Color(0, 0, 0, 0.35)))
		UI.text(self, r.position + Vector2(0, 12), str(items[i]), UI.S, UI.GOLD if on else UI.INK, HORIZONTAL_ALIGNMENT_CENTER, width)
	return rows


## Menu navigation from any device. Returns "accept", "back" or "" and moves `sel` in place via the callable.
func nav(count: int, sel: int, device := "") -> Array:
	var up := Devices.just_pressed(device, "up") if device != "" else Devices.any_just_pressed("up") != ""
	var down := Devices.just_pressed(device, "down") if device != "" else Devices.any_just_pressed("down") != ""
	if up:
		sel = (sel + count - 1) % count
		Sfx.play("move", -6.0)
	if down:
		sel = (sel + 1) % count
		Sfx.play("move", -6.0)
	var act := ""
	var acc := Devices.just_pressed(device, "accept") if device != "" else Devices.any_just_pressed("accept") != ""
	var bk := Devices.just_pressed(device, "back") if device != "" else Devices.any_just_pressed("back") != ""
	if acc:
		act = "accept"
		Sfx.play("select", -4.0)
	elif bk:
		act = "back"
	return [sel, act]


var _rows: Array[Rect2] = []
var _tapped := -1
var _hover := -1    ## the row under the pointer, or -1; it never moves the selection


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _row_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in _rows.size():
			if _rows[i].has_point(event.position):
				_tapped = i
				accept_event()
				return
		_on_tap(event.position)


func _row_at(pos: Vector2) -> int:
	for i in _rows.size():
		if _rows[i].has_point(pos):
			return i
	return -1


func _on_tap(_pos: Vector2) -> void:
	pass


## One tap on a menu row since last frame (or -1).
func take_tap() -> int:
	var i := _tapped
	_tapped = -1
	return i
