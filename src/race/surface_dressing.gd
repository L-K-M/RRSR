class_name SurfaceDressing
extends Node2D
## Shows how the surfaces of a track came to meet, so no edge between them is a clean cut:
## - An unpaved stretch across the road breaks the road up at both ends: broken pieces of tarmac lie in the dirt,
##   and clumps of dirt lie scattered on the road either side. Cars wear ruts through the stretch and carry it
##   out onto the road in their tyre tracks, which thin out as it wears off the tyres.
## - A stretch along one side (dirt on the inside of a bend) sheds clumps from its ragged edge onto the road, and
##   the cars cutting across it carry it back onto the road past its end.
## - A loose patch sheds clumps round its edge; where the road runs through it, cars rut it and carry it on.
## - A verge frays into the ground beside it, and a dirt or snow road, which has no line along its edges, into the
##   verge or the ground beside it.
## Built once with the track from the track's own textures, so each theme keeps its palette, and from a random
## stream seeded by the track, so a track always looks the same. Only the look: what a car drives on still comes
## from Track.surface_at.

const EDGE_STEP := 3.0        ## spacing across the road of the pieces that break up the end of a stretch
const SPILL_DENSITY := 0.4    ## clumps scattered past each end of a stretch, per pixel of its width
const SPILL_SCALE := 16.0     ## typical distance of a clump from the edge it came from
const SPILL_REACH := 64.0     ## and the farthest
const CARRY_REACH := 170.0    ## how far the tyres of cars leaving a stretch track it onto the road
const RUBBLE_REACH := 30.0    ## how far into a stretch broken pieces of the road lie
const WHEEL_TRACK := 11.0     ## between a car's left and right wheels (the cars are 11 to 19 px wide)
const TRACK_STEP := 4.0       ## length of a piece of tyre track
const VERGE_STEP := 6.0       ## spacing along the road of the pieces that fray a verge into the ground
const CLUMP_REACH := 1.25     ## how far a clump's corners reach from its middle, as a share of its size
const RUT := Color(0.78, 0.78, 0.78)   ## a rut: the same ground, pressed down, in shadow
const RIM := Color(0.5, 0.5, 0.5)      ## the broken edge of a piece of road
const LOOSE := ["dirt", "sand", "snow", "packed_snow", "grass"]
const PAVED := ["asphalt", "concrete"]
const FRAY_CLEAR := 20.0   ## a road's edge frays no nearer a railway, or a patch's ragged outline, than this

var pieces := 0   ## clumps, pieces of tyre track and pieces of broken road laid (tests)
var frayed := PackedVector2Array()   ## the spots on its edges where a dirt or snow road frays (tests)

var _track: Track
var _rng := RandomNumberGenerator.new()
var _paints := {}   ## name -> _Paint, drawn in the order they were made


## One texture as the track draws it, and the triangles laid in it.
class _Paint:
	var texture: Texture2D
	var tint := Color.WHITE
	var material: Material = null   ## the ground's, which draws it by the lie of the land (Terrain)
	var uv := Vector2.ONE
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()

	func _init(tex: Texture2D, scale: float, col: Color) -> void:
		texture = tex
		tint = col
		uv = Vector2(scale / tex.get_width(), scale / tex.get_height())

	func tri(a: Vector2, b: Vector2, c: Vector2, shade: Color) -> void:
		var col := tint * shade
		verts.append(a)
		verts.append(b)
		verts.append(c)
		uvs.append(a * uv)
		uvs.append(b * uv)
		uvs.append(c * uv)
		colors.append(col)
		colors.append(col)
		colors.append(col)


