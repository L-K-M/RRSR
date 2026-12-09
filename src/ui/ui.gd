class_name UI
## Shared look for menus and HUD: the pixel font, colours, and a few drawing helpers.

const INK := Color("f4f0e6")
const DIM := Color("8a90a8")
const GOLD := Color("ffd84a")
const BAD := Color("ff6b5e")
const BG := Color("0c0e1c")
const PANEL := Color(0.05, 0.06, 0.12, 0.82)
## The pixel font is drawn on an 11-pixel grid: use these sizes.
const S := 11
const M := 22
const L := 44

static var _font: Font


static func font() -> Font:
	if _font == null:
		for p in ["res://assets/fonts/pixel.ttf", "res://assets/fonts/pixel.otf"]:
			if ResourceLoader.exists(p):
				_font = load(p)
				break
		if _font == null:
			_font = ThemeDB.fallback_font
		elif _font is FontFile:
			var ff := _font as FontFile
			ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			ff.hinting = TextServer.HINTING_NONE
			ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return _font


static func text(ci: CanvasItem, pos: Vector2, s: String, size: int = S, c: Color = INK, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f := font()
	ci.draw_string(f, pos + Vector2(1, 1), s, align, width, size, Color(0, 0, 0, 0.85 * c.a))
	ci.draw_string(f, pos, s, align, width, size, c)


static func text_width(s: String, size: int = S) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dTH" % n
	match n % 10:
		1: return "%dST" % n
		2: return "%dND" % n
		3: return "%dRD" % n
	return "%dTH" % n


static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + "$" + s + out


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = S
	return t


## The minimap rectangle in a view of `view` size for a track with `bounds`: at most max_w x max_h,
## at the bottom middle, keeping the track's aspect. Empty when the bounds are degenerate.
static func minimap_rect(view: Vector2, bounds: Rect2, max_w := 150.0, max_h := 84.0) -> Rect2:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Rect2()
	var s := minf(max_w / bounds.size.x, max_h / bounds.size.y)
	var size := bounds.size * s
	return Rect2(Vector2(view.x / 2.0 - size.x / 2.0, view.y - size.y - 4.0), size)


## Where a world point `p` falls in the minimap `rect` of a track with `bounds`.
static func minimap_point(rect: Rect2, bounds: Rect2, p: Vector2) -> Vector2:
	return rect.position + (p - bounds.position) / bounds.size * rect.size
