class_name Track
extends Node2D
## Builds a circuit from a data file: centre line (closed Catmull-Rom spline through control points), road,
## kerbs, verge, walls and collision, start line, ramps and gaps, surface patches and decoration.
## Also answers questions for cars and AI: where is offset X, how far along is this point, what surface is here.

const STEP := 8.0
const GRID_ROW_SPACING := 44.0   ## longer than the longest car, so grid rows do not overlap
## Room beyond the verge to drive off the road before the wall. Off the road (and off unpaved sections) the
## car is slow: OFF_TRACK_SPEED of its top speed, more for off-road cars.
const RUNOFF := 64.0
const NO_RUNOFF_THEMES := ["heaven", "sci_fi"]   ## roads in the sky: the wall stays at the verge
const WALL_GAP := 3.0           ## wall distance outside the verge where there is no runoff
const WALL_SLOPE := 0.7         ## how quickly a wall may swing in or out along the track
const WALL_CELL_BUFFER := 24.0  ## a wall stays this much nearer its own road than any other part of the track
const WALL_GRID_CELL := 64.0    ## cell size of the grid that finds the wall segments near a shot or a landmark
const FEATURE_GUARD := 70.0     ## walls hug the verge this far around gaps, gates and level crossings
const SIDE_SECTION_GROW := 0.25  ## a one-sided section grows to full cover over this share of its length
## Scenery. Shapes and heights (a share of the prop's size) for props that stand up; the rest lie flat.
const PROP_SHAPES := {"house": ["box", 0.5], "shed": ["box", 0.45], "stand": ["box", 0.3], "tyres": ["box", 0.7],
	"drums": ["box", 0.8], "cactus": ["box", 0.9], "pine": ["cone", 1.0], "snowpine": ["cone", 1.0],
	"cones": ["cone", 0.8], "rock": ["lump", 0.4], "bush": ["lump", 0.45], "tree": ["crown", 0.85],
	"palm": ["crown", 1.0]}
const PROP_SLICE := 3.0          ## height between stacked slices
const PROP_MAX_SLICES := 12
const PROP_BASE_SHADE := 0.42    ## the lowest slice; the top is fully lit
const SUN_SHADOW := Vector2(0.35, 0.5)  ## shadow offset per unit of height
const DECOR_DENSITY := 1.4       ## times each track's decor count
const DECOR_NEAR_SHARE := 0.75   ## share of the scattered scenery placed near the walls
const DECOR_NEAR_BAND := 280.0   ## how far beyond the walls "near" reaches
const DECOR_CLEARANCE := 12.0    ## gap between a wall and the nearest scenery
const RAILWAY_HALF_WIDTH := 13.0  ## the sleepers either side of a railway line, which no scenery covers
const DECOR_CELL := 64.0
const DECOR_SPACING := 0.4       ## props keep this share of their summed sizes apart
const TYRE_STACK_TURN := 0.004   ## bends sharper than this (radians per unit) get tyre stacks outside
const TYRE_STACK_SPACING := 260.0
const OFF_TRACK_SPEED := 0.62
const OFF_TRACK_SPEED_OFFROAD := 0.8
const OFF_TRACK_DRAG := 130.0
const OFF_TRACK_DRAG_OFFROAD := 70.0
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
var runoff := RUNOFF
var wall_margins: Array[PackedFloat32Array] = []   ## per centre sample, right then left: wall distance from the road edge
var _wall_segments := PackedVector2Array()   ## pairs of points: the drawn walls, as shots must meet them
var _wall_cells := {}                         ## grid cell -> indices into _wall_segments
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
var elevation: Elevation            ## scenery at a height, in perspective about the camera
var scenery: Node2D                 ## the world's landmarks (themed_scenery.gd)
var props: Array[Dictionary] = []   ## placed decoration: {kind, pos, size, height}
var _largest_prop := 0.0            ## while placing decoration: the biggest prop so far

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
	runoff = float(d.get("runoff", 0.0 if d.get("theme", "") in NO_RUNOFF_THEMES else RUNOFF))
	_build_curve(d.points)
	_sample()
	for section in d.get("sections", []):
		var sec := {"surface": section.surface, "from": float(section.from) * length, "to": float(section.to) * length,
			"side": 0.0, "cover": clampf(float(section.get("cover", 0.5)), 0.1, 1.0), "placed": str(section.get("side", ""))}
		sec.side = _section_side(sec, sec.placed)
		sections.append(sec)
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
	_compute_walls()
	_build_ground()
	elevation = Elevation.new()
	add_child(elevation)
	scenery = preload("res://src/race/themed_scenery.gd").new()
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