func build(track: Track) -> void:
	_track = track
	_rng.seed = hash(track.id)
	# The paints in drawing order: loose ground, then the verge and ground where they fray, broken road on top.
	for section in track.sections:
		if section.surface in LOOSE:
			_paint(section.surface)
	for p in track.patches:
		if p.surface in LOOSE:
			_paint(p.surface)
	var explicit := track.environment.is_empty()
	var fray := explicit and track.verge_surface != track.ground_surface and track.ground_look.get("texture") != null
	var paved := explicit and track.road_surface in PAVED
	# A dirt or snow road frays into what lies beside it, if that is drawn: not the sky.
	var fray_road := explicit and not paved and (_beside_road() == "verge" or track.ground_look.get("texture") != null)
	if fray:
		_paint("verge")
		_paint("ground")
	if fray_road:
		_paint(_beside_road())
	_paint("road")
	for section in track.sections:
		if not section.surface in LOOSE:
			continue
		if section.side == 0.0:
			_dress_stretch(section, paved)
		else:
			_dress_side_stretch(section, paved)
	for p in track.patches:
		if p.ttl < 0.0 and p.level == 0 and p.surface in LOOSE:
			_dress_patch(p)
	if fray:
		_fray_verges()
	if fray_road:
		_fray_road()
	for paint: _Paint in _paints.values():
		if not paint.verts.is_empty():
			add_child(_mesh(paint))


## A stretch across the whole road.
func _dress_stretch(section: Dictionary, paved: bool) -> void:
	var loose := _paint(section.surface)
	for end in 2:
		var out := -1.0 if end == 0 else 1.0   # along the road, away from the stretch
		var a := -1.0
		while a <= 1.0:
			var o := _edge(section, a, end)
			var reach := _track.edge_reach(o, a)
			var lat := a * reach
			if _rng.randf() < 0.55:
				var big := _rng.randf() < 0.07
				var r := _rng.randf_range(4.5, 8.0) if big else _rng.randf_range(1.5, 4.0)
				_blob(loose, o + out * _rng.randf_range(0.0, r), lat, r)
			if paved and absf(lat) < _track.half_width_at(o) - 1.0 and _rng.randf() < 0.32:
				var d := pow(_rng.randf(), 2.0) * RUBBLE_REACH
				_rubble(o - out * d, lat + _rng.randf_range(-1.5, 1.5),
					lerpf(3.5, 1.2, d / RUBBLE_REACH) * _rng.randf_range(0.7, 1.2))
			a += EDGE_STEP / maxf(reach, EDGE_STEP)
		# More lies on the road past the far end, where the cars come out, than before the near one.
		var o_end: float = section.from if end == 0 else section.to
		var more := 1.6 if end == 1 else 1.0
		var width := _track.edge_reach(o_end, 1.0) + _track.edge_reach(o_end, -1.0)
		for i in int(SPILL_DENSITY * width * more):
			var a2 := _rng.randf_range(-1.0, 1.0)
			var d := minf(-SPILL_SCALE * more * log(1.0 - _rng.randf()), SPILL_REACH)
			var o2 := _edge(section, a2, end) + out * d
			_blob(loose, o2, a2 * _track.edge_reach(o2, a2), lerpf(3.2, 0.8, d / SPILL_REACH) * _rng.randf_range(0.6, 1.3))
	var surface: String = section.surface
	var inside := func(o: float, lat: float) -> bool: return _track.section_at(o, lat) == surface
	for lane in _lanes(_track.half_width_at((section.from + section.to) * 0.5)):
		for wheel in [-0.5, 0.5]:
			_wheel(loose, inside, section.from - SPILL_REACH, section.to + SPILL_REACH + CARRY_REACH,
				lane + wheel * WHEEL_TRACK, CARRY_REACH if paved else 0.0)


