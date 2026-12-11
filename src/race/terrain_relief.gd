class_name TerrainRelief
extends MeshInstance2D
## A textured heightfield in the same tilted view as the cars. The race still
## runs on its existing plane, so flatten the field under roads and water.

const CELL := 22.0
const REACH := 500.0
const BLEND := 105.0
const MAX_SLOPE := 0.85
const CELL_DIAGONAL := CELL * sqrt(2.0)
const SUN := Vector3(-Track.SUN_SHADOW.x, -Track.SUN_SHADOW.y, 0.48)
const FLAT_SHADE := 128.0 / 255.0

var _origin := Vector2.ZERO
var _size := Vector2i.ZERO
var _heights := PackedFloat32Array()


func build(track: Track, ground: Polygon2D) -> void:
	var area := track.bounds.grow(REACH)
	_origin = area.position
	_size = Vector2i((area.size / CELL).ceil()) + Vector2i.ONE
	_heights.resize(_size.x * _size.y)
	_heights.fill(1.0)
	_grade_course(track, area)
	_shape(track)
	mesh = _make_mesh()
	texture = ground.texture
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var skin := ground.material.duplicate() as ShaderMaterial
	skin.set_shader_parameter("relief", true)
	skin.set_shader_parameter("relief_tint", ground.modulate)
	material = skin
	_frame_ground(ground)


## The distant ground meets the mesh at its flat edge, without drawing underneath it.
func _frame_ground(ground: Polygon2D) -> void:
	var end := _origin + Vector2(_size - Vector2i.ONE) * CELL
	ground.polygon += PackedVector2Array([_origin, Vector2(end.x, _origin.y), end, Vector2(_origin.x, end.y)])
	ground.polygons = [PackedInt32Array([0, 1, 5, 4]), PackedInt32Array([1, 2, 6, 5]),
		PackedInt32Array([2, 3, 7, 6]), PackedInt32Array([3, 0, 4, 7])]


