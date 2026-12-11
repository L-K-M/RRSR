class_name CarModel
extends Node2D
## Flat-shaded 3D body drawn into the car's existing canvas layer. Track decks and scenery can still
## occlude it using the same draw order as the rest of the 2D world.

const TYRE := Color("25242c")
const GLASS := Color("496175")
const LIGHT := Vector3(-0.477, 0.795, -0.371)
const SHADOW := Color(0.06, 0.045, 0.06, 0.38)
const SHADOW_OFFSET := Vector2(0.25, 0.4)
const OPEN_CABINS := ["roadster", "buggy", "openwheel", "hotrod"]
# Hull width, nose width, tail width (fractions of the tyre span), then height as a fraction of car width.
# The cabin runs from front to back along the car (nose = -0.5), followed by its width and rise.
const PROFILES := {
	"hatch":       [0.92, 0.84, 0.92, 0.31, -0.25, 0.43, 0.79, 0.28],
	"coupe":       [0.91, 0.79, 0.84, 0.27, -0.16, 0.32, 0.74, 0.24],
	"gt":          [0.96, 0.91, 0.97, 0.28, -0.17, 0.27, 0.71, 0.22],
	"mini":        [0.91, 0.84, 0.85, 0.32, -0.29, 0.40, 0.83, 0.32],
	"sedan":       [0.88, 0.91, 0.90, 0.33, -0.21, 0.27, 0.80, 0.30],
	"wagon":       [0.93, 0.90, 0.96, 0.35, -0.25, 0.45, 0.87, 0.31],
	"pickup":      [0.93, 0.90, 0.95, 0.35, -0.26, 0.08, 0.86, 0.41],
	"van":         [0.96, 0.97, 0.98, 0.40, -0.48, 0.46, 0.96, 0.52],
	"muscle":      [0.94, 0.90, 0.90, 0.32, -0.04, 0.32, 0.77, 0.29],
	"roadster":    [0.91, 0.74, 0.78, 0.26, -0.18, 0.25, 0.71, 0.17],
	"buggy":       [0.66, 0.74, 0.87, 0.30, -0.22, 0.34, 0.62, 0.19],
	"rally":       [0.98, 0.92, 0.98, 0.32, -0.27, 0.26, 0.79, 0.28],
	"wedge":       [0.93, 0.68, 0.98, 0.22, -0.24, 0.25, 0.74, 0.20],
	"proto":       [0.98, 0.93, 0.99, 0.25, -0.18, 0.37, 0.53, 0.21],
	"openwheel":   [0.60, 0.62, 0.61, 0.24, -0.09, 0.34, 0.50, 0.13],
	"monster":     [0.69, 0.87, 0.91, 0.49, -0.24, 0.24, 0.63, 0.39],
	"jeep":        [0.84, 0.77, 0.91, 0.39, -0.18, 0.40, 0.73, 0.40],
	"limo":        [0.94, 0.89, 0.91, 0.34, -0.33, 0.35, 0.86, 0.28],
	"interceptor": [0.99, 0.91, 0.88, 0.34, -0.15, 0.32, 0.82, 0.28],
	"hotrod":      [0.71, 0.66, 0.86, 0.33, -0.02, 0.34, 0.72, 0.18],
	"microcar":    [0.96, 0.90, 0.76, 0.33, -0.36, 0.31, 0.86, 0.35],
	"banger":      [0.92, 0.94, 0.87, 0.34, -0.22, 0.32, 0.81, 0.32],
	"drift":       [0.98, 0.80, 0.94, 0.27, -0.18, 0.32, 0.79, 0.23],
	"hyper":       [0.98, 0.72, 0.98, 0.25, -0.29, 0.21, 0.68, 0.21],
	"classic":     [0.88, 0.74, 0.74, 0.38, -0.08, 0.33, 0.76, 0.32],
	"streamliner": [0.89, 0.47, 0.50, 0.31, -0.16, 0.26, 0.66, 0.18],
	"cabover":     [0.93, 0.97, 0.97, 0.33, -0.48, -0.10, 0.91, 0.50],
}

const MIN_FACE_AREA := 0.01   ## square world pixels; smaller faces (the tip of a spike) are left out

class Face:
	var vertices: PackedVector3Array
	var normal: Vector3
	var area: float
	var colour: Color
	var uvs: PackedVector2Array

	func _init(points: PackedVector3Array, paint: Color) -> void:
		vertices = points
		# Newell's method: every vertex counts, so a ring with a collapsed or sharply tapered corner keeps
		# its true facing (three points alone can flip or vanish there).
		var sum := Vector3.ZERO
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			sum += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
		normal = sum.normalized()
		area = sum.length() * 0.5
		colour = paint

