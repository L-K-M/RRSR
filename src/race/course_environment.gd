class_name CourseEnvironment
extends RefCounted
## Draws the ground that racers drive on and the banks they can hit. The strip
## meshes use the same edge samples as the collision geometry.

const TRAIL_TINT := Color(0.94, 0.91, 0.85, 0.77)


static func draw_trail(track: Track, surface: String) -> void:
	var count := track.centre.size()
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for side in [-1.0, 1.0]:
		inner.clear()
		outer.clear()
		for i in count:
			var o := float(i) / count * track.length
			var wobble := 8.0 * sin(TAU * i / count * 13.0 + side) + 4.0 * sin(TAU * i / count * 31.0)
			var reach := minf(track.edge_reach(o, side) - 3.0, track.half_width_at(o) + wobble)
			inner.append(track.centre[i])
			outer.append(track.centre[i] + track.normals[i] * side * reach)
		_alpha_band(track, inner, outer, Art.tex(surface), TRAIL_TINT, true, true)


static func is_strip_texture(tex: Texture2D) -> bool:
	var size := tex.get_size()
	return size.y > 0.0 and size.x > size.y * 1.5


static func draw_rim(track: Track, run: Dictionary, surface: String) -> void:
	var points: PackedVector2Array = run.points
	var foot := PackedVector2Array()
	var crest := PackedVector2Array()
	var far := PackedVector2Array()
	var closed: bool = run.closed
	var n := points.size()
	var tex := Art.tex(surface)
	var strip := is_strip_texture(tex)
	var strip_reach := maxf(10.0, tex.get_size().y) - 2.0
	var inner_lip := PackedVector2Array()
	for i in n:
		var a := points[(i + n - 1) % n if closed else maxi(i - 1, 0)]
		var b := points[(i + 1) % n if closed else mini(i + 1, n - 1)]
		var tangent := a.direction_to(b)
		var outward := Vector2(-tangent.y, tangent.x) * float(run.side)
		var p := points[i]
		var broad := 34.0 + sin(p.x / 83.0 + p.y / 61.0) * 12.0 + sin(p.y / 33.0 - p.x / 47.0) * 6.0
		foot.append(p - outward * 6.0)
		if strip:
			inner_lip.append(p - outward * 2.0)
			crest.append(p + outward * strip_reach)
		else:
			crest.append(p + outward * 7.0)
		far.append(p + outward * broad)
	var lip := Color("f6ede0") if track.data.get("theme", "") == "heaven" else Color("635847")
	if strip:
		_color_band(track, points, foot, Color(lip, 0.55), closed)
		_color_band(track, crest, far, Color(lip, 0.22), closed)
		_strip_band(track, inner_lip, crest, tex, Color.WHITE, closed)
		return
	_alpha_band(track, points, foot, tex, lip, closed)
	track.add_child(track._textured_strip(points, crest, tex, closed))
	_alpha_band(track, crest, far, tex, Color.WHITE, closed)


## The same jump trigger sits on the end of a board in the kitchen and on
## stacked blocks in the toy box. Leave the other half of the lane usable.
static func add_table_ramp(track: Track, ramp: Sprite2D, o: float, lanes: Vector2) -> void:
	var tiny: bool = track.data.get("theme", "") == "tiny"
	var deck := Sprite2D.new()
	deck.texture = Art.tex("board" if tiny else "toybricks")
	var centre := (lanes.y + lanes.x) * 0.5
	var approach := o - 23.0
	deck.position = track.point_at(approach) + track.right_at(approach) * centre
	deck.rotation = ramp.rotation
	var tex_size := deck.texture.get_size()
	deck.scale = Vector2((lanes.y - lanes.x + 6.0) / tex_size.x, 54.0 / tex_size.y)
	track.add_child(deck)


static func draw_branch(track: Track, route: AlternateRoute) -> void:
	var n := Vector2(-route.direction.y, route.direction.x)
	var skin := Art.tex(route.surface)
	for side in [-1.0, 1.0]:
		var across: Vector2 = n * side * (route.half_width + AlternateRoute.SHOULDER)
		var mid := PackedVector2Array([route.start, route.end])
		var edge := PackedVector2Array([route.start + across, route.end + across])
		_alpha_band(track, mid, edge, skin, TRAIL_TINT, false)


## Colour and UVs are explicit so the grain follows the world and the edges
## fade at the same rate at every camera zoom.
static func _alpha_band(track: Track, inner: PackedVector2Array, outer: PackedVector2Array,
		tex: Texture2D, tint: Color, closed: bool, cut_jumps := false) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var clear := Color(tint, 0.0)
	var n := inner.size()
	var size := tex.get_size()
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		if cut_jumps and not track.drop_jumps.is_empty():
			var from := float(i) * track.length / n
			var to := float(i + 1) * track.length / n
			if track.drop_jumps.any(func(jump): return from < jump.to and to > jump.from):
				continue
		var a := inner[i]
		var b := outer[i]
		var c := inner[j]
		var d := outer[j]
		points.append_array([a, b, c, c, b, d])
		uvs.append_array([a / size, b / size, c / size, c / size, b / size, d / size])
		colors.append_array([tint, clear, tint, tint, clear, clear])
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var band := MeshInstance2D.new()
	band.mesh = mesh
	band.texture = tex
	band.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	track.add_child(band)


static func _strip_band(track: Track, inner: PackedVector2Array, outer: PackedVector2Array,
		tex: Texture2D, tint: Color, closed: bool) -> void:
	var n := inner.size()
	if n < 2:
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var tex_width := maxf(tex.get_size().x, 1.0)
	var dist := 0.0
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		var a := inner[i]
		var b := outer[i]
		var c := inner[j]
		var d := outer[j]
		var next_dist := dist + ((a + b) * 0.5).distance_to((c + d) * 0.5)
		var u0 := dist / tex_width
		var u1 := next_dist / tex_width
		points.append_array([a, b, c, c, b, d])
		uvs.append_array([
			Vector2(u0, 0.98), Vector2(u0, 0.02), Vector2(u1, 0.98),
			Vector2(u1, 0.98), Vector2(u0, 0.02), Vector2(u1, 0.02),
		])
		dist = next_dist
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var band := MeshInstance2D.new()
	band.mesh = mesh
	band.texture = tex
	band.modulate = tint
	band.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	track.add_child(band)


static func _color_band(track: Track, inner: PackedVector2Array, outer: PackedVector2Array,
		tint: Color, closed: bool) -> void:
	var n := inner.size()
	if n < 2:
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var clear := Color(tint, 0.0)
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		var a := inner[i]
		var b := outer[i]
		var c := inner[j]
		var d := outer[j]
		points.append_array([a, b, c, c, b, d])
		colors.append_array([tint, clear, tint, tint, clear, clear])
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var band := MeshInstance2D.new()
	band.mesh = mesh
	track.add_child(band)