## Unit vector to the right of the driving direction: the positive `lateral` side. (Vector2.orthogonal() points
## to the left.)
func right_at(o: float) -> Vector2:
	var t := tangent_at(o)
	return Vector2(-t.y, t.x)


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
	var section := section_at(o, lat)
	if not section.is_empty():
		return section
	if absf(lat) <= width:
		return road_surface
	if absf(lat) <= width + verge:
		return verge_surface
	return ground_surface


## The unpaved section at this spot, or "". Sections run across the road and its runoff, out to the walls.
## One-sided sections cover the road from their side's wall inwards, up to `cover` of the road width, with a
## ragged edge that may reach a little past the centre line: dirt on the inside line of a bend, say.
func section_at(o: float, lat: float) -> String:
	var reach := edge_reach(o, lat)
	if absf(lat) > reach:
		return ""
	for section in sections:
		if section.side != 0.0:
			if lat * section.side >= side_section_inner(section, o):
				return section.surface
			continue
		var edge := _section_edges(section, lat, reach)
		if _in_span(o, edge.x, edge.y):
			return section.surface
	return ""


## Which side a one-sided section covers: 1 right, -1 left, 0 the whole width. "inside" and "outside" go by
## the overall turn of the road along the section.
func _section_side(section: Dictionary, side: String) -> float:
	match side:
		"right": return 1.0
		"left": return -1.0
		"inside", "outside":
			var n := centre.size()
			var a := int(section.from / length * n)
			var b := int(section.to / length * n)
			var turn := 0.0
			for i in range(a, b):
				turn += normals[i % n].angle_to(normals[(i + 1) % n])
			if absf(turn) < 0.01:
				push_error("section at %.0f has no bend to be inside of" % section.from)
			return signf(turn) * (1.0 if side == "inside" else -1.0)
		"": return 0.0
	push_error("unknown section side '%s'" % side)
	return 0.0


## Where a one-sided section starts, as a distance from the centre line towards its side (negative past the
## centre). It grows in from the wall at both ends to `cover` of the road width, with a ragged edge; outside
## the section it is INF.
func side_section_inner(section: Dictionary, o: float) -> float:
	var span: float = section.to - section.from
	var d := fposmod(o - section.from, length)
	if d > span:
		return INF
	var t := d / span
	var grow := smoothstep(0.0, SIDE_SECTION_GROW, t) * smoothstep(0.0, SIDE_SECTION_GROW, 1.0 - t)
	var w := half_width_at(o)
	var full: float = w * (1.0 - 2.0 * section.cover) + 9.0 * sin(o / 61.0 + 1.3) + 6.0 * sin(o / 23.0) + 3.0 * sin(o / 9.0)
	return lerpf(edge_reach(o, section.side), full, grow)


## Distance from the centre line to the wall on the side of `lat`.
func edge_reach(o: float, lat: float) -> float:
	var width := half_width_at(o)
	if wall_margins.is_empty():
		return width + verge + WALL_GAP
	var i := int(fposmod(o, length) / length * centre.size()) % centre.size()
	return width + wall_margins[0 if lat >= 0.0 else 1][i]


## Off the road and its verge, and not on an unpaved section: the car is slowed down.
func off_track(o: float, lat: float) -> bool:
	return absf(lat) > half_width_at(o) + verge + 2.0 and section_at(o, lat).is_empty()


## Inside the walls (with `margin` to spare), measured from the nearest stretch of road. On the inside of a
## bend, where the walls swing in, this takes in a little ground beyond the drawn wall: fine for keeping
## scenery clear, but shots must use blocks_shot, which tests the drawn walls.
func inside_walls(pos: Vector2, margin := 0.0) -> bool:
	var o := offset_of(pos)
	var lat := lateral_of(pos, o)
	return absf(lat) + margin <= edge_reach(o, lat)


## Whether a drawn wall passes within `radius` of `pos`.
func near_wall(pos: Vector2, radius: float) -> bool:
	var r := Vector2(radius, radius)
	for cell in _cells_along(pos - r, pos + r):
		for idx in _wall_cells.get(cell, []):
			var q := Geometry2D.get_closest_point_to_segment(pos, _wall_segments[idx], _wall_segments[idx + 1])
			if pos.distance_squared_to(q) < radius * radius:
				return true
	return false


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


## Does a shot moving from `a` to `b` hit a wall, a closed gate or a train?
func blocks_shot(a: Vector2, b: Vector2) -> bool:
	if _crosses_wall(a, b):
		return true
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


## Where the walls go. Each wall stands `runoff` beyond the verge, except:
## - around gaps, gates and level crossings it hugs the verge, so nobody drives round them;
## - on the inside of tight bends it stays short of the bend's centre;
## - near another part of the track it stops short of the half-way line, so a car never gets closer to the
##   other road's centre line than to its own and lap counting cannot jump across.
## Walls then swing in and out no faster than WALL_SLOPE.
func _compute_walls() -> void:
	var n := centre.size()
	var step := length / n
	var cell := 64.0
	var grid := {}
	for j in n:
		var key := Vector2i(floori(centre[j].x / cell), floori(centre[j].y / cell))
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		grid[key].append(j)
	var guards: Array[Vector2] = []
	for g in gaps:
		guards.append(Vector2(g.from - FEATURE_GUARD, g.to + FEATURE_GUARD))
	for g in gates:
		guards.append(Vector2(g.at - FEATURE_GUARD, g.at + FEATURE_GUARD))
	for t in trains:
		guards.append(Vector2(t.at - FEATURE_GUARD, t.at + FEATURE_GUARD))
	var least := verge + WALL_GAP
	wall_margins = []
	for side in [1.0, -1.0]:
		var m := PackedFloat32Array()
		m.resize(n)
		for i in n:
			var o := i * step
			var w := half_width_at(o)
			var most := least + runoff
			for g in guards:
				if _in_span(o, g.x, g.y):
					most = least
			# Inside of a bend: keep the wall short of the bend's centre.
			var turn := normals[(i - 1 + n) % n].angle_to(normals[(i + 1) % n]) / (2.0 * step)
			if signf(turn) == side and absf(turn) > 0.0001:
				most = minf(most, maxf(least, 0.8 / absf(turn) - w))
			m[i] = maxf(least, _wall_room(i, side, w, most, grid, cell, step))
		# Limit how fast the wall swings, both ways round the loop (twice, so the seam settles too).
		for rep in 2:
			for i in n:
				m[i] = minf(m[i], m[(i - 1 + n) % n] + WALL_SLOPE * step)
			for i in range(n - 1, -1, -1):
				m[i] = minf(m[i], m[(i + 1) % n] + WALL_SLOPE * step)
		wall_margins.append(m)
	# File the walls' segments now: the scenery is placed against them before the walls are built.
	_wall_segments = PackedVector2Array()
	_wall_cells = {}
	for side in [1.0, -1.0]:
		_index_wall(_wall_loop(side))


## How far beyond the road edge (up to `most`) the wall at sample `i` may stand before it gets as close to
## another part of the track as to its own road.
func _wall_room(i: int, side: float, w: float, most: float, grid: Dictionary, cell: float, step: float) -> float:
	var n := centre.size()
	var u := normals[i] * side
	var reach := w + most + WALL_CELL_BUFFER
	var lo := centre[i] - Vector2(reach, reach) * 2.0
	var hi := centre[i] + Vector2(reach, reach) * 2.0
	var best := w + most
	for cx in range(floori(lo.x / cell), floori(hi.x / cell) + 1):
		for cy in range(floori(lo.y / cell), floori(hi.y / cell) + 1):
			for j in grid.get(Vector2i(cx, cy), PackedInt32Array()):
				var along := absi(i - j)
				along = mini(along, n - along)
				# Solve |c_i + u s - c_j| >= s + buffer for the largest s.
				var d := centre[i] - centre[j]
				var k := WALL_CELL_BUFFER - d.dot(u)
				if k <= 0.0:
					continue
				var s := (d.length_squared() - WALL_CELL_BUFFER * WALL_CELL_BUFFER) / (2.0 * k)
				if along * step <= 2.0 * maxf(s, 0.0) + 40.0:
					continue   # the same stretch of road, not another part of the track
				best = minf(best, s)
	return best - w


func _wall_loop(side: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := centre.size()
	var m: PackedFloat32Array = wall_margins[0 if side > 0.0 else 1]
	for i in n:
		var o := float(i) * length / n
		var q := centre[i] + normals[i] * side * (half_width_at(o) + m[i])
		if out.size() > 0:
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


## A one-sided section: a strip from its ragged inner edge out to the wall.
func _build_side_section(section: Dictionary) -> void:
	var span: float = section.to - section.from
	var count := maxi(2, ceili(span / STEP))
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	var side: float = section.side
	for i in count + 1:
		var o: float = section.from + span * i / count
		inner.append(point_at(o) + right_at(o) * side * minf(side_section_inner(section, o), edge_reach(o, side)))
		outer.append(point_at(o) + right_at(o) * side * edge_reach(o, side))
	_patch_layer.add_child(_textured_strip(inner, outer, Art.tex(section.surface), false))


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
				if section.side != 0.0:
					if section.side == side and side_section_inner(section, o) <= width + STEP:
						unpaved = true
						break
					continue
				var edge := _section_edges(section, side * width, edge_reach(o, side))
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
		var loop := _wall_loop(side)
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


## Files a closed wall's segments in a grid so that blocks_shot and near_wall test only the nearby ones.
func _index_wall(loop: PackedVector2Array) -> void:
	for k in loop.size():
		var a := loop[k]
		var b := loop[(k + 1) % loop.size()]
		var idx := _wall_segments.size()
		_wall_segments.append(a)
		_wall_segments.append(b)
		for cell in _cells_along(a, b):
			if not _wall_cells.has(cell):
				_wall_cells[cell] = []
			_wall_cells[cell].append(idx)


static func _cells_along(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cx in range(floori(minf(a.x, b.x) / WALL_GRID_CELL), floori(maxf(a.x, b.x) / WALL_GRID_CELL) + 1):
		for cy in range(floori(minf(a.y, b.y) / WALL_GRID_CELL), floori(maxf(a.y, b.y) / WALL_GRID_CELL) + 1):
			out.append(Vector2i(cx, cy))
	return out


func _crosses_wall(a: Vector2, b: Vector2) -> bool:
	for cell in _cells_along(a, b):
		for idx in _wall_cells.get(cell, []):
			if Geometry2D.segment_intersects_segment(a, b, _wall_segments[idx], _wall_segments[idx + 1]) != null:
				return true
	return false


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
	sleepers.width = RAILWAY_HALF_WIDTH * 2.0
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
		if section.side != 0.0:
			_build_side_section(section)
			continue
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
				left.append(point_at(oa) + right_at(oa) * a * edge_reach(oa, a))
				right.append(point_at(ob) + right_at(ob) * b * edge_reach(ob, b))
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
	var count := int(int(dec.get("count", 120)) * DECOR_DENSITY)
	var theme: String = data.get("theme", "")
	if theme in ["heaven", "sci_fi"]:
		count = 0
	elif theme in ["tiny", "toys"]:
		count = mini(count, 30)
		kinds = ["drums", "cones"]
	var layer := Node2D.new()
	add_child(layer)
	var grid := {}
	if count > 0:
		_build_trackside(layer, kinds, rng, grid, float(dec.get("scale", 1.0)))
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 30:
		tries += 1
		var kind: String = kinds[rng.randi() % kinds.size()]
		var size := float(Art.PROP_SIZE.get(kind, 28)) * rng.randf_range(0.85, 1.2) * float(dec.get("scale", 1.0))
		var p: Vector2
		if rng.randf() < DECOR_NEAR_SHARE:
			# Most scenery stands near the track, where the camera looks; squaring the distance clusters it there.
			var o := rng.randf() * length
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var away := edge_reach(o, side) + DECOR_CLEARANCE + size * 0.5 + pow(rng.randf(), 2.0) * DECOR_NEAR_BAND
			p = point_at(o) + right_at(o) * side * away
		else:
			p = Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
		if inside_walls(p, -(DECOR_CLEARANCE + size * 0.5)) or _crowded(grid, p, size) or on_railway(p, size * 0.5):
			continue
		var turn := rng.randf() * TAU
		if kind in ["house", "shed", "stand"]:
			# Buildings line up with the nearest stretch of road.
			turn = tangent_at(curve.get_closest_offset(p)).angle() + (PI if rng.randf() < 0.5 else 0.0)
		_place_prop(layer, grid, kind, p, size, turn)
		placed += 1


## Trackside dressing: grandstands along the start straight and tyre stacks round the outside of sharp bends.
func _build_trackside(layer: Node2D, kinds: Array, rng: RandomNumberGenerator, grid: Dictionary, scale_k: float) -> void:
	if "stand" in kinds:
		for spot in [[-90.0, 1.0], [-90.0, -1.0], [110.0, 1.0], [110.0, -1.0]]:
			var o := fposmod(float(spot[0]), length)
			var side: float = spot[1]
			var size := float(Art.PROP_SIZE.stand) * scale_k
			var p := point_at(o) + right_at(o) * side * (edge_reach(o, side) + DECOR_CLEARANCE + size * 0.3)
			if not _crowded(grid, p, size) and not on_railway(p, size * 0.5):
				_place_prop(layer, grid, "stand", p, size, tangent_at(o).angle())
	if not "tyres" in kinds:
		return
	var n := centre.size()
	var step := length / n
	var i := 0
	while i < n:
		var bend := normals[(i - 3 + n) % n].angle_to(normals[(i + 3) % n]) / (6.0 * step)
		if absf(bend) < TYRE_STACK_TURN:
			i += 1
			continue
		# The outside of the bend, where a car that misses it ends up.
		var o := float(i) * step
		var side := -signf(bend)
		for k in 3:
			var ok := o + (k - 1) * 22.0
			var size := float(Art.PROP_SIZE.tyres) * rng.randf_range(0.9, 1.15) * scale_k
			var p := point_at(ok) + right_at(ok) * side * (edge_reach(ok, side) + DECOR_CLEARANCE + size * 0.5)
			if not _crowded(grid, p, size) and not on_railway(p, size * 0.5):
				_place_prop(layer, grid, "tyres", p, size, rng.randf() * TAU)
		i += int(TYRE_STACK_SPACING / step)


## Too close to scenery already placed. The search reaches as many cells as the largest prop placed so far
## needs: big props must stand further apart than one cell.
func _crowded(grid: Dictionary, p: Vector2, size: float) -> bool:
	var cell := Vector2i(floori(p.x / DECOR_CELL), floori(p.y / DECOR_CELL))
	var reach := ceili((size + _largest_prop) * DECOR_SPACING / DECOR_CELL)
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			for other in grid.get(cell + Vector2i(dx, dy), []):
				if p.distance_to(other.pos) < (size + float(other.size)) * DECOR_SPACING:
					return true
	return false


## Would something reaching `radius` from `pos` cover a railway line? A train runs the whole length of its line,
## across the map, and would drive through it. Uses only the crossing's offset, so it works before the trains
## are built (the landmarks are placed first).
func on_railway(pos: Vector2, radius: float) -> bool:
	for tr in trains:
		if absf((pos - point_at(tr.at)).dot(tangent_at(tr.at))) < RAILWAY_HALF_WIDTH + radius:
			return true
	return false


func _place_prop(layer: Node2D, grid: Dictionary, kind: String, p: Vector2, size: float, turn: float) -> void:
	var tex: Texture2D = Art.tex(kind)
	var k := size / maxf(tex.get_size().x, tex.get_size().y)
	var shape: Array = PROP_SHAPES.get(kind, [])
	var height := size * float(shape[1]) if not shape.is_empty() else 0.0
	if height > 0.0:
		# The shadow falls away from the sun, longer for taller things.
		var shadow := Sprite2D.new()
		shadow.texture = tex
		shadow.position = p + SUN_SHADOW * height
		shadow.rotation = turn
		shadow.scale = Vector2(k, k)
		shadow.modulate = Color(0.05, 0.04, 0.03, 0.26)
		layer.add_child(shadow)
	var s := Sprite2D.new()
	s.texture = tex
	s.position = p
	s.rotation = turn
	s.scale = Vector2(k, k)
	layer.add_child(s)
	if height > 0.0:
		_raise(s, String(shape[0]), height, size)
	_note_prop(grid, p, size)
	props.append({"kind": kind, "pos": p, "size": size, "height": height})


func _note_prop(grid: Dictionary, p: Vector2, size: float) -> void:
	_largest_prop = maxf(_largest_prop, size)
	var cell := Vector2i(floori(p.x / DECOR_CELL), floori(p.y / DECOR_CELL))
	if not grid.has(cell):
		grid[cell] = []
	grid[cell].append({"pos": p, "size": size})


## Give a ground sprite height: copies of it at rising levels, shaded darker lower down, with the lit top at
## `height`. box: straight walls (buildings, stacks); cone: narrowing to the top (pines, cones); lump: a low
## rounded heap (rocks, bushes); crown: a trunk under a canopy (trees, palms).
func _raise(ground: Sprite2D, shape: String, height: float, size: float) -> void:
	var slices := clampi(ceili(height / PROP_SLICE), 1, PROP_MAX_SLICES)
	ground.modulate = Color(PROP_BASE_SHADE, PROP_BASE_SHADE, PROP_BASE_SHADE)
	for j in range(1, slices + 1):
		var t := float(j) / slices
		var z := height * t
		var shade := lerpf(PROP_BASE_SHADE, 1.0, t) if j < slices else 1.0
		var spread := 1.0
		match shape:
			"cone":
				spread = lerpf(1.0, 0.3, t)
			"lump":
				spread = lerpf(1.0, 0.7, t)
			"crown":
				if t < 0.5:
					var trunk := Polygon2D.new()
					trunk.polygon = _disc(size * 0.09)
					trunk.position = ground.position
					trunk.color = Color("4a3524").darkened(0.5 * (1.0 - t))
					elevation.level(z).add_child(trunk)
					continue
				spread = lerpf(0.75, 1.0, (t - 0.5) * 2.0)
		var s := Sprite2D.new()
		s.texture = ground.texture
		s.position = ground.position
		s.rotation = ground.rotation
		s.scale = ground.scale * spread
		s.modulate = Color(shade, shade, shade)
		elevation.level(z).add_child(s)


static func _disc(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in 8:
		out.append(Vector2.from_angle(TAU * a / 8.0) * r)
	return out


## Called every frame with the camera centre: scenery at a height is drawn in perspective from there.
func update_prop_depth(camera_position: Vector2) -> void:
	elevation.set_camera(camera_position)
	scenery.call("set_camera", camera_position)
