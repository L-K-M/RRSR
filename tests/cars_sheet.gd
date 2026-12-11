extends Node
## Contact sheet of car bodies for review: each body's menu sprite beside its race model seen heading up, right, down
## and left, drawn by the game at its own pixel size and saved scaled up. It renders, so run it in a window:
## godot --path . res://tests/cars_sheet.tscn -- <out.png> [colour] [zoom] [body...]
## Without bodies it draws every body; colour is the driver's colour (default blue), zoom the race camera's.

const CELL := Vector2(56, 52)    ## one view, at zoom 1
const LABEL := 12.0              ## room for the name above each row
const SCALE := 3                 ## how much bigger the saved sheet is than the game's pixels


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/cars_sheet.png"
	var colour := Color(args[1]) if args.size() > 1 else Color("2f6fe0")
	var zoom := float(args[2]) if args.size() > 2 else 1.5
	var bodies: Array = args.slice(3) if args.size() > 3 else Cars.BODIES.keys()
	var cell := CELL * zoom + Vector2(0, LABEL)
	var view := SubViewport.new()
	view.size = Vector2i(int(cell.x * 5), int(cell.y * bodies.size()))
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(view)
	var ground := ColorRect.new()
	ground.color = Color("6b7d4a")
	ground.size = Vector2(view.size)
	view.add_child(ground)
	for i in bodies.size():
		var body: String = bodies[i]
		var id := _first_model(body)
		if id == "":
			push_error("no model with body " + body)
			continue
		var top := cell.y * i
		var label := Label.new()
		label.text = "%s  %s" % [body, Cars.get_car(id).name]
		label.position = Vector2(4, top - 2)
		label.add_theme_font_override("font", UI.font())
		label.add_theme_font_size_override("font_size", UI.S)
		view.add_child(label)
		var sprite := Sprite2D.new()
		sprite.texture = Art.painted_car(id, colour)
		sprite.position = Vector2(cell.x * 0.5, top + LABEL + (cell.y - LABEL) * 0.5)
		sprite.scale = Vector2(zoom, zoom)
		view.add_child(sprite)
		for k in 4:
			# As in a race: the camera squashes the ground, the car turns, its model turns back and projects itself.
			var camera := Node2D.new()
			camera.position = Vector2(cell.x * (k + 1.5), top + LABEL + (cell.y - LABEL) * 0.5)
			camera.scale = Vector2(zoom, zoom) * RaceProjection.GROUND_SCALE
			view.add_child(camera)
			var car := Node2D.new()
			var yaw := k * PI / 2.0
			car.rotation = yaw
			camera.add_child(car)
			var model := CarModel.new()
			model.setup(Cars.get_car(id), colour)
			model.pose(yaw, 0.0)
			car.add_child(model)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img.resize(img.get_width() * SCALE, img.get_height() * SCALE, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	print("CARS SHEET %s %d bodies" % [out, bodies.size()])
	get_tree().quit()


func _first_model(body: String) -> String:
	for id in Cars.ids():
		if Cars.get_car(id).body == body:
			return id
	return ""
