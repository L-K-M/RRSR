class_name Track
extends Node2D
## Builds a circuit from a data file: centre line (closed Catmull-Rom spline through control points), road,
## kerbs, verge, walls and collision, start line, ramps and gaps, surface patches and decoration.
## Also answers questions for cars and AI: where is offset X, how far along is this point, what surface is here.
##
## The centre line may cross itself (a figure of eight). Where it does, the walls and kerbs of each stretch are
## cut so both roads stay open, and cars follow their own stretch with offset_near() instead of the global
## closest point, which would jump to the other road in the middle of the crossing.
##
## A bridge feature raises a stretch of road to level 1. Where a bridge passes over the other road of a crossing
## the roads do not meet (an overpass): each level has its own walls and car collision layer, the deck is drawn
## over the road below, and weapons, explosions and oil only touch cars on their own level.

const STEP := 8.0
## How far along the road offset_near() looks from the previous offset; far less than the loop of any crossing.
const TRACK_WINDOW := 160.0
## rough: off-road cars (Car.offroad) lose less speed and grip there.
const SURFACES := {
	"asphalt": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"concrete": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"dirt": {"grip": 0.8, "drag": 80.0, "speed": 0.86, "rough": true},
	"grass": {"grip": 0.7, "drag": 150.0, "speed": 0.68, "rough": true},
	"sand": {"grip": 0.6, "drag": 180.0, "speed": 0.6, "rough": true},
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
var verge := 22.0
var road_surface := "asphalt"
var verge_surface := "grass"
var ground_surface := "grass"
var centre := PackedVector2Array()
var normals := PackedVector2Array()
var bounds := Rect2()
var patches: Array[Dictionary] = []    ## {surface, pos, radius, ttl}
var ramps: Array[Dictionary] = []      ## {from, to}
var gaps: Array[Dictionary] = []       ## {from, to}
var gates: Array[Dictionary] = []    ## {at, open, closed, phase, shut, body, shape, bar, lights}
var trains: Array[Dictionary] = []   ## {at, period, phase, speed, cars, reach, head, node, lights, hit}
var pads: Array[Dictionary] = []      ## {from, to, lat, level}: boost pads
var bridges: Array[Dictionary] = []   ## {from, to}: raised road (level 1)
var overpasses: Array[Dictionary] = []  ## {pos, a, b, upper}: crossings where a bridge passes over the other road
var crossings: Array[Dictionary] = []  ## {pos, a, b, busy_a, busy_b, lamps}: the centre line passes `pos` at offsets a < b
var cars: Array = []                 ## set by the race; trains need to know who is on the crossing
var time := 0.0
var train_hits := 0                  ## for tests
var gate_blocks := 0                 ## ticks a closed gate held somebody up (tests)
var wall_segments := PackedVector2Array()  ## pairs of points: every ground wall's collision segments
var pad_hits := 0                    ## boosts started by a pad (tests)
var crossing_meets := 0              ## ticks with traffic coming on both roads of a crossing (tests)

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
	verge = float(d.get("verge", 22))
	road_surface = d.get("road", "asphalt")
	verge_surface = d.get("verge_surface", d.get("ground", "grass"))
	ground_surface = d.get("ground", "grass")
	_build_curve(d.points)
	_sample()
	_find_crossings()
	for p in d.get("patches", []):
		var pos: Vector2
		if p.has("pos"):
			pos = Vector2(p.pos[0], p.pos[1])
		else:
			var po := float(p.at) * length
			var t := tangent_at(po)
			pos = point_at(po) + Vector2(-t.y, t.x) * float(p.get("lat", 0))
		patches.append({"surface": p.surface, "pos": pos, "radius": float(p.radius), "ttl": -1.0, "level": 0})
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
			"bridge":
				bridges.append({"from": o, "to": o + float(f.get("len", 400))})
			"boost":
				pads.append({"from": o - PAD_LENGTH / 2.0, "to": o + PAD_LENGTH / 2.0, "lat": float(f.get("lat", 0)), "level": 0})
	for pad in pads:
		pad.level = level_at(pad.from)
	# Surface patches from the data file lie on the ground (level 0).
	_split_overpasses()
	_build_ground()
	_build_road()
	_build_features()
	_patch_layer = Node2D.new()
	add_child(_patch_layer)
	_build_patches()
	_build_walls()
	_build_pads()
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
	bounds = Rect2(lo, hi - lo).grow(half_width + verge + 260.0)


## Where the centre line crosses itself. Segment pairs closer than a few road widths along the track are
## neighbours, not a crossing.
func _find_crossings() -> void:
	var n := centre.size()
	var step := length / n
	var cell := 64.0
	var grid := {}
	for i in n:
		var a := centre[i]
		var b := centre[(i + 1) % n]
		var lo := a.min(b)
		var hi := a.max(b)
		for cx in range(floori(lo.x / cell), floori(hi.x / cell) + 1):
			for cy in range(floori(lo.y / cell), floori(hi.y / cell) + 1):
				var key := Vector2i(cx, cy)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(i)
	var min_sep := (half_width + verge) * 4.0
	for key in grid:
		var segs: Array = grid[key]
		for x in segs.size():
			for y in range(x + 1, segs.size()):
				var i: int = mini(segs[x], segs[y])
				var j: int = maxi(segs[x], segs[y])
				var sep := (j - i) * step
				if minf(sep, length - sep) < min_sep:
					continue
				var hit: Variant = Geometry2D.segment_intersects_segment(centre[i], centre[(i + 1) % n], centre[j], centre[(j + 1) % n])
				if hit == null:
					continue
				var p: Vector2 = hit
				if crossings.any(func(c: Dictionary) -> bool: return c.pos.distance_to(p) < 8.0):
					continue
				crossings.append({"pos": p, "a": (i + centre[i].distance_to(p) / step) * step,
					"b": (j + centre[j].distance_to(p) / step) * step, "busy_a": false, "busy_b": false, "lamps": []})
	crossings.sort_custom(func(c1: Dictionary, c2: Dictionary) -> bool: return c1.a < c2.a)


## Is `p` (beside the road at offset `own`) within `clear` of the centre line of the other road of a crossing?
func _near_other_road(p: Vector2, own: float, clear: float) -> bool:
	var reach := (half_width + verge) * 3.0 + 40.0
	for c in crossings:
		var da := absf(_signed_gap(own, c.a))
		var db := absf(_signed_gap(own, c.b))
		if minf(da, db) > reach:
			continue
		var other: float = c.b if da < db else c.a
		if point_at(offset_near(p, other)).distance_to(p) < clear:
			return true
	return false


## Crossings where exactly one pass is on a bridge are overpasses, not crossings: the roads never meet there.
func _split_overpasses() -> void:
	for c in crossings.duplicate():
		var la := level_at(c.a)
		var lb := level_at(c.b)
		if la == lb:
			if la > 0:
				push_error("%s: two bridges cross at %s; treated as a crossing on the bridge level" % [id, c.pos])
			continue
		crossings.erase(c)
		overpasses.append({"pos": c.pos, "a": c.a, "b": c.b, "upper": c.a if la > 0 else c.b})


# --- Queries --------------------------------------------------------------

## Boost pads: a short strip on one line of the road. Driving over one gives PAD_BOOST seconds of boost.
const PAD_LENGTH := 36.0
const PAD_HALF_WIDTH := 13.0
const PAD_BOOST := 0.9


## Is a car at offset `o`, lateral `lat` and `level` on a boost pad?
func pad_at(o: float, lat: float, level: int) -> bool:
	for pad in pads:
		if pad.level == level and absf(lat - pad.lat) <= PAD_HALF_WIDTH and _in_span(o, pad.from, pad.to):
			return true
	return false


## The next boost pad on `level` within `ahead` of `o`, or an empty dictionary.
func pad_ahead(o: float, ahead: float, level: int) -> Dictionary:
	var best := {}
	var best_d := ahead
	for pad in pads:
		var d := fposmod(pad.from - o, length)
		if pad.level == level and d < best_d:
			best = pad
			best_d = d
	return best


## 1 on a bridge, 0 on the ground.
func level_at(o: float) -> int:
	for b in bridges:
		if _in_span(o, b.from, b.to):
			return 1
	return 0


## Is offset `o` close enough to a crossing that a car there might be on (or turn onto) the other road?
func near_crossing(o: float) -> bool:
	var reach := (half_width + verge) * 3.0 + 40.0
	for c in crossings:
		if absf(_signed_gap(o, c.a)) < reach or absf(_signed_gap(o, c.b)) < reach:
			return true
	return false

func point_at(o: float) -> Vector2:
	return curve.sample_baked(fposmod(o, length))


func heading_at(o: float) -> float:
	var t := point_at(o + 3.0) - point_at(o - 3.0)
	return t.angle() + PI / 2.0


func tangent_at(o: float) -> Vector2:
	return (point_at(o + 3.0) - point_at(o - 3.0)).normalized()


## Closest offset anywhere on the track. Ambiguous at a crossing: use offset_near() to follow a car.
func offset_of(pos: Vector2) -> float:
	return curve.get_closest_offset(pos)


## Closest offset within TRACK_WINDOW of `hint` (the car's offset last tick), so a car in a crossing stays on
## its own stretch of road.
func offset_near(pos: Vector2, hint: float) -> float:
	var n := centre.size()
	var step := length / n
	var i0 := roundi(fposmod(hint, length) / step)
	var reach := ceili(TRACK_WINDOW / step)
	var best_i := i0
	var best_d := INF
	for k in range(-reach, reach + 1):
		var i := posmod(i0 + k, n)
		var d := centre[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best_i = i
	# Refine on the segment before or after the closest sample.
	var best := best_i * step
	var best_seg := INF
	for k in [-1, 0]:
		var a := centre[posmod(best_i + k, n)]
		var b := centre[posmod(best_i + k + 1, n)]
		var ab := b - a
		var t := clampf((pos - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := (a + ab * t).distance_squared_to(pos)
		if d < best_seg:
			best_seg = d
			best = (best_i + k + t) * step
	return fposmod(best, length)


## Signed distance from the centre line (positive = right of the driving direction).
func lateral_of(pos: Vector2, o: float) -> float:
	var c := point_at(o)
	var t := tangent_at(o)
	var right := Vector2(-t.y, t.x)
	return (pos - c).dot(right)


func surface_at(pos: Vector2, o: float, lat: float, level := 0) -> String:
	# Gaps first: an oil slick dropped over the water must not bridge it.
	if is_gap(o, lat):
		return "gap"
	for p in patches:
		if p.level == level and pos.distance_squared_to(p.pos) < p.radius * p.radius:
			return p.surface
	if level > 0:
		# The deck is paved from rail to rail.
		return road_surface
	if absf(lat) > half_width and near_crossing(o):
		# Off this stretch but maybe on the other road of a crossing.
		var g := offset_of(pos)
		lat = minf(absf(lat), absf(lateral_of(pos, g)))
	if absf(lat) <= half_width:
		return road_surface
	if absf(lat) <= half_width + verge:
		return verge_surface
	return ground_surface


func ramp_at(o: float, lat: float) -> bool:
	if absf(lat) > half_width:
		return false
	for r in ramps:
		if _in_span(o, r.from, r.to):
			return true
	return false


func is_gap(o: float, lat: float) -> bool:
	if absf(lat) > half_width + verge + 4.0:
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
## A car is never put back in a crossing, where the cross traffic would hit it: it goes back to just before it.
func safe_respawn(o: float) -> float:
	for g in gaps:
		if _in_span(o, g.from - 320.0, g.to):
			return fposmod(g.to + 36.0, length)
	var clear := crossing_clearance()
	for c in crossings:
		for at in [c.a, c.b]:
			if absf(_signed_gap(o, at)) < clear:
				return fposmod(at - clear - 8.0, length)
	return o


## Half the length of road that a crossing covers, measured along either stretch.
func crossing_clearance() -> float:
	return half_width + verge + 30.0


## Distance along the track from `o` to the next crossing whose other road has traffic coming (its warning lamp
## flashes for this road), or -1 when there is none within `ahead`.
func busy_crossing_ahead(o: float, ahead: float) -> float:
	var best := -1.0
	for c in crossings:
		for entry in [[c.a, c.busy_b], [c.b, c.busy_a]]:
			var d := fposmod(entry[0] - o, length)
			if d < ahead and entry[1]:
				best = d if best < 0.0 else minf(best, d)
	return best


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


func add_patch(surface: String, pos: Vector2, radius: float, ttl: float, level := 0) -> void:
	var p := {"surface": surface, "pos": pos, "radius": radius, "ttl": ttl, "level": level}
	var s := Sprite2D.new()
	s.z_index = DECK_Z + 1 if level > 0 else 0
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
	_tick_crossings()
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
func grid_slot(i: int) -> Vector2:
	var row := i / 2
	var col := i % 2
	var o := -28.0 - row * 34.0 - col * 14.0
	var c := point_at(o)
	var t := tangent_at(o)
	var right := Vector2(-t.y, t.x)
	return c + right * (half_width * 0.45) * (1.0 if col == 0 else -1.0)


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


func _offset_loop(dist: float, prune := true) -> PackedVector2Array:
	## Centre line pushed sideways by `dist`; drops points that fold back on tight inner corners.
	var out := PackedVector2Array()
	var n := centre.size()
	for i in n:
		var q := centre[i] + normals[i] * dist
		if prune and out.size() > 0:
			var t := centre[(i + 1) % n] - centre[i]
			if (q - out[out.size() - 1]).dot(t) <= 0.0:
				continue
		out.append(q)
	return out


## The offset line at `dist` as runs of points: one closed loop, or open runs that stop where the line would
## cross the other road of a crossing (closer than `clear` to its centre line). Same pruning as _offset_loop.
## With `skip_bridges` the line also stops along bridges, which have their own rails.
func _edge_runs(dist: float, clear: float, skip_bridges := false) -> Array[Dictionary]:
	var n := centre.size()
	var step := length / n
	var keep: Array[bool] = []
	keep.resize(n)
	var cut := -1
	for i in n:
		keep[i] = not (skip_bridges and level_at(i * step) > 0) \
			and (crossings.is_empty() or not _near_other_road(centre[i] + normals[i] * dist, i * step, clear))
		if not keep[i] and cut < 0:
			cut = i
	if cut < 0:
		return [{"points": _offset_loop(dist), "closed": true}]
	var runs: Array[Dictionary] = []
	var run := PackedVector2Array()
	for k in range(1, n + 1):
		var i := (cut + k) % n
		if not keep[i]:
			if run.size() >= 2:
				runs.append({"points": run, "closed": false})
			run = PackedVector2Array()
			continue
		var q := centre[i] + normals[i] * dist
		if run.size() > 0 and (q - run[run.size() - 1]).dot(centre[(i + 1) % n] - centre[i]) <= 0.0:
			continue
		run.append(q)
	return runs


func _build_ground() -> void:
	var g := Polygon2D.new()
	# Much bigger than the circuit so a zoomed-out camera never sees past the edge of the world.
	var r := bounds.grow(1600.0)
	g.polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	g.texture = Art.tex(ground_surface)
	g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(g)


func _build_road() -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in centre.size():
		outer.append(centre[i] + normals[i] * (half_width + verge))
		inner.append(centre[i] - normals[i] * (half_width + verge))
	if verge_surface != ground_surface:
		var lo := PackedVector2Array()
		var li := PackedVector2Array()
		for i in centre.size():
			lo.append(centre[i] + normals[i] * half_width)
			li.append(centre[i] - normals[i] * half_width)
		add_child(_textured_strip(outer, lo, Art.tex(verge_surface)))
		add_child(_textured_strip(li, inner, Art.tex(verge_surface)))
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	for i in centre.size():
		l.append(centre[i] + normals[i] * half_width)
		r.append(centre[i] - normals[i] * half_width)
	add_child(_textured_strip(l, r, Art.tex(road_surface)))
	for c in crossings:
		_build_box_junction(c)
	for side in [1.0, -1.0]:
		# Kerbs stop at the edge of the other road in a crossing.
		for run in _edge_runs(side * (half_width - 2.0), half_width + 2.0):
			var k := Line2D.new()
			k.points = run.points
			k.closed = run.closed
			k.width = 5.0
			k.texture = Art.tex("kerb")
			k.texture_mode = Line2D.LINE_TEXTURE_TILE
			k.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			k.joint_mode = Line2D.LINE_JOINT_ROUND
			add_child(k)


## Yellow box markings (outline and both diagonals) where the two roads of a crossing overlap.
func _build_box_junction(c: Dictionary) -> void:
	var ta := tangent_at(c.a)
	var tb := tangent_at(c.b)
	var na := Vector2(-ta.y, ta.x)
	var nb := Vector2(-tb.y, tb.x)
	var corners := PackedVector2Array()
	for s in [[1, 1], [1, -1], [-1, -1], [-1, 1]]:
		# Solve dot(x, na) = ±w, dot(x, nb) = ±w for the corner offset x.
		var w := half_width - 4.0
		var det := na.x * nb.y - na.y * nb.x
		if absf(det) < 0.2:
			return
		var ra: float = s[0] * w
		var rb: float = s[1] * w
		corners.append(c.pos + Vector2((ra * nb.y - na.y * rb) / det, (na.x * rb - ra * nb.x) / det))
	var paint := Color(0.95, 0.76, 0.19, 0.8)
	for pts in [corners, PackedVector2Array([corners[0], corners[2]]), PackedVector2Array([corners[1], corners[3]])]:
		var line := Line2D.new()
		line.points = pts
		line.closed = pts.size() > 2
		line.width = 3.0
		line.default_color = paint
		add_child(line)


func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var wall_tex: Texture2D = Art.tex(data.get("wall", "tyrewall"))
	var segments := PackedVector2Array()
	for side in [1.0, -1.0]:
		# Walls stop a little inside the other road's verge at a crossing, so the corners close up.
		for run in _edge_runs(side * (half_width + verge + 3.0), half_width + verge - 2.0, true):
			var pts: PackedVector2Array = run.points
			var count := pts.size() if run.closed else pts.size() - 1
			for i in count:
				segments.append(pts[i])
				segments.append(pts[(i + 1) % pts.size()])
			var w := Line2D.new()
			w.points = pts
			w.closed = run.closed
			w.width = 8.0
			w.texture = wall_tex
			w.texture_mode = Line2D.LINE_TEXTURE_TILE
			w.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			w.joint_mode = Line2D.LINE_JOINT_ROUND
			add_child(w)
	wall_segments = segments
	var shape := ConcavePolygonShape2D.new()
	shape.segments = segments
	var cs := CollisionShape2D.new()
	cs.shape = shape
	body.add_child(cs)
	for b in bridges:
		_build_bridge(b)


## Drawn above ground cars (z 0) and below cars on the bridge (DECK_Z + 1).
const DECK_Z := 5
## Over this distance at each end the rails close in from the wall line to the deck edge.
const BRIDGE_TAPER := 70.0
const BRIDGE_RAIL := 8.0       ## rails this far outside the road edge, mid-span


## Distance of the bridge rails from the centre line at offset `o` of bridge `b`.
func bridge_rail(b: Dictionary, o: float) -> float:
	var into := minf(fposmod(o - b.from, length), fposmod(b.to - o, length))
	var k := smoothstep(0.0, BRIDGE_TAPER, into)
	return lerpf(half_width + verge + 3.0, half_width + BRIDGE_RAIL, k)


## Deck (concrete with the road on it), its shadow on the ground, and rails that only bridge cars hit.
func _build_bridge(b: Dictionary) -> void:
	var span: float = fposmod(b.to - b.from, length)
	var deck_l := PackedVector2Array()
	var deck_r := PackedVector2Array()
	var road_l := PackedVector2Array()
	var road_r := PackedVector2Array()
	var rails := [PackedVector2Array(), PackedVector2Array()]
	var d := -STEP
	while d <= span + STEP + 0.1:
		var o: float = b.from + d
		var c := point_at(o)
		var t := tangent_at(o)
		var n := Vector2(-t.y, t.x)
		var rail := bridge_rail(b, clampf(d, 0.0, span) + b.from)
		deck_l.append(c + n * (rail + 4.0))
		deck_r.append(c - n * (rail + 4.0))
		road_l.append(c + n * half_width)
		road_r.append(c - n * half_width)
		rails[0].append(c + n * rail)
		rails[1].append(c - n * rail)
		d += 4.0
	var shadow := _textured_strip(deck_l, deck_r, Art.tex("concrete"), false)
	shadow.position = Vector2(8, 12)
	shadow.modulate = Color(0, 0, 0, 0.45)
	shadow.z_index = DECK_Z - 1
	add_child(shadow)
	var deck := _textured_strip(deck_l, deck_r, Art.tex("concrete"), false)
	deck.modulate = Color(0.72, 0.76, 0.86)
	deck.z_index = DECK_Z
	add_child(deck)
	var road := _textured_strip(road_l, road_r, Art.tex(road_surface), false)
	road.z_index = DECK_Z
	add_child(road)
	for edge in [deck_l, deck_r]:
		var e := Line2D.new()
		e.points = edge
		e.width = 3.0
		e.default_color = Color("23232b")
		e.z_index = DECK_Z
		add_child(e)
	var body := StaticBody2D.new()
	body.collision_layer = 1 << (Car.BRIDGE_WALL_LAYER - 1)
	body.collision_mask = 0
	add_child(body)
	var segs := PackedVector2Array()
	for pts in rails:
		for i in pts.size() - 1:
			segs.append(pts[i])
			segs.append(pts[i + 1])
		var w := Line2D.new()
		w.points = pts
		w.width = 6.0
		w.texture = Art.tex(data.get("wall", "tyrewall"))
		w.texture_mode = Line2D.LINE_TEXTURE_TILE
		w.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		w.z_index = DECK_Z
		add_child(w)
	b["rail_segments"] = segs
	var shape := ConcavePolygonShape2D.new()
	shape.segments = segs
	var cs := CollisionShape2D.new()
	cs.shape = shape
	body.add_child(cs)


## Orange chevrons pointing along the road on a dark plate.
func _build_pads() -> void:
	for pad in pads:
		var z := DECK_Z if pad.level > 0 else 0
		var o: float = (pad.from + pad.to) / 2.0
		var t := tangent_at(o)
		var n := Vector2(-t.y, t.x)
		var c: Vector2 = point_at(o) + n * pad.lat
		var hl := PAD_LENGTH / 2.0
		var hw := PAD_HALF_WIDTH
		var plate := Polygon2D.new()
		plate.polygon = PackedVector2Array([c - t * hl - n * hw, c + t * hl - n * hw, c + t * hl + n * hw, c - t * hl + n * hw])
		plate.color = Color(0.12, 0.1, 0.08, 0.85)
		plate.z_index = z
		add_child(plate)
		for k in 3:
			var tip: Vector2 = c + t * (hl - 4.0 - k * 11.0)
			var chev := Polygon2D.new()
			chev.polygon = PackedVector2Array([tip, tip - t * 7.0 - n * (hw - 3.0), tip - t * 11.0 - n * (hw - 3.0),
				tip - t * 4.0, tip - t * 11.0 + n * (hw - 3.0), tip - t * 7.0 + n * (hw - 3.0)])
			chev.color = Color("ffb020")
			chev.z_index = z
			add_child(chev)


func _build_start() -> void:
	var s := Sprite2D.new()
	s.texture = Art.checker()
	s.position = point_at(0.0)
	s.rotation = heading_at(0.0)
	s.scale = Vector2(half_width * 2.0 / s.texture.get_size().x, 1.0)
	add_child(s)


func _cross_frame(o: float) -> Array:
	## Centre, along-road direction and across-road direction at offset `o`.
	var t := tangent_at(o)
	return [point_at(o), t, Vector2(-t.y, t.x)]


func _build_gate(g: Dictionary) -> void:
	var f := _cross_frame(g.at)
	var c: Vector2 = f[0]
	var n: Vector2 = f[2]
	var half := half_width + verge + 6.0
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


## Traffic counts as coming when it is in the box or less than CROSSING_WARN before it on its own road.
const CROSSING_WARN := 260.0


func _tick_crossings() -> void:
	for c in crossings:
		c.busy_a = false
		c.busy_b = false
		var clear := crossing_clearance()
		for car in cars:
			if not car.active():
				continue
			if fposmod(c.a - car.offset, length) < CROSSING_WARN or absf(_signed_gap(car.offset, c.a)) < clear:
				c.busy_a = true
			if fposmod(c.b - car.offset, length) < CROSSING_WARN or absf(_signed_gap(car.offset, c.b)) < clear:
				c.busy_b = true
		if c.busy_a and c.busy_b:
			crossing_meets += 1
		for lamp in c.lamps:
			var warn: bool = c.busy_b if lamp.road == "a" else c.busy_a
			(lamp.node as Polygon2D).color = Color("ffb020") if warn and int(time * 5.0) % 2 == 0 else Color("40401a")


## A warning lamp on the right of each approach to a crossing, outside the walls and clear of the other road.
func _build_crossing_lamps(c: Dictionary) -> void:
	for road in ["a", "b"]:
		var at: float = c[road]
		var other_at: float = c.b if road == "a" else c.a
		var back := crossing_clearance()
		var p := Vector2.ZERO
		while back < 400.0:
			var o := at - back
			var t := tangent_at(o)
			p = point_at(o) + Vector2(-t.y, t.x) * (half_width + verge + 14.0)
			if point_at(offset_near(p, other_at)).distance_to(p) > half_width + verge + 14.0:
				break
			back += 8.0
		var post := Polygon2D.new()
		post.polygon = _diamond(p, 11.0)
		post.color = Color("2c2c34")
		post.z_index = 2
		add_child(post)
		var lamp := Polygon2D.new()
		lamp.polygon = _diamond(p, 7.0)
		lamp.color = Color("40401a")
		lamp.z_index = 2
		add_child(lamp)
		c.lamps.append({"road": road, "node": lamp})


func _diamond(p: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])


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
		var p: Vector2 = c + n * (half_width + verge + 10.0) * side - t * 18.0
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
	for c in crossings:
		_build_crossing_lamps(c)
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
		s.scale = Vector2(half_width * 2.0 / ts.x, 22.0 / ts.y)
		add_child(s)
	for g in gaps:
		var l := PackedVector2Array()
		var r := PackedVector2Array()
		var w := half_width + verge + 6.0
		var o: float = g.from
		while o <= g.to + 0.1:
			var c := point_at(o)
			var t := tangent_at(o)
			var n := Vector2(-t.y, t.x)
			l.append(c + n * w)
			r.append(c - n * w)
			o += 4.0
		add_child(_textured_strip(l, r, Art.tex("water"), false))


func _build_patches() -> void:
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
	var clear := half_width + verge + 12.0
	var placed := 0
	var tries := 0
	var layer := Node2D.new()
	add_child(layer)
	while placed < count and tries < count * 30:
		tries += 1
		var p := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
		var kind: String = kinds[rng.randi() % kinds.size()]
		var size := float(Art.PROP_SIZE.get(kind, 28)) * rng.randf_range(0.85, 1.2)
		var near := curve.get_closest_point(p)
		if near.distance_to(p) < clear + size * 0.5:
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
		layer.add_child(s)
		placed += 1
