class_name TerrainRelief
extends MeshInstance2D
## Local off-road relief. Its noise fades out at the road and water before the
## shared course heights are applied to the whole landscape.

enum Crater { IMPACT, VOLCANIC }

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
	if track.data.get("theme", "") == "alps":
		skin.set_shader_parameter("crag_height_per_pixel", 1.0 / RaceProjection.height_offset(1.0).y)
		skin.set_shader_parameter("crag_sun", SUN.normalized())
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
	var seed_value := int(track.data.get("decor", {}).get("seed", 1)) + 73
	var mesa := track.ground_surface == "sand" and theme not in ["beach", "hell", "moon"]
	var broad := _noise(seed_value, 380.0 if theme in ["beach", "moon"] else 460.0, 2)
	var massif := _noise(seed_value + 191, 700.0, 2)
	var ridge := _noise(seed_value + 259, 360.0, 1)
	var crag := _noise(seed_value + 389, 165.0, 1)
	var heights := PackedFloat32Array()
	heights.resize(_heights.size())
	for y in _size.y:
		for x in _size.x:
			var i := y * _size.x + x
			if _heights[i] == 0.0:
				continue
			var p := _origin + Vector2(x, y) * CELL
			if track.sea != null and track.sea.covers(p, 0.0):
				_heights[i] = 0.0
				continue
			var n := broad.get_noise_2dv(p)
			if mesa:
				# Broad, flat benches step down the edges of the plateau.
				var t := smoothstep(-0.45, 0.78, n)
				var step := t * 3.0
				var bench := (floorf(step) + smoothstep(0.65, 1.0, fposmod(step, 1.0))) / 3.0
				heights[i] = 142.0 * smoothstep(-0.6, 0.2, massif.get_noise_2dv(p)) * pow(maxf(bench, smoothstep(0.66, 0.94, t)), 1.3)
			else:
				match theme:
					"alps":
						# Intersect two creased ridges within each broad massif.
						var crest := pow(1.0 - absf(ridge.get_noise_2dv(p)), 2.0)
						var spur := pow(1.0 - absf(crag.get_noise_2dv(p)), 2.6)
						var ridges := minf(0.72 * crest + 0.38 * spur, 1.0)
						heights[i] = 182.0 * smoothstep(-0.55, 0.3, massif.get_noise_2dv(p)) * pow(ridges, 1.25)
					"beach": heights[i] = 48.0 * smoothstep(-0.15, 0.95, n)
					"moon": heights[i] = 24.0 * smoothstep(-0.25, 0.85, n)
					"hell": heights[i] = 16.0 * smoothstep(-0.3, 0.85, n)
					_: heights[i] = 78.0 * smoothstep(-0.25, 0.9, n)
	if theme in ["hell", "moon"]:
		_stamp_craters(heights, seed_value, Crater.VOLCANIC if theme == "hell" else Crater.IMPACT)
	for y in _size.y:
		for x in _size.x:
			var i := y * _size.x + x
			var border := mini(mini(x, _size.x - 1 - x), mini(y, _size.y - 1 - y))
			_heights[i] *= heights[i] * smoothstep(1.0, 6.0, float(border))
	# Keep neighbouring rows in screen order, even on the steepest banks.
	for y in range(1, _size.y):
		_limit_row(y, y - 1)
	for y in range(_size.y - 2, -1, -1):
		_limit_row(y, y + 1)


## Visit only the cells touched by each caldera or impact crater. The seeded
## centres are in the same world coordinates as the relief mesh.
func _stamp_craters(heights: PackedFloat32Array, seed_value: int, kind: Crater) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 660
	var volcanic := kind == Crater.VOLCANIC
	var spacing := 780.0 if volcanic else 600.0
	var count := Vector2i((Vector2(_size) * CELL / spacing).ceil()) + Vector2i.ONE
	var detail := _noise(seed_value + 521, 150.0, 1)
	for y in count.y:
		for x in count.x:
			var centre := Vector2(x, y) * spacing + Vector2(rng.randf_range(-110, 110), rng.randf_range(-110, 110))
			if rng.randf() < (0.15 if volcanic else 0.2):
				continue
			var radius := rng.randf_range(360, 540) if volcanic else rng.randf_range(150, 250)
			var scale_h := rng.randf_range(0.78, 1.12) if volcanic else rng.randf_range(0.5, 1.35)
			var peak := 14.0 if not volcanic and rng.randf() < 0.45 else 0.0
			var reach := Vector2.ONE * radius * (1.0 if volcanic else 1.55)
			var lo := Vector2i(((centre - reach) / CELL).floor()).max(Vector2i.ZERO)
			var hi := Vector2i(((centre + reach) / CELL).ceil()).min(_size - Vector2i.ONE)
			for row in range(lo.y, hi.y + 1):
				for col in range(lo.x, hi.x + 1):
					var i := row * _size.x + col
					var p := Vector2(col, row) * CELL
					var u := p.distance_to(centre) / radius
					if u >= (1.0 if volcanic else 1.55) or _heights[i] <= 0.0:
						continue
					var n := detail.get_noise_2dv(p + _origin)
					if volcanic:
						heights[i] = maxf(heights[i], _cone_height(u, scale_h, n))
					else:
						heights[i] = _impact_height(u, scale_h, n, heights[i], peak)


func _cone_height(distance_in_radii: float, scale_h: float, noise: float) -> float:
	var u := distance_in_radii
	var flank := 1.0 - smoothstep(0.52, 1.0, u)
	var dip := 1.0 - smoothstep(0.18, 0.52, u)
	var rim := exp(-pow((u - 0.52) / 0.09, 2.0))
	var cone := minf(1.0, flank * (1.0 - 0.45 * dip) + 0.22 * rim)
	return scale_h * 148.0 * cone * (0.86 + 0.28 * pow(1.0 - absf(noise), 2.0))


func _impact_height(distance_in_radii: float, scale_h: float, noise: float, ground: float, peak: float) -> float:
	var u := distance_in_radii
	var wear := smoothstep(-0.7, 0.7, noise)
	var rim := exp(-pow((u * (0.9 + 0.2 * wear) - 1.0) / 0.19, 2.0))
	var floor_height := ground * lerpf(0.3, 1.0, smoothstep(0.55, 0.95, u))
	return floor_height + scale_h * 52.0 * rim * (0.4 + 0.85 * wear) + peak * exp(-pow(u / 0.22, 2.0))


func _noise(seed_value: int, breadth: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / breadth
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.4
	return noise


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
			shades.append(Color(light, normal.z, light))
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
