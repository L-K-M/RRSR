extends Node
## Render the showroom field at varied headings and grades. A separate canvas polygon
## per visible face used to cost thousands of draw calls here on the Compatibility renderer.
## godot --fixed-fps 60 res://tests/car_draw_calls.tscn

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The draw-call test needs a rendering display.")
		get_tree().quit(1)
		return

	var models := Cars.ids()
	var canvas := SubViewport.new()
	canvas.disable_3d = true
	canvas.transparent_bg = true
	canvas.size = Vector2i(640, 48 * ceili(models.size() / 16.0))
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(canvas)
	for i in models.size():
		var holder := Node2D.new()
		holder.position = Vector2(20 + (i % 16) * 40, 24 + floori(i / 16.0) * 48)
		holder.rotation = i * 0.53
		canvas.add_child(holder)
		var car := CarModel.new()
		car.setup(Cars.get_car(models[i]), Color("a84caf"))
		car.pose(holder.rotation, float(i % 8), Vector2(0.11, -0.04), Vector2(0.13, 0.24))
		holder.add_child(car)

	await RenderingServer.frame_post_draw
	var calls := canvas.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	# Shadow, solid batches and livery overlays. Allow for renderer differences.
	print("%d cars, %d canvas draw calls" % [models.size(), calls])
	var image := canvas.get_texture().get_image()
	for child in canvas.get_children():
		var holder := child as Node2D
		# The shadow is translucent. Look near the centre for the opaque body,
		# allowing for its lift and tilt.
		var centre := Vector2i(holder.position)
		var opaque := false
		for dy in range(-8, 5):
			if image.get_pixel(centre.x, centre.y + dy).a > 0.95:
				opaque = true
				break
		if not opaque:
			push_error("Missing car body: %s" % models[holder.get_index()])
			get_tree().quit(1)
			return
	get_tree().quit(0 if calls > 0 and calls <= models.size() * 8 else 1)
