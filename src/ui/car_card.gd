class_name CarCard
## Drawing helpers shared by the car screens (pick, shop, garage, unlock): a scaled car sprite and stat bars.

const GOOD := Color("6fdc6f")


## The car seen from above, nose up, scaled by a whole number and centred on `centre`.
static func sprite(ci: CanvasItem, id: String, c: Color, centre: Vector2, scale: float, locked := false) -> void:
	var tex := Art.painted_car(id, c)
	ci.draw_set_transform(centre, 0.0, Vector2(scale, scale))
	if locked:
		ci.draw_texture(tex, -tex.get_size() / 2.0, Color(0, 0, 0, 0.75))
	else:
		ci.draw_texture(tex, -tex.get_size() / 2.0 + Vector2(1, 1.5), Color(0, 0, 0, 0.35))
		ci.draw_texture(tex, -tex.get_size() / 2.0)
	ci.draw_set_transform(Vector2.ZERO)


## The largest whole-number scale (at most `most`) that fits the car into a box.
static func fit(id: String, box: Vector2, most := 4) -> float:
	var s := Art.car(id).get_size()
	return float(clampi(int(minf(box.x / s.x, box.y / s.y)), 1, most))


## "CLASS B  PICKUP"
static func kind(id: String) -> String:
	var c := Cars.get_car(id)
	return "CLASS %s  %s" % [c.class, Cars.BODIES[c.body].name]


## Six stat bars from `pos` (top left), `width` wide; 12 px per row. With `compare`, segments this car
## gains over that one are green and the ones it loses are red.
static func stats(ci: CanvasItem, pos: Vector2, width: float, id: String, compare := "", dim := false) -> void:
	var label_w := 62.0
	var seg := (width - label_w) / 10.0
	for i in Cars.STATS.size():
		var s: Array = Cars.STATS[i]
		var y := pos.y + i * 12.0
		UI.text(ci, Vector2(pos.x, y + 9), s[0], UI.S, UI.DIM)
		var r := Cars.rating(id, s[1])
		var other := Cars.rating(compare, s[1]) if compare != "" else r
		for k in 10:
			var cell := Rect2(pos.x + label_w + k * seg, y + 2, seg - 1.0, 7)
			var col := Color(1, 1, 1, 0.12)
			if k < mini(r, other):
				col = UI.DIM if dim else UI.GOLD
			elif k < r:
				col = GOOD
			elif k < other:
				col = UI.BAD
			ci.draw_rect(cell, col)

## Compact stat bars for simultaneous eight-player panels: three-letter labels and tighter rows.
static func mini_stats(ci: CanvasItem, pos: Vector2, width: float, id: String, compare := "", dim := false) -> void:
	var label_w := 24.0
	var seg := (width - label_w) / 10.0
	for i in Cars.STATS.size():
		var s: Array = Cars.STATS[i]
		var y := pos.y + i * 10.0
		UI.text(ci, Vector2(pos.x, y + 8), str(s[0]).substr(0, 3), UI.S, UI.DIM)
		var r := Cars.rating(id, s[1])
		var other := Cars.rating(compare, s[1]) if compare != "" else r
		for k in 10:
			var cell := Rect2(pos.x + label_w + k * seg, y + 1, seg - 1.0, 6)
			var col := Color(1, 1, 1, 0.12)
			if k < mini(r, other):
				col = UI.DIM if dim else UI.GOLD
			elif k < r:
				col = GOOD
			elif k < other:
				col = UI.BAD
			ci.draw_rect(cell, col)
