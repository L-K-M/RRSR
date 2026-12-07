class_name Creek
extends Node2D
## The water a track jumps at a gap is a creek that comes from somewhere and goes somewhere. Out from the gap on
## either side it meanders over the land until it runs off the map; where it would meet a road, a railway,
## another creek or itself on the way, or has run far enough, it rises from a spring pool instead. Damp banks
## line it, plants grow along it, and the rest of the scenery keeps off it (Track._build_decor).
## Built once with the track, from a random stream seeded by the track, so a track always looks the same. Only
## the look: cars meet the water only in the gap (Track.is_gap), and the walls keep them off the rest.

const STEP := 8.0              ## spacing of the points along the course
const REACH := 2200.0          ## the farthest the creek runs out from the road on either side
const OFF_MAP := 800.0         ## past the track's bounds by this much, no camera sees where the water ends
const BEND := 0.05             ## the most the course turns per step, in radians, as it meanders
const WANDER := 0.022          ## how fast the turning itself changes
const SETTLE := 0.88           ## each step the turning eases back by this share, so the course never loops
const KEEP := 0.02             ## and the heading pulls back by this share towards the way it left the road
const OWN := 2.5               ## the creek ends rather than come within this many half widths of itself
const CLEAR := 28.0            ## the banks keep this far from the walls and railways, but at the creek's own gap
const AVOID := 90.0            ## within this of a wall or railway, the course turns away from it
const BANK := Vector2(3.0, 9.0)   ## the damp ground either side of the water: narrowest and widest
const NARROWING := 0.7         ## the water's width far from the road, as a share of its width in the gap
const NARROWS_OVER := 400.0    ## how far from the road it narrows to that
const POOL := Vector2(1.4, 1.9)   ## a spring pool's radius, in the creek's half widths
const DAMP := Color(0.74, 0.68, 0.6)   ## the ground of a bank, darkened by the water
const FRAY := Vector2(1.5, 4.5)  ## the damp clumps that fray a bank's edge into the dry ground: smallest and largest
const CELL := 64.0

var course := PackedVector2Array()       ## the middle of the water from one end, through the gap, to the other
var half_widths := PackedFloat32Array()  ## of the water, at each point of the course
var banks := PackedFloat32Array()        ## beyond the water, at each point of the course
var pools: Array[Dictionary] = []        ## {pos, radius}: the springs it rises from
var crossing := 0                        ## the index of the course's point in the middle of the gap

var _track: Track
var _rng := RandomNumberGenerator.new()
var _cells := {}   ## grid cell -> indices of the segments of the course near it (covers)
var _laid := {}    ## grid cell -> Vector4(x, y, half, index) of each point of every creek laid so far, shared
var _half := 0     ## which half of which creek _run is laying: twice the creek's number, plus 0 or 1


## The creek of `gap`, the `number`th of the track's creeks. `laid` holds the points of the creeks built before
## it, which it keeps clear of, and gets its own.
func build(track: Track, gap: Dictionary, number: int, laid: Dictionary) -> void:
	_track = track
	_laid = laid
	_rng.seed = hash(track.id) + 31 + number
	var mid: float = (gap.from + gap.to) / 2.0
	var half: float = (gap.to - gap.from) / 2.0
	var halves: Array[PackedVector2Array] = []
	for side in [-1.0, 1.0]:
		_half = number * 2 + halves.size()
		halves.append(_run(track.point_at(mid), side, mid, half))
	# One course from the far end of the first half, through the gap, to the far end of the second.
	var first := halves[0]
	for i in range(first.size() - 1, 0, -1):
		course.append(first[i])
	crossing = course.size()
	course.append_array(halves[1])
	for i in course.size():
		var narrow := clampf(absf(float(i - crossing)) * STEP / NARROWS_OVER, 0.0, 1.0)
		half_widths.append(half * lerpf(1.0, NARROWING, narrow) * (1.0 + 0.12 * sin(float(i) * 0.21 + 1.3)))
		banks.append(lerpf(BANK.x, BANK.y, 0.5 + 0.5 * sin(float(i) * 0.37) * cos(float(i) * 0.13)))
	_index()
	var ground: Texture2D = track.ground_look.texture
	if ground != null:
		add_child(_strip(ground, DAMP, 1.0))
		for pool in pools:
			add_child(_disc(pool.pos, pool.radius + BANK.y, ground, DAMP))
		add_child(_fray(ground))
	var water := Art.tex("water")
	add_child(_strip(water, Color.WHITE, 0.0))
	for pool in pools:
		add_child(_disc(pool.pos, pool.radius, water, Color.WHITE))