## A stretch along one side of the road.
func _dress_side_stretch(section: Dictionary, paved: bool) -> void:
	var loose := _paint(section.surface)
	var side: float = section.side
	var o: float = section.from
	while o < section.to:
		var inner := _track.side_section_inner(section, o)
		if inner < _track.edge_reach(o, side) - 2.0:
			var lat := side * inner
			if _rng.randf() < 0.6:
				_blob(loose, o, lat - side * _rng.randf_range(0.0, 3.5), _rng.randf_range(1.5, 3.8))
			if _rng.randf() < 0.7:
				var d := minf(-8.0 * log(1.0 - _rng.randf()), 36.0)
				_blob(loose, o + _rng.randf_range(-2.0, 2.0), lat - side * d,
					lerpf(2.8, 0.8, d / 36.0) * _rng.randf_range(0.6, 1.3))
			if paved and absf(lat) < _track.half_width_at(o) - 1.0 and _rng.randf() < 0.22:
				var d := pow(_rng.randf(), 2.0) * 16.0
				_rubble(o, lat + side * d, lerpf(3.0, 1.2, d / 16.0) * _rng.randf_range(0.7, 1.2))
		o += EDGE_STEP
	# The cars that cut the bend run through it a little in from its edge.
	var span: float = section.to - section.from
	var lane := side * (_track.side_section_inner(section, section.from + span * 0.5) + 7.0)
	var inside := func(at: float, lat: float) -> bool: return lat * side >= _track.side_section_inner(section, at)
	for wheel in [-0.5, 0.5]:
		_wheel(loose, inside, section.from, section.to + CARRY_REACH * 0.6, lane + wheel * WHEEL_TRACK,
			CARRY_REACH * 0.6 if paved else 0.0)


## A loose patch from the track file.
func _dress_patch(p: Dictionary) -> void:
	var loose := _paint(p.surface)
	var r: float = p.radius
	for i in int(TAU * r * 0.3):
		var angle := _rng.randf() * TAU
		var d := minf(-6.0 * log(1.0 - _rng.randf()), 24.0)
		var size := lerpf(2.8, 0.8, d / 24.0) * _rng.randf_range(0.6, 1.3)
		var at: Vector2 = p.pos + Vector2.from_angle(angle) * (_track.patch_reach(p, angle) + d - 1.0)
		if _clear(at, size * 1.3) and _track.inside_walls(at, size * CLUMP_REACH):
			_clump(loose, at, size)
	var o := _track.offset_of(p.pos)
	var lat := _track.lateral_of(p.pos, o)
	if absf(lat) > _track.half_width_at(o) + r:
		return   # off the road: nobody drives through it
	var pos: Vector2 = p.pos
	var inside := func(at: float, l: float) -> bool:
		var q := _at(at, l)
		return q.distance_to(pos) < _track.patch_reach(p, (q - pos).angle())
	for lane in [lat - r * 0.35, lat + r * 0.35]:
		if absf(lane) > _track.half_width_at(o):
			continue
		for wheel in [-0.5, 0.5]:
			_wheel(loose, inside, o - r * 1.3, o + r * 1.3 + CARRY_REACH * 0.5, lane + wheel * WHEEL_TRACK,
				CARRY_REACH * 0.5)


## The verge frays into the ground beside it, each reaching into the other.
func _fray_verges() -> void:
	var verge := _paint("verge")
	var ground := _paint("ground")
	for side in [-1.0, 1.0]:
		var o := 0.0
		while o < _track.length:
			var lat: float = side * (_track.half_width_at(o) + _track.verge)
			if _track.level_at(o) == 0 and _track.section_at(o, lat).is_empty() and not _track.is_gap(o, lat):
				if _rng.randf() < 0.6:
					_blob(verge, o, lat + side * _rng.randf_range(0.0, 3.5), _rng.randf_range(1.5, 4.0))
				if _rng.randf() < 0.45:
					_blob(ground, o, lat - side * _rng.randf_range(0.0, 3.5), _rng.randf_range(1.5, 3.5))
				if _rng.randf() < 0.05:
					_blob(verge, o, lat + side * _rng.randf_range(2.0, 7.0), _rng.randf_range(4.0, 7.0))
			o += VERGE_STEP


## A dirt or snow road runs out into what lies beside it, each reaching into the other, and the wheels have thrown
## a little of it out beyond its edge; but not over a railway, or a patch, whose outline the cars drive on as drawn.
func _fray_road() -> void:
	var road := _paint("road")
	var beside := _paint(_beside_road())
	for side in [-1.0, 1.0]:
		var o := 0.0
		while o < _track.length:
			var lat: float = side * _track.half_width_at(o)
			var edge := _at(o, lat)
			if _track.level_at(o) == 0 and _track.section_at(o, lat).is_empty() and not _track.is_gap(o, lat) \
					and not _track.on_railway(edge, FRAY_CLEAR) and not _near_patch(edge):
				frayed.append(edge)
				if _rng.randf() < 0.55:
					_blob(beside, o, lat - side * _rng.randf_range(0.0, 3.0), _rng.randf_range(1.5, 3.5))
				if _rng.randf() < 0.5:
					_blob(road, o, lat + side * _rng.randf_range(0.0, 4.0), _rng.randf_range(1.5, 4.0))
				if _rng.randf() < 0.06:
					_blob(road, o, lat + side * _rng.randf_range(4.0, 10.0), _rng.randf_range(2.0, 4.0))
			o += VERGE_STEP


