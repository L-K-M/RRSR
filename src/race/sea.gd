class_name Sea
extends Node2D
## The sea beside a coastal track (the "coast" in its track file): beyond a beach or a harbour's quay it runs off
## the map. Its shore keeps its distance from the land: it follows the outline of the road's walls and of any
## railway, smoothed, a beach's width beyond them, wandering in and out in coves along a beach and straight along
## a quay. Only the look changes: the walls keep the cars off the sea, and Track.on_water keeps the rest of the
## scenery, the landmarks and the surface dressing off the water, the wet sand and the quay.

const STEP := 8.0                       ## between points of the shore
const OFF_MAP := 900.0                  ## past the track's bounds by this much, no camera sees where the sea ends
const SMOOTH := 240.0                   ## the shore follows the land's outline over this distance, not every bend
const COVES := 60.0                     ## how far a beach's shore wanders out beyond its nearest to the land
const WET := Vector2(5.0, 12.0)         ## the wet sand above the waterline, narrowest and widest
const SHALLOWS := Vector2(26.0, 64.0)   ## the paler water near the shore, narrowest and widest
const DEEP := Color(0.62, 0.74, 0.9)    ## the open sea, darker than the shallows
const DAMP := Color(0.8, 0.73, 0.62)    ## wet sand: the ground, darkened
const FRAY := Vector2(1.5, 4.5)         ## wet clumps along the top of the wet sand: smallest and largest radius
const FOAM := Color("eef8f4")
const QUAY_WIDTH := 16.0                ## the quay's stone edge
const QUAY_EDGE := Color("343a40")
const BOLLARD_SPACING := 40.0
const BOLLARD := Color("2b2e33")
const BOLLARD_TOP := Color("70767e")
const RAIL_CLEARANCE := 40.0            ## between a railway's sleepers and the shore

var towards := Vector2.DOWN             ## from the land out to sea
var across := Vector2.LEFT              ## along the shore: towards turned a quarter
var quay := false                       ## a harbour's quay rather than a beach
var _from := 0.0                        ## where the shore begins across the map (along `across`)
var _shore := PackedFloat32Array()      ## how far out the waterline lies (along `towards`), every STEP across
var _wet := PackedFloat32Array()        ## and how far above it the wet sand or the quay reaches
var _foam := PackedVector2Array()       ## dashes of foam and breaking waves: pairs of ends
var _bollards := PackedVector2Array()
var _rng := RandomNumberGenerator.new()


func build(track: Track, coast: Dictionary) -> void:
	towards = Vector2(float(coast.towards[0]), float(coast.towards[1])).normalized()
	across = towards.orthogonal()
	quay = str(coast.get("shore", "beach")) == "quay"
	_rng.seed = hash(track.id) + 47
	var land := _land(track)
	var beach := float(coast.get("beach", 100))
	var furthest := -INF
	for d in land:
		furthest = maxf(furthest, d)
	var phase := Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
	_shore.resize(land.size())
	_wet.resize(land.size())
	for k in land.size():
		var u := _from + k * STEP
		if quay:
			_shore[k] = furthest + beach
			_wet[k] = QUAY_WIDTH
			continue
		# The coves only ever reach out from the shore's nearest to the land.
		var cove := 0.5 + 0.25 * sin(u / 410.0 + phase.x) + 0.15 * sin(u / 170.0 + phase.y) \
			+ 0.1 * sin(u / 67.0 + phase.z)
		_shore[k] = land[k] + beach + cove * COVES
		_wet[k] = lerpf(WET.x, WET.y, 0.5 + 0.5 * sin(u / 53.0 + phase.y))
	_lay(track)


## Whether the water, the wet sand and its frayed top, or the quay come within `radius` of `p`. Past the ends of
## the shore there is no sea.
func covers(p: Vector2, radius: float) -> bool:
	var k := (p.dot(across) - _from) / STEP
	var last := _shore.size() - 1
	if k < -radius / STEP or k > last + radius / STEP:
		return false
	var i := clampi(floori(k), 0, last - 1)
	if k >= 0.0 and k <= last and p.dot(towards) >= lerpf(_top(i), _top(i + 1), k - i):
		return true
	# Outside, it is covered if the disc reaches the edge of the land between any two of the shore's points.
	var reach := ceili(radius / STEP) + 1
	for n in range(maxi(0, i - reach), mini(last, i + reach + 1)):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, _edge(n), _edge(n + 1))) < radius:
			return true
	return false


