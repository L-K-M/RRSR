extends Screen
## Title menu with a computer race running behind it.

const TAGLINE := "ONE TO EIGHT PLAYERS  -  TOP-DOWN COMBAT RACING"
const ITEMS := ["CUPS", "QUICK RACE", "GARAGE", "OPTIONS", "CREDITS", "HOW TO PLAY", "QUIT"]
var sel := 0
var _attract: SubViewport


func _enter() -> void:
	Sfx.music("title")
	Game.humans.clear()
	_start_attract()


func _start_attract() -> void:
	var c := SubViewportContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.stretch = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.modulate = Color(0.55, 0.55, 0.65)
	c.show_behind_parent = true
	add_child(c)
	_attract = SubViewport.new()
	_attract.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	c.add_child(_attract)
	var tracks := Catalog.all_tracks()
	Game.start_quick(tracks[randi() % tracks.size()])
	var r := Race.new()
	r.attract = true
	_attract.add_child(r)


func _items() -> Array:
	return ITEMS if not OS.has_feature("mobile") and not OS.has_feature("web") else ITEMS.slice(0, 6)


func _input_screen() -> void:
	var items := _items()
	var r := nav(items.size(), sel)
	sel = r[0]
	var tap := take_tap()
	if tap >= 0:
		sel = tap
		r[1] = "accept"
	if r[1] != "accept":
		return
	match items[sel]:
		"CUPS":
			Game.quick = false
			Game.goto("ui/join")
		"QUICK RACE":
			Game.quick = true
			Game.goto("ui/join")
		"GARAGE":
			Game.goto("ui/garage")
		"OPTIONS":
			Game.goto("ui/options")
		"CREDITS":
			Game.goto("ui/credits")
		"HOW TO PLAY":
			Game.goto("ui/help")
		"QUIT":
			get_tree().quit()


func _draw() -> void:
	# The attract race is the background here; no scrolling ground.
	_draw_screen(get_viewport_rect().size)


func _draw_screen(size: Vector2) -> void:
	var logo := Art.tex("logo")
	if logo.get_width() > 64:
		draw_texture(logo, Vector2(floorf((size.x - logo.get_width()) / 2.0), 16))
	else:
		# No processed logo (art not generated): the name in the pixel font.
		UI.text(self, Vector2(0, 60), "RRSR", UI.L, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.text(self, Vector2(0, 88), "RADICAL RAMMING SPEED RACING", UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var items := _items()
	# A dark backing behind the tagline and the menu, so they read over the moving demo race.
	var width := maxf(244.0, UI.text_width(TAGLINE) + 24.0)
	var back := Rect2((size.x - width) / 2.0, 104.0, width, 140.0 + items.size() * 18.0 + 4.0 - 104.0)
	draw_rect(back, Color(0.02, 0.03, 0.08, 0.78))
	draw_rect(back, Color(1, 1, 1, 0.12), false, 1.0)
	centre(TAGLINE, 118, UI.INK)
	_rows = menu(items, sel, 140.0)
	centre("TAP OR PRESS A / SPACE / ENTER" if DisplayServer.is_touchscreen_available() else "A / SPACE / ENTER TO SELECT", size.y - 30, UI.DIM)
	centre("v" + ProjectSettings.get_setting("application/config/version", "0.1.0"), size.y - 12, UI.DIM)