static var _liveries := {}

var _faces: Array[Face] = [] # Wheels first, then the body above them and details.
var _footprint: PackedVector3Array
var _decals: Texture2D
var _yaw := INF
var _lift := 0.0
var _ground_grade := Vector2.ZERO
var _body_grade := Vector2.ZERO


func setup(model: Dictionary, paint: Color) -> void:
	if CarShapes.SHAPES.has(model.body):
		_build(model, paint, CarShapes.SHAPES[model.body])
		return
	var size: Vector2 = model.size
	var style: String = model.body
	var profile: Array = PROFILES[style]
	var hull_height: float = size.x * profile[3]
	var exposed: bool = profile[0] < 0.8
	var wheel_height := size.x * (0.40 if style == "monster" else 0.29)
	var tyre_length := size.y * (0.23 if exposed else 0.19)
	var tyre_width := size.x * (0.24 if exposed else 0.19)
	for side in [-1.0, 1.0]:
		for axle in [-1.0, 1.0]:
			var x: float = side * (size.x * 0.53 - tyre_width * 0.5)
			var z: float = axle * size.y * 0.31
			var bottom := _ring(tyre_width, 1.0, 1.0, z - tyre_length * 0.45, z + tyre_length * 0.45, 0.0, x)
			var top := _ring(tyre_width, 1.0, 1.0, z - tyre_length * 0.5, z + tyre_length * 0.5, wheel_height, x)
			_loft(bottom, top, TYRE, TYRE.lightened(0.11))
	var width: float = size.x * profile[0]
	var nose: float = profile[1]
	var tail: float = profile[2]
	_footprint = _ring(maxf(width, size.x * 0.95), maxf(nose, 0.8), maxf(tail, 0.8), -size.y * 0.50, size.y * 0.50, 0.0)
	var sill := _ring(width, nose, tail, -size.y * 0.49, size.y * 0.49, wheel_height * 0.42)
	var hood := _ring(width * 0.95, nose, tail, -size.y * 0.46, size.y * 0.46, hull_height)
	_decals = _livery(model.livery, model.livery_color)
	_loft(sill, hood, paint, paint, size)

	for side in [-1.0, 1.0]:
		_panel(side * width * nose * 0.27, -size.y * 0.409, size.x * 0.13, 1.8, hull_height, Color("fff0bf"))
		_panel(side * width * tail * 0.28, size.y * 0.414, size.x * 0.14, 1.65, hull_height, Color("e9574d"))
	if style in ["pickup", "cabover"]:
		# The sunken-looking bed makes the two cab shapes easy to pick out overhead.
		_panel(0.0, size.y * (0.27 if style == "pickup" else 0.17), size.x * 0.55,
			size.y * (0.28 if style == "pickup" else 0.49), hull_height, TYRE.lightened(0.14))
	# Offset window tops to make a longer windscreen than rear window on cab-forward bodies.
	var front: float = size.y * profile[4]
	var rear: float = size.y * profile[5]
	var cabin_width: float = size.x * profile[6]
	var roof := hull_height + size.x * float(profile[7])
	var slope := 0.09 if style in ["van", "cabover"] else 0.24
	var cabin := _ring(cabin_width, 0.94, 0.98, front, rear, hull_height)
	var lid := _ring(cabin_width * 0.82, 0.94, 0.98, lerpf(front, rear, slope), lerpf(rear, front, slope * 0.65), roof)
	var open := style in OPEN_CABINS
	_loft(cabin, lid, GLASS, TYRE.lightened(0.10) if open else paint, Vector2.ZERO if open else size)


## A body made of the parts in its CarShapes entry, in their order: wheels first, then what stands on them.
func _build(model: Dictionary, paint: Color, shape: Dictionary) -> void:
	var size: Vector2 = model.size
	_decals = _livery(model.livery, model.livery_color)
	var corner := CarShapes.ROUND_BEVEL if shape.get("round", false) else -1.0
	_footprint = _ring(size.x * 0.95, 1.0, 1.0, -size.y * 0.5, size.y * 0.5, 0.0, 0.0, corner)
	for part: Array in shape.parts:
		var options: Dictionary = part[8] if part.size() > 8 else {}
		_part(part, options, part[1], size, paint)
		if options.get("mirror", false):
			_part(part, options, -part[1], size, paint)