## Whether a thing at `p` lies wholly on the water, clear of the shore: it reaches `out` from `p` towards the land
## and `wide` either way along the shore.
func afloat(p: Vector2, out: float, wide: float) -> bool:
	var k := (p.dot(across) - _from) / STEP
	if k - wide / STEP < 0.0 or k + wide / STEP > _shore.size() - 1:
		return false
	for j in range(floori(k - wide / STEP), ceili(k + wide / STEP) + 1):
		if p.dot(towards) - out < _shore[j]:
			return false
	return true


## Points on the waterline within `area`, `spacing` apart along the shore.
func waterline(area: Rect2, spacing: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var step := maxi(1, roundi(spacing / STEP))
	for k in range(0, _shore.size(), step):
		var p := across * (_from + k * STEP) + towards * _shore[k]
		if area.has_point(p):
			points.append(p)
	return points


## How far above the waterline at `p` the wet sand or the quay reaches.
func shore_width(p: Vector2) -> float:
	var k := clampi(roundi((p.dot(across) - _from) / STEP), 0, _wet.size() - 1)
	return _wet[k]


## How far out the dry land ends at `k` steps across: above the waterline by the wet sand and as far again as
## its frayed top can reach (_fray), or by the quay.
func _top(k: int) -> float:
	return _shore[k] - _wet[k] - (0.0 if quay else 2.0 * FRAY.y)


## The edge of the dry land at `k` steps across.
func _edge(k: int) -> Vector2:
	return across * (_from + k * STEP) + towards * _top(k)


## How far out (along `towards`) the land reaches at each step across the map: the road's walls on either side
## and a railway's sleepers with room to spare. Smoothed: the furthest within SMOOTH, then averaged over half
## that, which never comes nearer the land than the furthest point within that half. Past the ends of the track
## it runs on as at its ends.
func _land(track: Track) -> PackedFloat32Array:
	var lo := INF
	var hi := -INF
	var b := track.bounds
	for corner: Vector2 in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y)]:
		lo = minf(lo, corner.dot(across))
		hi = maxf(hi, corner.dot(across))
	_from = lo - OFF_MAP
	var n := ceili((hi - lo + 2.0 * OFF_MAP) / STEP) + 1
	var reach := PackedFloat32Array()
	reach.resize(n)
	reach.fill(-INF)
	var samples := track.centre.size()
	var wall_width := track.wall_width()
	for i in samples:
		var o := float(i) / samples * track.length
		for side: float in [-1.0, 1.0]:
			var wall := track.point_at(o) + track.right_at(o) * side * (track.edge_reach(o, side) + wall_width)
			var k := clampi(roundi((wall.dot(across) - _from) / STEP), 0, n - 1)
			reach[k] = maxf(reach[k], wall.dot(towards))
	# A railway runs right across the map, so the shore keeps beyond it wherever it passes. One that runs into the
	# sea cannot be kept clear of it: the coast must be laid along the line.
	for tr in track.trains:
		var at := track.point_at(tr.at)
		var line := track.right_at(tr.at)
		var slant := line.dot(across)
		if absf(slant) < 0.2:
			push_error("%s: its railway runs into the sea; lay the coast along the line" % track.id)
			continue
		var half := (Track.RAILWAY_HALF_WIDTH + RAIL_CLEARANCE) / absf(slant)
		for k in n:
			var s := (_from + k * STEP - at.dot(across)) / slant
			reach[k] = maxf(reach[k], (at + line * s).dot(towards) + half)
	var first := -1
	var last := -1
	for k in n:
		if reach[k] > -INF:
			last = k
			if first < 0:
				first = k
	for k in n:
		if k < first:
			reach[k] = reach[first]
		elif k > last:
			reach[k] = reach[last]
	var w := ceili(SMOOTH / STEP)
	var widest := PackedFloat32Array()
	widest.resize(n)
	for k in n:
		var m := -INF
		for j in range(maxi(0, k - w), mini(n, k + w + 1)):
			m = maxf(m, reach[j])
		widest[k] = m
	var smooth := PackedFloat32Array()
	smooth.resize(n)
	for k in n:
		var sum := 0.0
		var count := 0
		for j in range(maxi(0, k - w / 2), mini(n, k + w / 2 + 1)):
			sum += widest[j]
			count += 1
		smooth[k] = sum / count
	return smooth