## Whether the water or its banks come within `radius` of `p`.
func covers(p: Vector2, radius: float) -> bool:
	var lo := Vector2i(floori((p.x - radius) / CELL), floori((p.y - radius) / CELL))
	var hi := Vector2i(floori((p.x + radius) / CELL), floori((p.y + radius) / CELL))
	for cx in range(lo.x, hi.x + 1):
		for cy in range(lo.y, hi.y + 1):
			for i: int in _cells.get(Vector2i(cx, cy), []):
				var a := course[i]
				var b := course[i + 1]
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				var t := (q - a).length() / maxf(a.distance_to(b), 0.001)
				var reach := lerpf(half_widths[i] + banks[i], half_widths[i + 1] + banks[i + 1], t)
				if p.distance_to(q) < reach + radius:
					return true
	for pool in pools:
		if p.distance_to(pool.pos) < pool.radius + BANK.y + radius:
			return true
	return false


## The course out from the gap's middle `start`, on the `side` of the road, until it runs off the map, or meets
## a road, a railway, another creek or itself, or has run REACH: then it rises from a pool, where one fits.
func _run(start: Vector2, side: float, mid: float, half: float) -> PackedVector2Array:
	var pts := PackedVector2Array([start])
	var out := (_track.right_at(mid) * side).angle()
	var heading := out
	var turn := 0.0
	# It crosses straight out of its own gap until the water and its banks are clear of the wall beside it. On
	# the way out it stops short of anything else in its path, and the water drains away under its own road.
	var leave := _track.edge_reach(mid, side) + half + BANK.y + CLEAR
	var outside := _track.bounds.grow(OFF_MAP)
	var travelled := 0.0
	while travelled < REACH:
		var p := pts[pts.size() - 1]
		var steer := 0.0
		if travelled <= leave:
			if _blocked_on_the_way_out(p + Vector2.from_angle(heading) * STEP, half, mid):
				return pts
		else:
			turn = clampf(turn * SETTLE + _rng.randfn(0.0, WANDER), -BEND, BEND)
			steer = angle_difference(heading, out) * KEEP
			var away := _away(p, half)
			if away == Vector2.ZERO or _meets_itself(p, half, pts.size()):
				break
			if away.is_finite():
				# Turn towards the open ground, as fast as the course may bend.
				steer = clampf(angle_difference(heading, away.angle()), -BEND, BEND)
		heading += turn + steer
		var next := p + Vector2.from_angle(heading) * STEP
		pts.append(next)
		_lay(next, pts.size())
		travelled += STEP
		if not outside.has_point(next):
			return pts
	# It rises from a spring: a pool at its end, which the water runs out of, if it fits there.
	var end := pts[pts.size() - 1]
	var r := half * NARROWING * _rng.randf_range(POOL.x, POOL.y)
	if not _track.inside_walls(end, -(r + BANK.y)) and not _track.on_railway(end, r + BANK.y):
		pools.append({"pos": end, "radius": r})
	return pts


## Whether the water reaching `half` and its banks round `p`, on the straight way out of its gap at offset
## `mid`, would meet a railway, another road or another creek.
func _blocked_on_the_way_out(p: Vector2, half: float, mid: float) -> bool:
	var reach := half + BANK.y
	if _track.on_railway(p, reach):
		return true
	var o := _track.offset_of(p)
	var own := absf(wrapf(o - mid, -_track.length / 2.0, _track.length / 2.0)) < half * 2.0
	if not own and _track.inside_walls(p, -reach):
		return true
	return _meets_itself(p, half, 0, true)


## Whether `p`, the `laid`th point of this half, comes within OWN half widths of the creeks laid so far, but for
## the stretch of this half just before it, which it follows on from; with `others_only`, of the other creeks.
func _meets_itself(p: Vector2, half: float, laid: int, others_only := false) -> bool:
	var reach := half * OWN
	var behind := int(reach * 2.0 / STEP) + 2
	var cell := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var span := ceili(reach / CELL)
	for dx in range(-span, span + 1):
		for dy in range(-span, span + 1):
			for q: Vector4 in _laid.get(cell + Vector2i(dx, dy), []):
				var same_creek := floori(q.z / 2.0) == floori(_half / 2.0)
				if same_creek and (others_only or int(q.z) == _half and laid - int(q.w) < behind):
					continue
				if p.distance_to(Vector2(q.x, q.y)) < reach:
					return true
	return false


func _lay(p: Vector2, laid: int) -> void:
	var cell := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not _laid.has(cell):
		_laid[cell] = []
	_laid[cell].append(Vector4(p.x, p.y, _half, laid))


