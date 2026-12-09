extends Node2D
## What lies under a road in the sky: the clouds and stars far below it, which drift behind it. The worlds'
## landmarks are scenery (Track.LANDMARKS), and the moon's craters lie on its ground (GroundCover).

const SKY_DEPTH := -500.0   ## the clouds and stars under a road in the sky, which drift behind it

var _socks: Array[Sprite2D] = []
var theme := ""
var background: Array[Vector2] = []   ## clouds and stars far below a sky road


func setup(track: Track) -> void:
	theme = str(track.data.get("theme", ""))
	if not theme in ["heaven", "sci_fi"]:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(track.data.get("decor", {}).get("seed", 1))
	# Far below the road the sky shrinks towards the camera centre, so it needs a wider area to fill the view.
	var area := track.bounds.grow(900.0)
	for i in 500:
		background.append(Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)))
	var sky := Node2D.new()
	sky.draw.connect(_draw_sky.bind(sky))
	track.elevation.level(SKY_DEPTH).add_child(sky)


func _draw_sky(ci: CanvasItem) -> void:
	for p in background:
		if theme == "heaven":
			ci.draw_circle(p, 14, Color(0.86, 0.96, 1.0, 0.45))
			ci.draw_circle(p + Vector2(14, 2), 10, Color(0.86, 0.96, 1.0, 0.45))
		else:
			ci.draw_circle(p, 2.0, Color("a9c7e8"))


## Clip the poles to the outer rim of the course. The sleeve extends across the track's
## tangent, in the same direction as a car at that station gets pushed.
func build_windsocks(track: Track) -> void:
	var top := track.elevation.level(Life.POLE)
	for i in 8:
		var o := (float(i) + 0.5) * track.length / 8.0
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := track.point_at(o) + track.right_at(o) * side * (track.edge_reach(o, side) + 3.0)
		if track._on_alternate(at, 18.0) or track.on_railway(at, 18.0) or not track.near_wall(at, 12.0):
			continue
		if track.props.any(func(prop: Dictionary) -> bool: return track.prop_gap(prop, at) < 15.0):
			continue
		var sock := Sprite2D.new()
		sock.texture = Art.tex("life_flags")
		sock.hframes = SheetQuads.GRID.x
		sock.vframes = SheetQuads.GRID.y
		sock.centered = false
		sock.offset = Vector2(-Life.POLE_X, -sock.texture.get_height() * 0.5 / sock.vframes)
		sock.position = at
		sock.rotation = track.tangent_at(o).orthogonal().angle()
		top.add_child(sock)
		_socks.append(sock)
	update_windsocks(track.gust(), track.time)


func update_windsocks(wind: float, seconds: float) -> void:
	var row: int = Life.WINGS[int(seconds * 6.0) % Life.WINGS.size()]
	for sock in _socks:
		sock.frame_coords = Vector2i(3, row)
		sock.flip_h = wind < 0.0
		var width := float(sock.texture.get_width()) / sock.hframes
		sock.offset.x = Life.POLE_X - width if sock.flip_h else -Life.POLE_X
		sock.scale.x = lerpf(0.25, 1.45, absf(wind))