## The meshes: the open sea, the paler shallows along the shore and, above the waterline, wet sand fraying into
## the dry or a quay's stone edge; and the foam, the breaking waves and the bollards to draw.
func _lay(track: Track) -> void:
	var b := track.bounds
	var deep := -INF
	for corner: Vector2 in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y)]:
		deep = maxf(deep, corner.dot(towards) + OFF_MAP)
	var phase := _rng.randf() * TAU
	var shore := PackedVector2Array()
	var far := PackedVector2Array()
	var shallows := PackedVector2Array()
	var top := PackedVector2Array()
	for k in _shore.size():
		var u := _from + k * STEP
		var base := across * u
		shore.append(base + towards * _shore[k])
		far.append(base + towards * maxf(deep, _shore[k] + OFF_MAP))
		var pale := lerpf(SHALLOWS.x, SHALLOWS.y, 0.5 + 0.3 * sin(u / 131.0 + phase) + 0.2 * sin(u / 37.0))
		shallows.append(base + towards * (_shore[k] + pale))
		top.append(base + towards * (_shore[k] - _wet[k]))
	var water := Art.tex("water")
	add_child(GroundMesh.strip(track, shore, far, water, DEEP))
	add_child(GroundMesh.strip(track, shore, shallows, water, Color.WHITE))
	if quay:
		add_child(GroundMesh.strip(track, top, shore, Art.tex("concrete"), Color.WHITE))
		for k in range(0, _shore.size(), roundi(BOLLARD_SPACING / STEP)):
			_bollards.append(shore[k] - towards * 4.0)
		_add_over(shore)
		return
	add_child(GroundMesh.strip(track, top, shore, track.ground_look.texture, DAMP))
	add_child(_fray(track, top))
	# Foam where the waves run up the sand, broken, and the line of a breaking wave further out.
	for k in _shore.size() - 1:
		if _rng.randf() < 0.7:
			_foam.append_array([shore[k] + towards, shore[k + 1] + towards])
		if _rng.randf() < 0.25:
			var out := towards * _rng.randf_range(9.0, 16.0)
			_foam.append_array([shore[k] + out, shore[k + 1] + out])
	_add_over(shore)


## Wet clumps along the top of the wet sand, so it frays into the dry rather than ending in a line.
func _fray(track: Track, top: PackedVector2Array) -> MeshInstance2D:
	var tris := PackedVector2Array()
	for i in range(0, top.size() - 1):
		var r := _rng.randf_range(FRAY.x, FRAY.y)
		var at := top[i].lerp(top[i + 1], _rng.randf()) - towards * _rng.randf_range(-1.0, r)
		var turn := _rng.randf() * TAU
		var corners := PackedVector2Array()
		for k in 5:
			corners.append(at + Vector2.from_angle(turn + TAU * k / 5.0) * r * _rng.randf_range(0.6, 1.0))
		for k in 5:
			tris.append_array([at, corners[k], corners[(k + 1) % 5]])
	return GroundMesh.triangles(track, tris, track.ground_look.texture, DAMP)


## Over the water and the shore (a node draws under its children): the foam and the breaking waves, or the
## quay's edge and its bollards.
func _add_over(shore: PackedVector2Array) -> void:
	var over := Node2D.new()
	over.draw.connect(_draw_over.bind(over, shore))
	add_child(over)


func _draw_over(ci: CanvasItem, shore: PackedVector2Array) -> void:
	for i in range(0, _foam.size(), 2):
		ci.draw_line(_foam[i], _foam[i + 1], FOAM, 2.0)
	if not quay:
		return
	var edge := PackedVector2Array()
	for p in shore:
		edge.append(p - towards)
	ci.draw_polyline(edge, QUAY_EDGE, 2.0)
	for p in _bollards:
		ci.draw_circle(p, 2.5, BOLLARD)
		ci.draw_circle(p - Vector2(0.8, 0.8), 1.0, BOLLARD_TOP)
