class_name Track
extends Node2D
## Builds a circuit from a data file: centre line (closed Catmull-Rom spline through control points), road,
## kerbs, verge, walls and collision, start line, ramps and gaps, surface patches and decoration.
## Also answers questions for cars and AI: where is offset X, how far along is this point, what surface is here.

const STEP := 8.0
const GRID_ROW_SPACING := 44.0   ## longer than the longest car, so grid rows do not overlap
## rough: off-road cars (Car.offroad) lose less speed and grip there.
const SURFACES := {
	"asphalt": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"concrete": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"dirt": {"grip": 0.38, "drag": 45.0, "speed": 0.99, "rough": true},
	"grass": {"grip": 0.7, "drag": 150.0, "speed": 0.68, "rough": true},
	"sand": {"grip": 0.34, "drag": 55.0, "speed": 0.98, "rough": true},
	"snow": {"grip": 0.55, "drag": 90.0, "speed": 0.8, "rough": true},
	"packed_snow": {"grip": 0.72, "drag": 50.0, "speed": 0.95, "rough": true},
	"ice": {"grip": 0.16, "drag": 18.0, "speed": 0.97},
	"water": {"grip": 0.5, "drag": 280.0, "speed": 0.45, "rough": true},
	"oil": {"grip": 0.1, "drag": 18.0, "speed": 1.0},
	"gap": {"grip": 0.0, "drag": 0.0, "speed": 0.0},
}

var data := {}
var id := ""
var display_name := ""
var curve := Curve2D.new()
var length := 0.0
var half_width := 36.0
var width_profile: Array = []
var verge := 22.0
var road_surface := "asphalt"
var verge_surface := "grass"
var ground_surface := "grass"
var centre := PackedVector2Array()
var normals := PackedVector2Array()
var bounds := Rect2()
var patches: Array[Dictionary] = []    ## {surface, pos, radius, ttl}
var sections: Array[Dictionary] = []   ## full-width surface stretches along the centre line
var ramps: Array[Dictionary] = []      ## {from, to}
var gaps: Array[Dictionary] = []       ## {from, to}
var gates: Array[Dictionary] = []    ## {at, open, closed, phase, shut, body, shape, bar, lights}
var trains: Array[Dictionary] = []   ## {at, period, phase, speed, cars, reach, head, node, lights, hit}
var cars: Array = []                 ## set by the race; trains need to know who is on the crossing
var time := 0.0
var train_hits := 0                  ## for tests
var gate_blocks := 0                 ## ticks a closed gate held somebody up (tests)
var tall_props: Array[Dictionary] = [] ## artwork moves; the shadow stays at ground level

var _patch_layer: Node2D


static func load_file(track_id: String) -> Dictionary:
	var f := FileAccess.open("res://src/data/tracks/%s.json" % track_id, FileAccess.READ)
	if f == null:
		push_error("no track %s" % track_id)
		return {}
	return JSON.parse_string(f.get_as_text())