## Whether `p` lies within FRAY_CLEAR of a patch on the ground, as far as its ragged outline reaches.
func _near_patch(p: Vector2) -> bool:
	for patch in _track.patches:
		if patch.level == 0 and p.distance_to(patch.pos) < patch.radius * (1.0 + Track.PATCH_RAG) + FRAY_CLEAR:
			return true
	return false


## What lies beside the road: its verge, or the ground where the verge is of the ground.
func _beside_road() -> String:
	return "verge" if _track.verge_surface != _track.ground_surface else "ground"


## One wheel's track along the road at `lat`, wandering a little, from `from` to `to`: a rut while
## `inside(offset, lateral)` holds, and once the wheel has come out, the loose ground carried on the tyre,
## thinning out over `carry` as it wears off.
func _wheel(paint: _Paint, inside: Callable, from: float, to: float, lat: float, carry: float) -> void:
	var phase := _rng.randf() * TAU
	var seen := false
	var came_out := INF
	var o := from
	while o < to:
		var next := o + TRACK_STEP
		var w := lat + _wander(o, phase)
		var keep := 0.0
		var shade := RUT
		if inside.call(o, w):
			seen = true
			came_out = INF
			keep = 0.85
		elif seen:
			came_out = minf(came_out, o)
			var t := (o - came_out) / maxf(carry, 1.0)
			if t >= 1.0:
				return
			keep = 0.9 * pow(1.0 - t, 1.8)
			shade = Color.WHITE
		if keep > 0.0 and _rng.randf() < keep and not _track.near_crossing(o) and not _over_water(o, w, TRACK_STEP):
			var a := _at(o, w)
			var b := _at(next, lat + _wander(next, phase))
			if _clear(a, 3.0) and _clear(b, 3.0):
				_dash(paint, a, b, shade)
		o = next


## Where the cars' wheel pairs run on a road of half width `w`: two lines, or three on a wide road.
func _lanes(w: float) -> Array[float]:
	var count := 3 if w > 40.0 else 2
	var out: Array[float] = []
	for i in count:
		out.append(lerpf(-0.55, 0.55, (i + 0.5) / count) * w + _rng.randf_range(-0.12, 0.12) * w)
	return out


func _wander(o: float, phase: float) -> float:
	return 2.5 * sin(o / 41.0 + phase) + sin(o / 13.0 + phase * 2.0)


## Where a stretch across the whole road begins (`end` 0) or ends (1) at `across`: -1 at one wall, 1 at the other.
func _edge(section: Dictionary, across: float, end: int) -> float:
	var e := _track.section_edges(section, across, 1.0)
	return e.x if end == 0 else e.y


func _at(o: float, lat: float) -> Vector2:
	return _track.point_at(o) + _track.right_at(o) * lat


## Whether a piece reaching `reach` round `lat` at offset `o` would lie on the water of a gap, or of the creek it
## belongs to, or on the creek's banks.
func _over_water(o: float, lat: float, reach: float) -> bool:
	if _track.on_water(_at(o, lat), reach):
		return true
	if absf(lat) - reach > _track.half_width_at(o) + _track.verge + Track.GAP_WATER:
		return false
	for g in _track.gaps:
		if fposmod(o + reach - g.from, _track.length) <= g.to - g.from + 2.0 * reach:
			return true
	return false