func _part(part: Array, options: Dictionary, across: float, size: Vector2, paint: Color) -> void:
	var kind: String = part[0]
	var x := across * size.x
	var z: float = part[2] * size.y
	var width: float = part[3] * size.x
	var length: float = part[4] * size.y
	var y: float = part[5] * size.x
	var height: float = part[6] * size.x
	var colour := CarShapes.colour(part[7], paint)
	var nose: float = options.get("nose", 1.0)
	var tail: float = options.get("tail", 1.0)
	var front := z - length * 0.5
	var rear := z + length * 0.5
	var corner := CarShapes.ROUND_BEVEL if kind in ["round", "dome"] or options.get("round", false) else -1.0
	var top_colour := CarShapes.colour(options.get("cap", part[7]), paint)
	var decals := size if options.get("livery", false) else Vector2.ZERO
	match kind:
		"panel":
			_add(Face.new(_ring(width, nose, tail, front, rear, y, x, corner), colour))
		"wheel":
			var bottom := _ring(width, 1.0, 1.0, z - length * 0.45, z + length * 0.45, y, x)
			var tread := _ring(width, 1.0, 1.0, front, rear, y + height, x)
			_loft(bottom, tread, colour, colour.lightened(0.11))
		"dome":
			# Two steps: steep sides, then a shoulder up to a flatter crown.
			var base := _ring(width, nose, tail, front, rear, y, x, corner)
			var shoulder := _ring(width * 0.86, nose, tail, front + length * 0.07, rear - length * 0.07, y + height * 0.6, x, corner)
			var crown := _ring(width * 0.5, nose, tail, front + length * 0.25, rear - length * 0.25, y + height, x, corner)
			_loft(base, shoulder, colour, colour, Vector2.ZERO, false)
			_loft(shoulder, crown, colour, top_colour, decals)
		_:
			var scale: float = options.get("top", 1.0)
			var inset: Array = options.get("in", [0.0, 0.0])
			var base := _ring(width, nose, tail, front, rear, y, x, corner)
			var lid := _ring(width * scale, nose, tail, front + length * inset[0], rear - length * inset[1], y + height, x, corner)
			_loft(base, lid, colour, top_colour, decals)


func pose(yaw: float, lift: float, ground_grade := Vector2.ZERO, body_grade := Vector2.ZERO) -> void:
	if _yaw == yaw and _lift == lift and _ground_grade == ground_grade and _body_grade == body_grade:
		return
	_yaw = yaw
	_lift = lift
	_ground_grade = ground_grade
	_body_grade = body_grade
	rotation = -yaw # The projected vertices already include the car's heading.
	queue_redraw()


func _draw() -> void:
	var heading := Transform2D(_yaw, Vector2.ZERO)
	var shadow := PackedVector2Array()
	for vertex in _footprint:
		shadow.append(heading * Vector2(vertex.x, vertex.z) + SHADOW_OFFSET * (3.0 + _lift))
	draw_colored_polygon(shadow, SHADOW)

	# Rotate the fixed camera and light into the car's local space for back-face culling and shading.
	var grade := _body_grade.rotated(-_yaw)
	var up := Vector3(-grade.x, 1.0, -grade.y).normalized()
	var back := Vector3(0.0, grade.y, 1.0).normalized()
	var tilt := Basis(up.cross(back), up, back)
	var view := tilt.transposed() * Vector3(0.0, RaceProjection.GROUND_SCALE.y, RaceProjection.HEIGHT_SCALE).rotated(Vector3.UP, _yaw)
	var sun := tilt.transposed() * LIGHT.rotated(Vector3.UP, _yaw)
	var to_screen := _screen_transform(tilt, heading)
	var vertices := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for face in _faces:
		if face.normal.dot(view) <= 0.005:
			continue
		var first := vertices.size()
		var light := 0.57 + 0.52 * maxf(0.0, face.normal.dot(sun))
		var shade := Color(light, light, light)
		var colour := face.colour * shade
		for vertex in face.vertices:
			var p := to_screen * vertex
			vertices.append(Vector2(p.x, p.y))
			colours.append(colour)
		# Faces are triangles or convex caps. Keep painter order within each batch.
		for i in range(first + 2, vertices.size()):
			indices.append(first)
			indices.append(i - 1)
			indices.append(i)
		if not face.uvs.is_empty() and _decals != null:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, vertices, colours)
			draw_polygon(vertices.slice(first), PackedColorArray([shade]), face.uvs, _decals)
			vertices.clear()
			colours.clear()
			indices.clear()
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, vertices, colours)