func build(d: Dictionary) -> void:
	data = d
	id = d.get("id", "")
	display_name = d.get("name", id)
	half_width = float(d.get("width", 72)) / 2.0
	width_profile = d.get("width_profile", [[0.0, 1.0], [0.16, 1.18], [0.32, 0.8], [0.5, 1.18], [0.68, 0.82], [0.84, 1.12], [1.0, 1.0]])
	verge = float(d.get("verge", 22))
	road_surface = d.get("road", "asphalt")
	verge_surface = d.get("verge_surface", d.get("ground", "grass"))
	ground_surface = d.get("ground", "grass")
	_build_curve(d.points)
	_sample()
	for section in d.get("sections", []):
		sections.append({"surface": section.surface, "from": float(section.from) * length, "to": float(section.to) * length})
	for p in d.get("patches", []):
		var pos: Vector2
		if p.has("pos"):
			pos = Vector2(p.pos[0], p.pos[1])
		else:
			var po := float(p.at) * length
			var t := tangent_at(po)
			pos = point_at(po) + Vector2(-t.y, t.x) * float(p.get("lat", 0))
		patches.append({"surface": p.surface, "pos": pos, "radius": float(p.radius), "ttl": -1.0})
	for f in d.get("features", []):
		var o: float = float(f.at) * length + float(f.get("skip", 0))
		match f.type:
			"ramp":
				ramps.append({"from": o, "to": o + 20.0})
			"gap":
				gaps.append({"from": o, "to": o + float(f.get("len", 56))})
			"gate":
				gates.append({"at": o, "open": float(f.get("open", 3.0)), "closed": float(f.get("closed", 2.0)),
					"phase": float(f.get("phase", 0.0)), "shut": false})
			"train":
				trains.append({"at": o, "period": float(f.get("period", 9.0)), "phase": float(f.get("phase", 0.0)),
					"speed": float(f.get("speed", 260.0)), "cars": int(f.get("cars", 3)), "head": -INF, "hit": {}})
	_build_ground()
	var scenery := preload("res://src/race/themed_scenery.gd").new()
	scenery.setup(self)
	add_child(scenery)
	_build_road()
	_build_features()
	_patch_layer = Node2D.new()
	add_child(_patch_layer)
	_build_patches()
	_build_walls()
	_build_start()
	_build_decor()


func _build_curve(points: Array) -> void:
	var pts: Array[Vector2] = []
	for p in points:
		pts.append(Vector2(p[0], p[1]))
	var n := pts.size()
	curve.bake_interval = 4.0
	for i in n + 1:
		var p := pts[i % n]
		var t := (pts[(i + 1) % n] - pts[(i - 1 + n) % n]) / 6.0
		curve.add_point(p, -t, t)
	length = curve.get_baked_length()


func _sample() -> void:
	var count := int(length / STEP)
	centre.resize(count)
	normals.resize(count)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in count:
		var o := i * length / count
		var p := curve.sample_baked(o)
		var t := (curve.sample_baked(fposmod(o + 2.0, length)) - curve.sample_baked(fposmod(o - 2.0, length))).normalized()
		centre[i] = p
		normals[i] = Vector2(-t.y, t.x)
		lo = lo.min(p)
		hi = hi.max(p)
	bounds = Rect2(lo, hi - lo).grow(half_width * 1.5 + verge + 260.0)


# --- Queries --------------------------------------------------------------

func point_at(o: float) -> Vector2:
	return curve.sample_baked(fposmod(o, length))


func heading_at(o: float) -> float:
	var t := point_at(o + 3.0) - point_at(o - 3.0)
	return t.angle() + PI / 2.0


func tangent_at(o: float) -> Vector2:
	return (point_at(o + 3.0) - point_at(o - 3.0)).normalized()