## A ground point projected onto the same triangle as the visible mesh.
func ground_position(point: Vector2) -> Vector2:
	var grid := (point - _origin) / CELL
	var cell := Vector2i(grid.floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _size.x - 1 or cell.y >= _size.y - 1:
		return point
	var f := grid - Vector2(cell)
	var i := cell.y * _size.x + cell.x
	var b := _heights[i + 1]
	var c := _heights[i + _size.x]
	var height: float
	if f.x + f.y <= 1.0:
		height = _heights[i] * (1.0 - f.x - f.y) + b * f.x + c * f.y
	else:
		height = _heights[i + _size.x + 1] * (f.x + f.y - 1.0) + b * (1.0 - f.y) + c * (1.0 - f.x)
	return point + RaceProjection.height_offset(height)


func _grade_course(track: Track, area: Rect2) -> void:
	var count := track.centre.size()
	# A whole grid cell beyond the margin keeps triangles touching the road flat.
	var wall_clearance := track.wall_width() + 16.0 + CELL_DIAGONAL
	for i in count:
		var offset := float(i) / count * track.length
		_flatten(track.centre[i], maxf(track.edge_reach(offset, -1.0), track.edge_reach(offset, 1.0)) + wall_clearance)
	for route in track.alternate_routes:
		var steps := maxi(1, ceili(route.length / CELL))
		for i in steps + 1:
			_flatten(route.start.lerp(route.end, float(i) / steps), route.half_width + AlternateRoute.SHOULDER + CELL * 2.0)
	for fixture in track.course_fixtures:
		_flatten(fixture.pos, float(fixture.size) * 0.72 + CELL_DIAGONAL)
	for patch in track.patches:
		_flatten(patch.pos, float(patch.radius) * (1.0 + Track.PATCH_RAG) + CELL_DIAGONAL)
	for creek in track.creeks:
		for i in range(0, creek.course.size(), 2):
			_flatten(creek.course[i], creek.half_widths[i] + creek.banks[i] + CELL * 2.0)
		for pool in creek.pools:
			_flatten(pool.pos, float(pool.radius) + Creek.BANK.y + CELL * 2.0)
	if track.sea != null:
		for p in track.sea.waterline(area.grow(CELL * 3.0), CELL):
			_flatten(p, track.sea.shore_width(p) + CELL * 2.0)
	for train in track.trains:
		var at: Vector2 = train.centre
		var along: Vector2 = train.dir
		var steps := ceili(float(train.reach) / CELL)
		for i in range(-steps, steps + 1):
			_flatten(at + along * (i * CELL), Track.RAILWAY_HALF_WIDTH + CELL * 2.0)


## Stamp a level patch into the grade mask and round off the slope beside it.
func _flatten(point: Vector2, radius: float) -> void:
	var p := (point - _origin) / CELL
	var reach := Vector2.ONE * ((radius + BLEND) / CELL)
	var lo := Vector2i((p - reach).floor()).max(Vector2i.ZERO)
	var hi := Vector2i((p + reach).ceil()).min(_size - Vector2i.ONE)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var distance := p.distance_to(Vector2(x, y)) * CELL
			var i := y * _size.x + x
			_heights[i] = minf(_heights[i], smoothstep(radius, radius + BLEND, distance))


func _shape(track: Track) -> void:
	var theme: String = track.data.get("theme", "")
	var amplitude := 108.0
	var breadth := 320.0
	match theme:
		"beach":
			amplitude = 58.0
			breadth = 285.0
		"alps", "hell", "moon":
			amplitude = 128.0
			breadth = 300.0
		_:
			if track.ground_surface == "sand":
				amplitude = 112.0
				breadth = 270.0
	var noise := FastNoiseLite.new()
	noise.seed = int(track.data.get("decor", {}).get("seed", 1)) + 73
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / breadth
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.35
	for y in _size.y:
		for x in _size.x:
			var i := y * _size.x + x
			var p := _origin + Vector2(x, y) * CELL
			if track.sea != null and track.sea.covers(p, 0.0):
				_heights[i] = 0.0
				continue
			var border := mini(mini(x, _size.x - 1 - x), mini(y, _size.y - 1 - y))
			var rise := smoothstep(-0.38, 0.65, noise.get_noise_2dv(p))
			_heights[i] *= rise * amplitude * smoothstep(1.0, 6.0, float(border))
	# Keep neighbouring rows in screen order, even on the steepest banks.
	for y in range(1, _size.y):
		_limit_row(y, y - 1)
	for y in range(_size.y - 2, -1, -1):
		_limit_row(y, y + 1)


func _limit_row(y: int, neighbor: int) -> void:
	for x in _size.x:
		var i := y * _size.x + x
		_heights[i] = minf(_heights[i], _heights[neighbor * _size.x + x] + MAX_SLOPE * CELL)


func _make_mesh() -> ArrayMesh:
	var points := PackedVector2Array()
	var coords := PackedVector2Array()
	var shades := PackedColorArray()
	var indices := PackedInt32Array()
	var sun := SUN.normalized()
	for y in _size.y:
		for x in _size.x:
			var i := y * _size.x + x
			var p := _origin + Vector2(x, y) * CELL
			points.append(p + RaceProjection.height_offset(_heights[i]))
			coords.append(p)
			var dx := _heights[y * _size.x + mini(x + 1, _size.x - 1)] - _heights[y * _size.x + maxi(x - 1, 0)]
			var dy := _heights[mini(y + 1, _size.y - 1) * _size.x + x] - _heights[maxi(y - 1, 0) * _size.x + x]
			var normal := Vector3(-dx, -dy, 2.0 * CELL).normalized()
			var light := clampf(FLAT_SHADE + (normal.dot(sun) - sun.z) * 0.47, 0.0, 1.0)
			shades.append(Color(light, light, light))
			if x < _size.x - 1 and y < _size.y - 1:
				var next := i + _size.x
				indices.append_array([i, i + 1, next, i + 1, next + 1, next])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_COLOR] = shades
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