## Where a point of the body lands on screen (z is 0): tilted with the body, turned to the heading and raised by its
## height above the graded ground.
func _project(vertex: Vector3, tilt: Basis, heading: Transform2D) -> Vector3:
	var tilted := tilt * vertex
	var ground := heading * Vector2(tilted.x, tilted.z)
	# The course mesh already supplies the ground rise at this corner.
	var clearance := tilted.y + _lift - _ground_grade.dot(ground)
	var point := ground + RaceProjection.height_offset(clearance)
	return Vector3(point.x, point.y, 0.0)


## _project as one matrix, built from where it puts the axes. Every step is linear in the point (the lift only
## shifts it), and one matrix product per vertex draws a car in about two thirds of the time.
func _screen_transform(tilt: Basis, heading: Transform2D) -> Transform3D:
	var origin := _project(Vector3.ZERO, tilt, heading)
	var x := _project(Vector3.RIGHT, tilt, heading) - origin
	var y := _project(Vector3.UP, tilt, heading) - origin
	var z := _project(Vector3.BACK, tilt, heading) - origin
	return Transform3D(Basis(x, y, z), origin)

## A flat-sided ring, bevelled in the corners. Front and rear widths can be different. A `corner` of 0 or more
## cuts the corners by that share of the ring's narrower side (CarShapes.ROUND_BEVEL makes it nearly round).
func _ring(width: float, nose: float, tail: float, front: float, rear: float, y: float, x := 0.0, corner := -1.0) -> PackedVector3Array:
	var fw := width * nose * 0.5
	var rw := width * tail * 0.5
	var bevel := minf(width * 0.095, (rear - front) * 0.14)
	if corner >= 0.0:
		bevel = corner * minf(width * minf(nose, tail), rear - front)
	# A sharply pointed end would otherwise cross its own corners.
	bevel = minf(bevel, minf(fw, rw) * 0.9)
	return PackedVector3Array([
		Vector3(x - fw + bevel, y, front), Vector3(x - fw, y, front + bevel),
		Vector3(x - rw, y, rear - bevel), Vector3(x - rw + bevel, y, rear),
		Vector3(x + rw - bevel, y, rear), Vector3(x + rw, y, rear - bevel),
		Vector3(x + fw, y, front + bevel), Vector3(x + fw - bevel, y, front),
	])


func _loft(base: PackedVector3Array, cap: PackedVector3Array, sides: Color, top: Color, paint_size := Vector2.ZERO, with_cap := true) -> void:
	for i in base.size():
		var next := (i + 1) % base.size()
		# The tapered corners can twist the side quads. Submit planar triangles so the
		# silhouette remains valid when a side turns nearly edge-on to the camera.
		_add(Face.new(PackedVector3Array([base[i], base[next], cap[next]]), sides))
		_add(Face.new(PackedVector3Array([base[i], cap[next], cap[i]]), sides))
	if not with_cap:
		return
	var face := Face.new(cap, top)
	if paint_size != Vector2.ZERO:
		for vertex in cap:
			face.uvs.append(Vector2(vertex.x, vertex.z) / paint_size + Vector2(0.5, 0.5))
	_add(face)


## Keeps a face unless it has collapsed to nothing (the point of a spike): those cannot be drawn.
func _add(face: Face) -> void:
	if face.area >= MIN_FACE_AREA:
		_faces.append(face)


func _panel(x: float, z: float, width: float, length: float, y: float, colour: Color) -> void:
	_add(Face.new(_ring(width, 1.0, 1.0, z - length * 0.5, z + length * 0.5, y, x), colour))


static func _livery(kind: String, colour: Color) -> Texture2D:
	if kind == "plain":
		return null
	var key := kind + colour.to_html()
	if _liveries.has(key):
		return _liveries[key]
	const W := 32
	const H := 48
	var image := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var dx := absf(x - (W - 1) * 0.5)
			var painted := false
			match kind:
				"centre": painted = dx < 2.5
				"twin": painted = dx > 2.0 and dx < 5.0
				"sides": painted = dx > 9.0 and dx < 12.0
				"nose": painted = y >= 7 and y <= 10
				"chequer": painted = y >= 19 and y < 27 and (floori(x / 4.0) + floori(y / 4.0)) % 2 == 0
				"sash": painted = absf(x - W * 0.5 - (y - H * 0.5) * 0.45) < 2.0
				"roundel": painted = Vector2(x - W * 0.5, y - H * 0.54).length_squared() < 25.0
			if painted:
				image.set_pixel(x, y, colour)
	var texture := ImageTexture.create_from_image(image)
	_liveries[key] = texture
	return texture