## Smooth width variation; profile fractions describe one complete closed lap.
func half_width_at(o: float) -> float:
	if width_profile.size() < 2 or length <= 0.0:
		return half_width
	var fraction := fposmod(o, length) / length
	for i in range(1, width_profile.size()):
		var a: Array = width_profile[i - 1]
		var b: Array = width_profile[i]
		if fraction <= float(b[0]):
			var blend := clampf((fraction - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
			blend = blend * blend * (3.0 - 2.0 * blend)
			return half_width * lerpf(float(a[1]), float(b[1]), blend)
	return half_width * float(width_profile[-1][1])


func offset_of(pos: Vector2) -> float:
	return curve.get_closest_offset(pos)


## Signed distance from the centre line (positive = right of the driving direction).
func lateral_of(pos: Vector2, o: float) -> float:
	var c := point_at(o)
	var t := tangent_at(o)
	var right := Vector2(-t.y, t.x)
	return (pos - c).dot(right)


func surface_at(pos: Vector2, o: float, lat: float) -> String:
	# Gaps first: an oil slick dropped over the water must not bridge it.
	if is_gap(o, lat):
		return "gap"
	for p in patches:
		if pos.distance_squared_to(p.pos) < p.radius * p.radius:
			return p.surface
	var width := half_width_at(o)
	if absf(lat) <= width + verge:
		for section in sections:
			var edge := _section_edges(section, lat, width + verge)
			if _in_span(o, edge.x, edge.y):
				return section.surface
	if absf(lat) <= width:
		return road_surface
	if absf(lat) <= width + verge:
		return verge_surface
	return ground_surface


func _section_edges(section: Dictionary, lateral: float, corridor_width := -1.0) -> Vector2:
	# A skewed, uneven boundary lets the unpaved surface spill into the verge.
	var width := corridor_width if corridor_width > 0.0 else half_width + verge
	var across := clampf(lateral / width, -1.0, 1.0)
	var stagger := 22.0 * across + 10.0 * sin(across * PI * 2.5)
	return Vector2(section.from + stagger, section.to + stagger * 0.8)


func ramp_at(o: float, lat: float) -> bool:
	if absf(lat) > half_width_at(o):
		return false
	for r in ramps:
		if _in_span(o, r.from, r.to):
			return true
	return false


func is_gap(o: float, lat: float) -> bool:
	if absf(lat) > half_width_at(o) + verge + 4.0:
		return false
	for g in gaps:
		if _in_span(o, g.from, g.to):
			return true
	return false


## Gaps between `o` and `o + ahead` (for the AI: go fast before a jump).
## Distance to the nearest closed gate or busy level crossing within `ahead` (or -1): the AI stops for it.
func stop_ahead(o: float, ahead: float) -> float:
	var best := -1.0
	for g in gates:
		var d := fposmod(g.at - o, length)
		if d < ahead and (g.shut or _gate_closes_in(g) < 1.2):
			best = d if best < 0.0 else minf(best, d)
	for tr in trains:
		var d := fposmod(tr.at - o, length)
		if d < ahead and _train_near(tr):
			best = d if best < 0.0 else minf(best, d)
	return best


func _gate_closes_in(g: Dictionary) -> float:
	var cycle: float = g.open + g.closed
	var tt := fposmod(time + g.phase, cycle)
	return g.open - tt if tt < g.open else 0.0


## A train is on the crossing or will reach it within about two seconds.
func _train_near(tr: Dictionary) -> bool:
	var length_px := float(tr.cars + 1) * 44.0
	var head: float = tr.head
	return head > -tr.speed * 2.2 and head - length_px < 40.0


func gap_ahead(o: float, ahead: float) -> bool:
	for g in gaps:
		var d := fposmod(g.from - o, length)
		if d < ahead:
			return true
	return false


## A respawn point that doesn't leave the car stuck in front of a jump with no run-up: anything from
## 320 px before a gap to its far edge moves past the gap.
func safe_respawn(o: float) -> float:
	for g in gaps:
		if _in_span(o, g.from - 320.0, g.to):
			return fposmod(g.to + 36.0, length)
	return o


## Is offset `o` a fair place to put a car back on the road: not in or just before a gap (see safe_respawn),
## not under a closed gate, not on a level crossing with a train coming.
func respawn_clear(o: float) -> bool:
	if safe_respawn(o) != o:
		return false
	for g in gates:
		if absf(_signed_gap(o, g.at)) < 40.0 and (g.shut or _gate_closes_in(g) < 1.0):
			return false
	for tr in trains:
		if absf(_signed_gap(o, tr.at)) < 60.0 and _train_near(tr):
			return false
	return true


## Does a shot moving from `a` to `b` hit a closed gate or a train?
func blocks_shot(a: Vector2, b: Vector2) -> bool:
	for g in gates:
		if not g.shut or not g.has("centre"):
			continue
		var along: Vector2 = g.across.orthogonal()
		var d0: float = (a - g.centre).dot(along)
		var d1: float = (b - g.centre).dot(along)
		if (signf(d0) != signf(d1) or minf(absf(d0), absf(d1)) < 6.0) and absf((b - g.centre).dot(g.across)) < g.half:
			return true
	for tr in trains:
		if tr.head == -INF or not tr.has("centre"):
			continue
		var rel: Vector2 = b - tr.centre
		var along_track: float = rel.dot(tr.dir)
		var length_px := float(tr.cars + 1) * 44.0
		if absf(rel.dot(tr.along)) < 14.0 and along_track < tr.head + 27.0 and along_track > tr.head - length_px - 20.0:
			return true
	return false


## Signed distance along the track from `b` to `a`, in -length/2 … length/2.
func _signed_gap(a: float, b: float) -> float:
	return wrapf(a - b, -length / 2.0, length / 2.0)


func _in_span(o: float, a: float, b: float) -> bool:
	var d := fposmod(o - a, length)
	return d <= b - a


func add_patch(surface: String, pos: Vector2, radius: float, ttl: float) -> void:
	var p := {"surface": surface, "pos": pos, "radius": radius, "ttl": ttl}
	var s := Sprite2D.new()
	s.texture = Art.tex("oil")
	s.position = pos
	s.rotation = randf() * TAU
	var k := radius * 2.2 / s.texture.get_size().x
	s.scale = Vector2(k, k)
	_patch_layer.add_child(s)
	p["node"] = s
	patches.append(p)


func tick(dt: float) -> void:
	time += dt
	_tick_gates()
	_tick_trains()
	for i in range(patches.size() - 1, -1, -1):
		var p := patches[i]
		if p.ttl < 0.0:
			continue
		p.ttl -= dt
		if p.ttl < 2.0 and p.has("node"):
			(p.node as Sprite2D).modulate.a = maxf(0.0, p.ttl / 2.0)
		if p.ttl <= 0.0:
			if p.has("node"):
				(p.node as Node).queue_free()
			patches.remove_at(i)


## Grid slot `i` (0 = pole): two columns behind the start line.
## How far behind the start line grid slot `i` is (negative), in two staggered columns. The spacing is
## measured along each column's own lane: on the inside of a bend the lane is shorter than the centre line,
## and spacing by the centre line put long cars on top of each other there.
func grid_offset(i: int) -> float:
	var want := 28.0 + (i / 2) * GRID_ROW_SPACING + (i % 2) * 14.0
	var side := _grid_side(i)
	var o := 0.0
	var walked := 0.0
	var prev := _grid_lane(o, side)
	while walked < want:
		o -= 2.0
		var p := _grid_lane(o, side)
		walked += p.distance_to(prev)
		prev = p
	return o


func grid_slot(i: int) -> Vector2:
	return _grid_lane(grid_offset(i), _grid_side(i))


static func _grid_side(i: int) -> float:
	return 1.0 if i % 2 == 0 else -1.0


func _grid_lane(o: float, side: float) -> Vector2:
	var t := tangent_at(o)
	return point_at(o) + Vector2(-t.y, t.x) * side * half_width_at(o) * 0.45


# --- Building -------------------------------------------------------------

func _textured_strip(left: PackedVector2Array, right: PackedVector2Array, tex: Texture2D, closed := true) -> MeshInstance2D:
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var size := tex.get_size()
	var n := left.size()
	var last := n if closed else n - 1
	for i in last:
		var j := (i + 1) % n
		for v in [left[i], right[i], left[j], left[j], right[i], right[j]]:
			verts.append(v)
			uvs.append(v / size)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.texture = tex
	mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	return mi


func _offset_loop(side: float, margin: float, prune := true) -> PackedVector2Array:
	## Centre line pushed sideways by `dist`; drops points that fold back on tight inner corners.
	var out := PackedVector2Array()
	var n := centre.size()
	for i in n:
		var o := float(i) * length / n
		var q := centre[i] + normals[i] * side * (half_width_at(o) + margin)
		if prune and out.size() > 0:
			var t := centre[(i + 1) % n] - centre[i]
			if (q - out[out.size() - 1]).dot(t) <= 0.0:
				continue
		out.append(q)
	return out


func _build_ground() -> void:
	var g := Polygon2D.new()
	# Much bigger than the circuit so a zoomed-out camera never sees past the edge of the world.
	var r := bounds.grow(1600.0)
	g.polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	g.texture = Art.tex(ground_surface)
	if data.get("theme", "") == "toys":
		g.texture = Art.tex("concrete")
	g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if data.get("theme", "") in ["tiny", "toys"]:
		g.texture_scale = Vector2.ONE * 2.4
	elif data.get("theme", "") == "giant":
		g.texture_scale = Vector2.ONE * 0.4
	var palettes := {"heaven": Color("a7d8f5"), "hell": Color("8e382b"), "fantasy": Color("af7bc9"),
		"tiny": Color("dfbb8e"), "toys": Color("d9b788"), "clockwork": Color("b2916c"),
		"sci_fi": Color("313b76"), "moon": Color("788399"), "storm": Color("6b6d9a"), "harbor": Color("e2aa7d")}
	g.modulate = palettes.get(data.get("theme", ""), Color.WHITE)
	if data.get("theme", "") in ["heaven", "sci_fi", "moon"]:
		g.texture = null
		g.modulate = Color.WHITE
		g.color = Color("8fc5eb") if data.theme == "heaven" else (Color("697587") if data.theme == "moon" else Color("11152f"))
	add_child(g)


func _build_road() -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in centre.size():
		var width := half_width_at(float(i) * length / centre.size())
		outer.append(centre[i] + normals[i] * (width + verge))
		inner.append(centre[i] - normals[i] * (width + verge))
	if verge_surface != ground_surface:
		var lo := PackedVector2Array()
		var li := PackedVector2Array()
		for i in centre.size():
			var width := half_width_at(float(i) * length / centre.size())
			lo.append(centre[i] + normals[i] * width)
			li.append(centre[i] - normals[i] * width)
		add_child(_textured_strip(outer, lo, Art.tex(verge_surface)))
		add_child(_textured_strip(li, inner, Art.tex(verge_surface)))
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	for i in centre.size():
		var width := half_width_at(float(i) * length / centre.size())
		l.append(centre[i] + normals[i] * width)
		r.append(centre[i] - normals[i] * width)
	var road := _textured_strip(l, r, Art.tex(road_surface))
	if data.get("theme", "") in ["sci_fi", "moon", "storm"]:
		road.modulate = Color("a0c5d8")
	add_child(road)
	for side in [1.0, -1.0]:
		var pieces: Array[PackedVector2Array] = []
		var points := PackedVector2Array()
		for i in centre.size():
			var o := float(i) * length / centre.size()
			var width := half_width_at(o)
			var unpaved := false
			for section in sections:
				var edge := _section_edges(section, side * width, width + verge)
				if _in_span(o, edge.x - STEP, edge.y + STEP):
					unpaved = true
					break
			if unpaved:
				if points.size() > 1:
					pieces.append(points)
				points = PackedVector2Array()
			else:
				points.append(centre[i] + normals[i] * side * (width - 2.0))
		if points.size() > 1:
			pieces.append(points)
		for piece in pieces:
			var k := Line2D.new()
			k.points = piece
			k.closed = sections.is_empty()
			k.width = 5.0
			k.texture = Art.tex("kerb")
			k.texture_mode = Line2D.LINE_TEXTURE_TILE
			k.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			k.joint_mode = Line2D.LINE_JOINT_ROUND
			if data.get("theme", "") in ["sci_fi", "moon", "storm"]:
				k.texture = null
				k.default_color = Color("68efff")
				k.width = 3.0
			add_child(k)


func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var wall_tex: Texture2D = Art.tex(data.get("wall", "tyrewall"))
	for side in [1.0, -1.0]:
		var loop := _offset_loop(side, verge + 3.0)
		var cp := CollisionPolygon2D.new()
		cp.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
		cp.polygon = loop
		body.add_child(cp)
		var w := Line2D.new()
		w.points = loop
		w.closed = true
		w.width = 8.0
		w.texture = wall_tex
		w.texture_mode = Line2D.LINE_TEXTURE_TILE
		w.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		w.joint_mode = Line2D.LINE_JOINT_ROUND
		if data.get("theme", "") in ["sci_fi", "moon", "storm"]:
			w.texture = null
			w.default_color = Color("4666a4")
		add_child(w)


func _build_start() -> void:
	var s := Sprite2D.new()
	s.texture = Art.checker()
	s.position = point_at(0.0)
	s.rotation = heading_at(0.0)
	s.scale = Vector2(half_width_at(0.0) * 2.0 / s.texture.get_size().x, 1.0)
	add_child(s)


func _cross_frame(o: float) -> Array:
	## Centre, along-road direction and across-road direction at offset `o`.
	var t := tangent_at(o)
	return [point_at(o), t, Vector2(-t.y, t.x)]


func _build_gate(g: Dictionary) -> void:
	var f := _cross_frame(g.at)
	var c: Vector2 = f[0]
	var n: Vector2 = f[2]
	var half := half_width_at(g.at) + verge + 6.0
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = c
	body.rotation = n.angle()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(half * 2.0, 8.0)
	shape.shape = rect
	shape.disabled = true
	body.add_child(shape)
	add_child(body)
	var bar := Line2D.new()
	bar.points = PackedVector2Array([c - n * half, c + n * half])
	bar.width = 6.0
	bar.texture = Art.tex("kerb")
	bar.texture_mode = Line2D.LINE_TEXTURE_TILE
	bar.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	bar.z_index = 2
	add_child(bar)
	var lights: Array = []
	for side in [-1.0, 1.0]:
		var post := Polygon2D.new()
		var p: Vector2 = c + n * (half + 6.0) * side
		post.polygon = PackedVector2Array([p + Vector2(-4, -4), p + Vector2(4, -4), p + Vector2(4, 4), p + Vector2(-4, 4)])
		post.color = Color("2c2c34")
		add_child(post)
		var lamp := Polygon2D.new()
		lamp.polygon = PackedVector2Array([p + Vector2(-2, -2), p + Vector2(2, -2), p + Vector2(2, 2), p + Vector2(-2, 2)])
		lamp.z_index = 2
		add_child(lamp)
		lights.append(lamp)
	g["body"] = body
	g["shape"] = shape
	g["bar"] = bar
	g["lights"] = lights
	g["centre"] = c
	g["across"] = n
	g["half"] = half


func _tick_gates() -> void:
	for g in gates:
		if not g.has("shape"):
			continue
		var cycle: float = g.open + g.closed
		var want: bool = fposmod(time + g.phase, cycle) >= g.open
		if want and not g.shut:
			# Never close on top of a car: wait until the gateway is clear.
			for car in cars:
				var rel: Vector2 = car.global_position - g.centre
				if absf(rel.dot(g.across.orthogonal())) < car.size.y * 0.6 + 6.0 and absf(rel.dot(g.across)) < g.half:
					want = false
					break
		g.shut = want
		if want:
			for car in cars:
				var rel2: Vector2 = car.global_position - g.centre
				if absf(rel2.dot(g.across)) < g.half and absf(rel2.dot(g.across.orthogonal())) < 40.0 and absf(car.speed()) < 10.0:
					gate_blocks += 1
		(g.shape as CollisionShape2D).disabled = not want
		(g.bar as Line2D).modulate = Color(1, 1, 1, 1.0) if want else Color(1, 1, 1, 0.18)
		var warn: bool = not want and _gate_closes_in(g) < 1.0
		for lamp in g.lights:
			(lamp as Polygon2D).color = Color("ff3030") if want or (warn and int(time * 6.0) % 2 == 0) else Color("40d050")


func _build_train(tr: Dictionary) -> void:
	var f := _cross_frame(tr.at)
	var c: Vector2 = f[0]
	var t: Vector2 = f[1]
	var n: Vector2 = f[2]
	var reach := bounds.size.length() * 0.6
	tr["centre"] = c
	tr["along"] = t
	tr["dir"] = n
	tr["reach"] = reach
	var sleepers := Line2D.new()
	sleepers.points = PackedVector2Array([c - n * reach, c + n * reach])
	sleepers.width = 26.0
	sleepers.texture = _sleeper_texture()
	sleepers.texture_mode = Line2D.LINE_TEXTURE_TILE
	sleepers.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(sleepers)
	for side in [-1.0, 1.0]:
		var rail := Line2D.new()
		rail.points = PackedVector2Array([c - n * reach + t * 7.0 * side, c + n * reach + t * 7.0 * side])
		rail.width = 2.0
		rail.default_color = Color("9a9aa6")
		add_child(rail)
	var lights: Array = []
	for side in [-1.0, 1.0]:
		var lamp := Polygon2D.new()
		var p: Vector2 = c + n * (half_width_at(tr.at) + verge + 10.0) * side - t * 18.0
		lamp.polygon = PackedVector2Array([p + Vector2(-3, -3), p + Vector2(3, -3), p + Vector2(3, 3), p + Vector2(-3, 3)])
		lamp.color = Color("401010")
		lamp.z_index = 2
		add_child(lamp)
		lights.append(lamp)
	tr["lights"] = lights
	var node := Node2D.new()
	node.z_index = 3
	node.rotation = n.angle() + PI / 2.0
	node.visible = false
	for i in tr.cars + 1:
		var body := Polygon2D.new()
		var y := float(i) * 44.0
		body.polygon = PackedVector2Array([Vector2(-11, y - 20), Vector2(11, y - 20), Vector2(11, y + 20), Vector2(-11, y + 20)])
		body.color = Color("2f5d3a") if i == 0 else Color("5a5f6a")
		node.add_child(body)
		var roof := Polygon2D.new()
		roof.polygon = PackedVector2Array([Vector2(-8, y - 16), Vector2(8, y - 16), Vector2(8, y + 16), Vector2(-8, y + 16)])
		roof.color = Color("4f8a5a") if i == 0 else Color("8a909c")
		node.add_child(roof)
		if i == 0:
			var nose := Polygon2D.new()
			nose.polygon = PackedVector2Array([Vector2(-11, y - 20), Vector2(11, y - 20), Vector2(0, y - 27)])
			nose.color = Color("f2c230")
			node.add_child(nose)
	add_child(node)
	tr["node"] = node


func _sleeper_texture() -> Texture2D:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 8:
		for x in 3:
			img.set_pixel(x, y, Color("5a3f2a"))
	return ImageTexture.create_from_image(img)


func _tick_trains() -> void:
	for tr in trains:
		if not tr.has("node"):
			continue
		var length_px := float(tr.cars + 1) * 44.0
		var travel: float = tr.reach * 2.0 + length_px
		var tt := fposmod(time + tr.phase, tr.period)
		var head: float = -tr.reach + tt * tr.speed
		var running: bool = tt * tr.speed < travel
		tr.head = head if running else -INF
		if not running:
			tr.hit = {}
		var node: Node2D = tr.node
		node.visible = running
		if running:
			node.position = tr.centre + tr.dir * head
		var near := _train_near(tr)
		for lamp in tr.lights:
			(lamp as Polygon2D).color = Color("ff3030") if near and int(time * 4.0) % 2 == 0 else Color("401010")
		if not running:
			continue
		for car in cars:
			if not car.active() or car.airborne > 0.0 or tr.hit.has(car):
				continue
			var rel: Vector2 = car.global_position - tr.centre
			var along := rel.dot(tr.dir)
			var side := rel.dot(tr.along)
			if absf(side) < 11.0 + car.size.x * 0.5 and along < head + 20.0 and along > head - length_px - 20.0:
				tr.hit[car] = true
				train_hits += 1
				car.velocity += tr.dir * 240.0
				car.take_damage(60.0, null)


func _build_features() -> void:
	for g in gates:
		_build_gate(g)
	for tr in trains:
		_build_train(tr)
	for r in ramps:
		var s := Sprite2D.new()
		s.texture = Art.tex("ramp")
		var o: float = (r.from + r.to) / 2.0
		s.position = point_at(o)
		s.rotation = heading_at(o)
		var ts := s.texture.get_size()
		s.scale = Vector2(half_width_at(o) * 2.0 / ts.x, 22.0 / ts.y)
		add_child(s)
	for g in gaps:
		var l := PackedVector2Array()
		var r := PackedVector2Array()
		var o: float = g.from
		while o <= g.to + 0.1:
			var w := half_width_at(o) + verge + 6.0
			var c := point_at(o)
			var t := tangent_at(o)
			var n := Vector2(-t.y, t.x)
			l.append(c + n * w)
			r.append(c - n * w)
			o += 4.0
		add_child(_textured_strip(l, r, Art.tex("water"), false))


func _build_patches() -> void:
	for section in sections:
		var span: float = section.to - section.from
		var count := maxi(1, ceili(span / STEP))
		for band in 12:
			var left := PackedVector2Array()
			var right := PackedVector2Array()
			var a := lerpf(-1.0, 1.0, float(band) / 12.0)
			var b := lerpf(-1.0, 1.0, float(band + 1) / 12.0)
			var edge_a := _section_edges(section, a, 1.0)
			var edge_b := _section_edges(section, b, 1.0)
			for i in count + 1:
				var t := float(i) / count
				var oa := lerpf(edge_a.x, edge_a.y, t)
				var ob := lerpf(edge_b.x, edge_b.y, t)
				left.append(point_at(oa) + tangent_at(oa).orthogonal() * a * (half_width_at(oa) + verge))
				right.append(point_at(ob) + tangent_at(ob).orthogonal() * b * (half_width_at(ob) + verge))
			_patch_layer.add_child(_textured_strip(left, right, Art.tex(section.surface), false))
	for p in patches:
		var poly := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 20:
			pts.append(p.pos + Vector2.from_angle(TAU * i / 20.0) * p.radius)
		poly.polygon = pts
		poly.texture = Art.tex(p.surface)
		poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_patch_layer.add_child(poly)


func _build_decor() -> void:
	var dec: Dictionary = data.get("decor", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(dec.get("seed", 1))
	var kinds: Array = dec.get("props", ["tree"])
	var count := int(dec.get("count", 120))
	var theme: String = data.get("theme", "")
	if theme in ["heaven", "sci_fi"]:
		count = 0
	elif theme in ["tiny", "toys"]:
		count = mini(count, 30)
		kinds = ["drums", "cones"]
	var placed := 0
	var tries := 0
	var layer := Node2D.new()
	add_child(layer)
	while placed < count and tries < count * 30:
		tries += 1
		var p := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
		var kind: String = kinds[rng.randi() % kinds.size()]
		var size := float(Art.PROP_SIZE.get(kind, 28)) * rng.randf_range(0.85, 1.2) * float(dec.get("scale", 1.0))
		var near := curve.get_closest_point(p)
		if near.distance_to(p) < half_width_at(curve.get_closest_offset(p)) + verge + 12.0 + size * 0.5:
			continue
		var s := Sprite2D.new()
		s.texture = Art.tex(kind)
		s.position = p
		if kind in ["house", "shed", "stand"]:
			# Buildings line up with the nearest stretch of road.
			var o := curve.get_closest_offset(p)
			s.rotation = tangent_at(o).angle() + (PI if rng.randf() < 0.5 else 0.0)
		elif kind in ["tree", "pine", "snowpine", "bush", "rock", "tyres", "cactus", "drums", "cones"]:
			s.rotation = rng.randf() * TAU
		var k := size / maxf(s.texture.get_size().x, s.texture.get_size().y)
		s.scale = Vector2(k, k)
		if kind in ["tree", "pine", "snowpine", "cactus", "house", "shed", "stand"]:
			var shadow := Sprite2D.new()
			shadow.texture = s.texture
			shadow.position = p + Vector2(3, 4)
			shadow.rotation = s.rotation
			shadow.scale = s.scale
			shadow.modulate = Color(0.05, 0.04, 0.03, 0.26)
			layer.add_child(shadow)
			tall_props.append({"node": s, "base": p, "height": size * 0.24})
		layer.add_child(s)
		placed += 1


func update_prop_depth(camera_position: Vector2) -> void:
	for prop in tall_props:
		var node: Sprite2D = prop.node
		var base: Vector2 = prop.base
		node.position = base + ((base - camera_position) * 0.035).limit_length(prop.height)