## Which way is clear of the walls and railways from `p`: INF if none is near, ZERO if the creek is hemmed in
## and must end, else the direction to turn to.
func _away(p: Vector2, half: float) -> Vector2:
	var reach := half + BANK.y + CLEAR
	var o := _track.offset_of(p)
	var lat := _track.lateral_of(p, o)
	var room := absf(lat) - _track.edge_reach(o, lat) - reach
	var push := Vector2.ZERO
	if room < AVOID:
		if room < 0.0:
			return Vector2.ZERO
		push += _track.right_at(o) * signf(lat)
	for tr in _track.trains:
		var along := _track.tangent_at(tr.at)
		var d := (p - _track.point_at(tr.at)).dot(along)
		var rail_room := absf(d) - Track.RAILWAY_HALF_WIDTH - reach
		if rail_room < AVOID:
			if rail_room < 0.0:
				return Vector2.ZERO
			push += along * signf(d)
	return push.normalized() if push != Vector2.ZERO else Vector2.INF


func _index() -> void:
	for i in course.size() - 1:
		var reach := maxf(half_widths[i] + banks[i], half_widths[i + 1] + banks[i + 1])
		var a := course[i]
		var b := course[i + 1]
		var lo := Vector2i(floori((minf(a.x, b.x) - reach) / CELL), floori((minf(a.y, b.y) - reach) / CELL))
		var hi := Vector2i(floori((maxf(a.x, b.x) + reach) / CELL), floori((maxf(a.y, b.y) + reach) / CELL))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var cell := Vector2i(cx, cy)
				if not _cells.has(cell):
					_cells[cell] = []
				_cells[cell].append(i)


## The water along the course as one textured strip, or with `bank` 1 the water and its banks.
func _strip(tex: Texture2D, tint: Color, bank: float) -> MeshInstance2D:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in course.size():
		var n := (course[mini(i + 1, course.size() - 1)] - course[maxi(i - 1, 0)]).normalized().orthogonal()
		var w := half_widths[i] + banks[i] * bank
		left.append(course[i] + n * w)
		right.append(course[i] - n * w)
	return _mesh(left, right, tex, tint)


## Damp clumps along the outer edge of both banks, so they fray into the dry ground rather than end in a line.
func _fray(tex: Texture2D) -> MeshInstance2D:
	var tris := PackedVector2Array()
	for i in range(1, course.size() - 1):
		var across := (course[i + 1] - course[i - 1]).normalized().orthogonal()
		for side: float in [-1.0, 1.0]:
			var r := _rng.randf_range(FRAY.x, FRAY.y)
			var at := course[i] + across * side * (half_widths[i] + banks[i] + _rng.randf_range(-1.0, r))
			at += (course[i + 1] - course[i]) * _rng.randf()
			# One clump: five uneven corners round `at`, fanned from it.
			var turn := _rng.randf() * TAU
			var corners := PackedVector2Array()
			for k in 5:
				corners.append(at + Vector2.from_angle(turn + TAU * k / 5.0) * r * _rng.randf_range(0.6, 1.0))
			for k in 5:
				tris.append_array([at, corners[k], corners[(k + 1) % 5]])
	return _triangles(tris, tex, DAMP)


## A round pool of radius `r` at `at`, its edge a little uneven.
func _disc(at: Vector2, r: float, tex: Texture2D, tint: Color) -> MeshInstance2D:
	var rim := PackedVector2Array()
	var middle := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		rim.append(at + Vector2.from_angle(a) * r * (1.0 + 0.08 * sin(a * 3.0 + r)))
		middle.append(at)
	return _mesh(rim, middle, tex, tint)


## The strip between two lines of points, as triangles.
func _mesh(left: PackedVector2Array, right: PackedVector2Array, tex: Texture2D, tint: Color) -> MeshInstance2D:
	var tris := PackedVector2Array()
	for i in left.size() - 1:
		tris.append_array([left[i], right[i], left[i + 1], left[i + 1], right[i], right[i + 1]])
	return _triangles(tris, tex, tint)


func _triangles(verts: PackedVector2Array, tex: Texture2D, tint: Color) -> MeshInstance2D:
	# The ground's texture is drawn at the ground's scale and tint (Track._build_ground), so a bank matches it.
	var ground: bool = tex == _track.ground_look.texture
	var uv := Vector2.ONE * (float(_track.ground_look.scale) if ground else 1.0) / tex.get_size()
	var uvs := PackedVector2Array()
	for v in verts:
		uvs.append(v * uv)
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
	mi.modulate = tint * (_track.ground_look.tint as Color if ground else Color.WHITE)
	return mi
