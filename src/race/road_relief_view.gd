class_name RoadReliefView
extends MeshInstance2D
## Draw the race into a texture, then lay that texture over the course hills.
## One mesh carries the road, paint, vehicles, shadows and effects together. The
## wider field of the source viewport supplies the ground visible behind a crest.

const STEP := 16.0

var source := SubViewport.new()
var _min_shift := 0.0
var _max_shift := 0.0
var _top_pad := 0
var _maximum_zoom := RaceCamera.NEAR
var _material := ShaderMaterial.new()


func _init(relief: RoadRelief, maximum_zoom := RaceCamera.NEAR) -> void:
	_maximum_zoom = maximum_zoom
	mesh = _surface(relief)
	_material.shader = preload("res://src/race/road_relief_view.gdshader")
	material = _material
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	source.disable_3d = true
	source.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	source.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(source)


func _ready() -> void:
	texture = source.get_texture()
	_resize()
	get_viewport().size_changed.connect(_resize)
	RenderingServer.frame_pre_draw.connect(_sync_camera)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_sync_camera)
	get_viewport().size_changed.disconnect(_resize)
	request_ready()


func _resize() -> void:
	# Reserve the largest displacement at racing zoom so acceleration and camera
	# shake do not reallocate the render target each frame.
	_top_pad = ceili(_max_shift * _maximum_zoom) + 2
	var bottom_pad := ceili(-_min_shift * _maximum_zoom) + 2
	source.size = Vector2i(get_viewport_rect().size.ceil()) + Vector2i(0, _top_pad + bottom_pad)
	_sync_camera()
	# A new size clears the render target: draw it once more, also while the game is paused.
	if get_tree().paused:
		source.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync_camera() -> void:
	var xf := get_viewport().canvas_transform
	xf.origin.y += _top_pad
	source.canvas_transform = xf
	var pixels := Vector2(source.size)
	_material.set_shader_parameter("world_to_uv", Vector4(
		xf.x.x / pixels.x, xf.y.y / pixels.y, xf.origin.x / pixels.x, xf.origin.y / pixels.y))
	# Nothing in the world moves while the game is paused, so keep the frame that is already drawn instead of
	# rendering the whole course again behind the pause menu. The camera and everything in the world resume
	# with the game, and the first frame after it is drawn afresh.
	if get_tree().paused:
		if source.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			source.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif source.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		source.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _surface(relief: RoadRelief) -> ArrayMesh:
	var area := relief.bounds
	var cells := Vector2i((area.size / STEP).ceil())
	# The outermost row/column stretches across the distant flat landscape.
	var size := cells + Vector2i(3, 3)
	var vertices := PackedVector2Array()
	var ground := PackedVector2Array()
	var shades := PackedColorArray()
	var indices := PackedInt32Array()
	var sun := TerrainRelief.SUN.normalized()
	for y in size.y:
		for x in size.x:
			var p := area.position + Vector2(x - 1, y - 1) * STEP
			if x == 0 or x == size.x - 1:
				p.x += -32768.0 if x == 0 else 32768.0
			if y == 0 or y == size.y - 1:
				p.y += -32768.0 if y == 0 else 32768.0
			var projected := relief.project(p)
			_min_shift = minf(_min_shift, projected.y - p.y)
			_max_shift = maxf(_max_shift, projected.y - p.y)
			vertices.append(projected)
			ground.append(p)
			var g := relief.gradient_at(p)
			var normal := Vector3(-g.x, -g.y, 1.0).normalized()
			var shade := clampf(TerrainRelief.FLAT_SHADE + 0.46 * (normal.dot(sun) - sun.z), 0.25, 0.75)
			shades.append(Color(shade, shade, shade))
			if x + 1 < size.x and y + 1 < size.y:
				var i := y * size.x + x
				indices.append_array([i, i + 1, i + size.x, i + 1, i + size.x + 1, i + size.x])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = ground
	arrays[Mesh.ARRAY_COLOR] = shades
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface
