extends Node2D
## Original, code-drawn landmarks give each world a readable silhouette at racing speed.

## Upright landmarks (drawn side-on) lean away from the camera about their base line: the local y of the
## ground they stand on. The rest lie flat.
const UPRIGHT_BASE := {"alps": 28.0, "castle": 35.0, "fantasy": 34.0, "storm": 44.0}
const MAX_LEAN := 0.45
const SKY_DEPTH := -500.0   ## the clouds and stars under a road in the sky, which drift behind it

## A landmark stands about 40 px beyond its own wall (70 on the toy tracks). On the inside of a tight bend, or
## beside another stretch of road, that spot can be nearer a wall, or inside one: no landmark goes there.
const WALL_CLEARANCE := 30.0
## Nor does a landmark cover a railway line, where the trains would run through it. Most landmark drawings reach
## 50 to 65 px from their centre.
const RAILWAY_CLEARANCE := 60.0

## How far a landmark's drawing reaches from its middle, by theme, or by theme and variant where the variants
## differ. Scenery keeps this far away (Track._build_decor).
const REACH := {"alps": 56.0, "heaven": 56.0, "hell": 42.0, "castle": 66.0, "fantasy": 48.0, "harbor": 56.0,
	"giant": 28.0, "clockwork": 42.0, "storm": 52.0, "sci_fi": 37.0, "moon": 37.0}
const VARIANT_REACH := {"beach": [30.0, 38.0, 82.0], "tiny": [89.0, 70.0, 92.0], "toys": [89.0, 70.0, 92.0]}

var theme := ""
var landmarks: Array[Dictionary] = []
var background: Array[Vector2] = []   ## moon craters on the ground, or clouds and stars far below a sky road
var camera := Vector2.INF   ## camera centre, once the race has one (upright landmarks only)


func setup(track: Track) -> void:
	theme = str(track.data.get("theme", ""))
	if theme.is_empty():
		return
	if theme in ["heaven", "sci_fi", "moon"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(track.data.get("decor", {}).get("seed", 1))
		var deep := theme != "moon"
		# Far below the road the sky shrinks towards the camera centre, so it needs a wider area to fill the view.
		var area := track.bounds.grow(900.0 if deep else 300.0)
		for i in (500 if deep else 300):
			background.append(Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)))
		if deep:
			var sky := Node2D.new()
			sky.draw.connect(_draw_sky.bind(sky))
			track.elevation.level(SKY_DEPTH).add_child(sky)
	for i in 20:
		var o := track.length * (float(i) + 0.1) / 20.0
		var side := -1.0 if i % 2 == 0 else 1.0
		var distance := track.edge_reach(o, side) + (100.0 if theme in ["tiny", "toys"] else 68.0) - track.verge - Track.WALL_GAP
		var pos := track.point_at(o) + track.right_at(o) * side * distance
		var variant := i % 3
		var reach: float = VARIANT_REACH[theme][variant] if VARIANT_REACH.has(theme) else REACH.get(theme, 60.0)
		if track.inside_walls(pos) or track.near_wall(pos, WALL_CLEARANCE) or track.on_railway(pos, RAILWAY_CLEARANCE):
			continue
		if track.on_water(pos, reach):
			continue
		landmarks.append({"pos": pos, "variant": variant, "reach": reach})


## Only upright landmarks change with the camera; the sky below a road moves with its Elevation level.
func set_camera(centre: Vector2) -> void:
	if not UPRIGHT_BASE.has(theme):
		return
	camera = centre
	queue_redraw()


## Shears an upright landmark at `pos` so its base line stays put and its top leans away from the camera, as
## far as a thing that tall would in Elevation's perspective.
static func lean(pos: Vector2, base_y: float, centre: Vector2) -> Transform2D:
	var l := ((pos - centre) / Elevation.CAMERA_HEIGHT).limit_length(MAX_LEAN)
	return Transform2D(Vector2.RIGHT, Vector2.DOWN - l, pos + l * base_y)


func _draw_sky(ci: CanvasItem) -> void:
	for p in background:
		if theme == "heaven":
			ci.draw_circle(p, 14, Color(0.86, 0.96, 1.0, 0.45))
			ci.draw_circle(p + Vector2(14, 2), 10, Color(0.86, 0.96, 1.0, 0.45))
		else:
			ci.draw_circle(p, 2.0, Color("a9c7e8"))


func _draw() -> void:
	if theme == "moon":
		for p in background:
			draw_circle(p, 10, Color("556273"))
			draw_circle(p + Vector2(-2, -2), 7, Color("7e8998"))
	for mark in landmarks:
		if UPRIGHT_BASE.has(theme) and camera.is_finite():
			draw_set_transform_matrix(lean(mark.pos, UPRIGHT_BASE[theme], camera))
		else:
			draw_set_transform(mark.pos)
		var variant: int = mark.variant
		match theme:
			"alps":
				draw_colored_polygon(PackedVector2Array([Vector2(-48, 28), Vector2(-7, -48), Vector2(44, 28)]), Color("708595"))
				draw_colored_polygon(PackedVector2Array([Vector2(-25, -14), Vector2(-7, -48), Vector2(15, -14), Vector2(4, -19), Vector2(-5, -12), Vector2(-14, -19)]), Color("f2f9fb"))
				draw_rect(Rect2(25, -30, 22, 18), Color("d94044"))
				draw_rect(Rect2(34, -27, 4, 12), Color.WHITE)
				draw_rect(Rect2(30, -23, 12, 4), Color.WHITE)
			"heaven":
				for x in [-34.0, -12.0, 12.0, 34.0]:
					draw_circle(Vector2(x, 3), 22.0, Color("d9f2ff"))
				draw_circle(Vector2(0, -9), 25.0, Color("f5fcff"))
				draw_arc(Vector2(0, -34), 18, 0, TAU, 24, Color("ffe082"), 3)
			"hell":
				draw_circle(Vector2.ZERO, 42, Color("341921"))
				draw_circle(Vector2.ZERO, 29, Color("a62e22"))
				draw_colored_polygon(PackedVector2Array([Vector2(-22, 12), Vector2(-6, -25), Vector2(2, -8), Vector2(14, -33), Vector2(23, 13)]), Color("ff8f2c"))
				draw_circle(Vector2(0, 7), 8, Color("ffe283"))
			"castle":
				draw_rect(Rect2(-33, -25, 78, 60), Color(0.0, 0.0, 0.0, 0.28))
				draw_rect(Rect2(-37, -29, 74, 58), Color("4b5262"))
				draw_rect(Rect2(-33, -25, 66, 50), Color("939da5"))
				draw_rect(Rect2(-33, -25, 8, 50), Color("707d89"))
				for y in [-16.0, -4.0, 8.0, 20.0]:
					draw_line(Vector2(-25, y), Vector2(32, y), Color("747e89"), 1)
					for x in [-16.0, 4.0, 24.0]:
						draw_line(Vector2(x, y), Vector2(x, y + 6), Color("747e89"), 1)
				for x in [-30.0, -10.0, 10.0, 30.0]:
					draw_rect(Rect2(x - 6, -37, 12, 13), Color("657483"))
					draw_rect(Rect2(x - 4, -35, 8, 7), Color("a8b5b8"))
				draw_rect(Rect2(-8, -8, 16, 33), Color("35313e"))
				draw_rect(Rect2(-5, -3, 10, 28), Color("725945"))
				draw_rect(Rect2(-23, -19, 5, 9), Color("414652"))
				draw_rect(Rect2(18, -19, 5, 9), Color("414652"))
				draw_line(Vector2(25, -38), Vector2(25, -56), Color("e9dfc1"), 2)
				draw_colored_polygon(PackedVector2Array([Vector2(25, -55), Vector2(43, -50), Vector2(25, -45)]), Color("d94e53"))
			"fantasy":
				draw_circle(Vector2(4, 19), 28, Color(0, 0, 0, 0.25))
				draw_rect(Rect2(-10, -4, 20, 38), Color("795665"))
				draw_rect(Rect2(-7, -4, 14, 34), Color("ead3ad"))
				draw_circle(Vector2(0, -10), 28, Color("743e74"))
				draw_circle(Vector2(0, -13), 24, Color("d25aa7"))
				for p in [Vector2(-12, -15), Vector2(4, -23), Vector2(14, -7)]:
					draw_circle(p, 5, Color("ffeac7"))
			"beach":
				if variant == 0:
					draw_circle(Vector2.ZERO, 30, Color("d24f5f"))
					draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(-30, 0), Vector2(-20, -22)]), Color("ffe6bd"))
					draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(30, 0), Vector2(20, 22)]), Color("ffe6bd"))
				elif variant == 1:
					draw_circle(Vector2(5, 7), 20, Color(0, 0, 0, 0.2))
					for a in 6:
						var angle := TAU * a / 6.0
						var tip := Vector2.from_angle(angle) * 38.0
						var wing := Vector2.from_angle(angle + PI / 2.0) * 7.0
						draw_colored_polygon(PackedVector2Array([Vector2.ZERO, tip * 0.55 + wing, tip, tip * 0.55 - wing]), Color("247b56"))
					draw_circle(Vector2.ZERO, 6, Color("a87843"))
				else:
					draw_circle(Vector2.ZERO, 82, Color("f2e7bf"))
					draw_circle(Vector2.ZERO, 75, Color("49a8b7"))
					draw_arc(Vector2.ZERO, 61, 0.2, 2.5, 20, Color("96d9da"), 3)
			"harbor":
				draw_rect(Rect2(-49, -26, 98, 52), Color("2e7889"))
				draw_colored_polygon(PackedVector2Array([Vector2(-36, -14), Vector2(30, -14), Vector2(42, 0), Vector2(30, 14), Vector2(-36, 14)]), Color("e7d2a6"))
				draw_rect(Rect2(-13, -9, 30, 18), Color("9d5148"))
				draw_rect(Rect2(-5, -6, 12, 12), Color("e4e8d9"))
			"tiny", "toys":
				if variant == 0:
					draw_circle(Vector2(60, 0), 29, Color("eef4e8"))
					draw_circle(Vector2(60, 0), 18, Color("69544c"))
					draw_circle(Vector2.ZERO, 57, Color("e2e9dc"))
					draw_circle(Vector2.ZERO, 45, Color("6b4030"))
					draw_circle(Vector2(-8, -8), 29, Color("966348"))
				elif variant == 1:
					draw_rect(Rect2(-65, -24, 130, 48), Color("d85e4e"))
					for x in [-40.0, 0.0, 40.0]:
						draw_circle(Vector2(x, 0), 12, Color("f58e72"))
				else:
					draw_line(Vector2(-75, 0), Vector2(70, 0), Color("f1d16b"), 20)
					draw_colored_polygon(PackedVector2Array([Vector2(70, -10), Vector2(92, 0), Vector2(70, 10)]), Color("e9c5a2"))
			"giant":
				for x in [-18.0, 0.0, 18.0]:
					draw_rect(Rect2(x - 5, -1, 10, 9), Color("e9d1a8"))
					draw_colored_polygon(PackedVector2Array([Vector2(x - 7, 0), Vector2(x, -8), Vector2(x + 7, 0)]), Color("bd4c46"))
			"clockwork":
				draw_circle(Vector2.ZERO, 38, Color("59432f"))
				draw_circle(Vector2.ZERO, 29, Color("c89347"))
				draw_circle(Vector2.ZERO, 9, Color("59432f"))
				for a in 8:
					draw_circle(Vector2.from_angle(TAU * a / 8.0) * 35.0, 7, Color("b87a32"))
			"storm":
				for x in [-28.0, -8.0, 14.0, 30.0]:
					draw_circle(Vector2(x, -6), 22, Color("555a70"))
				draw_colored_polygon(PackedVector2Array([Vector2(2, 3), Vector2(-10, 29), Vector2(0, 25), Vector2(-4, 44), Vector2(17, 14), Vector2(7, 17)]), Color("ffe272"))
			"sci_fi", "moon":
				draw_circle(Vector2.ZERO, 37, Color("202943"))
				draw_arc(Vector2.ZERO, 32, 0, TAU, 32, Color("5de4eb") if theme != "storm" else Color("c9b7ff"), 3)
				if theme == "moon":
					draw_circle(Vector2(-10, -5), 10, Color("667189"))
					draw_circle(Vector2(12, 9), 7, Color("667189"))
				else:
					draw_colored_polygon(PackedVector2Array([Vector2(-18, 16), Vector2(0, -25), Vector2(18, 16)]), Color("477d9c"))
					draw_line(Vector2(-18, 16), Vector2(18, 16), Color("a4fbff"), 3)
	draw_set_transform(Vector2.ZERO)