## Whether a piece reaching `r` from `at` keeps off every boost pad on the ground.
func _clear(at: Vector2, r: float) -> bool:
	for pad in _track.pads:
		if pad.level != 0:
			continue
		var local: Vector2 = (at - pad.centre).rotated(-pad.turn)
		if absf(local.x) <= Track.PAD_LENGTH / 2.0 + r and absf(local.y) <= Track.PAD_HALF_WIDTH + r:
			return false
	return true


## An irregular clump of `paint` round the spot `lat` across the road at offset `o`, moved in from the walls far
## enough to keep inside them, and left out over the water of a gap.
func _blob(paint: _Paint, o: float, lat: float, r: float) -> void:
	var reach := r * CLUMP_REACH
	# The walls step in and out between the track's samples, and inside a bend the offset runs faster than the
	# ground beside the road: look twice the clump's reach either way.
	var walls := INF
	for k in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		walls = minf(walls, _track.edge_reach(o + k * reach, lat))
	var room := walls - reach
	if room <= 0.0 or _track.near_crossing(o):
		return
	lat = clampf(lat, -room, room)
	if _over_water(o, lat, reach):
		return
	var at := _at(o, lat)
	if _clear(at, r * 1.3):
		_clump(paint, at, r)


func _clump(paint: _Paint, at: Vector2, r: float) -> void:
	var sides := clampi(roundi(r * 1.6) + 3, 4, 9)
	var turn := _rng.randf() * TAU
	var first := Vector2.ZERO
	var prev := Vector2.ZERO
	for i in sides:
		var corner := Vector2.from_angle(turn + TAU * (i + _rng.randf_range(-0.3, 0.3)) / sides)
		var p := at + corner * r * _rng.randf_range(0.6, CLUMP_REACH)
		if i == 0:
			first = p
		else:
			paint.tri(at, prev, p, Color.WHITE)
		prev = p
	paint.tri(at, prev, first, Color.WHITE)
	pieces += 1


## A broken piece of road lying in a stretch, its broken edge darker.
func _rubble(o: float, lat: float, r: float) -> void:
	if _track.near_crossing(o) or _over_water(o, lat, r + 1.0):
		return
	var at := _at(o, lat)
	if not _clear(at, r * 1.3 + 1.0):
		return
	var road := _paint("road")
	var sides := _rng.randi_range(4, 6)
	var turn := _rng.randf() * TAU
	var shape := PackedVector2Array()
	for i in sides:
		var corner := Vector2.from_angle(turn + TAU * (i + _rng.randf_range(-0.25, 0.25)) / sides)
		shape.append(corner * r * _rng.randf_range(0.7, 1.15))
	var grow := (r + 1.0) / r
	for i in sides:
		road.tri(at, at + shape[i] * grow, at + shape[(i + 1) % sides] * grow, RIM)
	for i in sides:
		road.tri(at, at + shape[i], at + shape[(i + 1) % sides], Color.WHITE)
	pieces += 1


## A piece of tyre track two pixels wide from `a` to `b`.
func _dash(paint: _Paint, a: Vector2, b: Vector2, shade: Color) -> void:
	var n := (b - a).orthogonal().normalized()
	paint.tri(a - n, a + n, b + n, shade)
	paint.tri(a - n, b + n, b - n, shade)
	pieces += 1


func _paint(name: String) -> _Paint:
	if not _paints.has(name):
		match name:
			"road":
				_paints[name] = _Paint.new(Art.tex(_track.road_surface), 1.0, _track.road_tint())
			"verge":
				_paints[name] = _Paint.new(Art.tex(_track.verge_surface), 1.0, Color.WHITE)
			"ground":
				_paints[name] = _Paint.new(_track.ground_look.texture, _track.ground_look.scale, _track.ground_look.tint)
				_paints[name].material = _track.ground_look.material
			_:
				_paints[name] = _Paint.new(Art.tex(name), 1.0, Color.WHITE)
	return _paints[name]


func _mesh(paint: _Paint) -> MeshInstance2D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = paint.verts
	arrays[Mesh.ARRAY_TEX_UV] = paint.uvs
	arrays[Mesh.ARRAY_COLOR] = paint.colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.texture = paint.texture
	mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mi.material = paint.material
	return mi
