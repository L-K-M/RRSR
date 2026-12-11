extends Node
## Screenshots of the track itself, for reviewing its art: the camera on one spot of a track, no cars.
## godot --fixed-fps 60 res://tests/spot.tscn -- <track> <out.png> <spot> [zoom]
## <spot> is a share of the lap (0.42), from:N / to:N for where stretch N of the track file begins or ends, or
## all for the whole track (the zoom then fits it in).


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var t := Track.new()
	t.build(Track.load_file(a[0]))
	var spot: String = a[2] if a.size() > 2 else "0"
	var o := float(spot) * t.length
	if spot.begins_with("from:") or spot.begins_with("to:"):
		var s: Dictionary = t.sections[int(spot.get_slice(":", 1))]
		o = s.from if spot.begins_with("from:") else s.to
	var cam := Camera2D.new()
	cam.position = t.road_relief.project(t.point_at(o))
	cam.zoom = Vector2.ONE * (float(a[3]) if a.size() > 3 else 1.0)
	if spot == "all":
		var screen := get_viewport().get_visible_rect().size
		var whole := t.bounds.grow(120.0)
		cam.position = whole.get_center()
		cam.zoom = Vector2.ONE * minf(screen.x / whole.size.x, screen.y / whole.size.y)
	var view := RoadReliefView.new()
	add_child(view)
	view.setup(t.road_relief, cam.zoom.y)
	view.source.add_child(t)
	add_child(cam)
	cam.make_current()
	# Scenery at a height leans away from the middle of the view, as in a race.
	t.update_prop_depth(t.road_relief.unproject(cam.position))
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	print("saved ", a[1])
	get_tree().quit()
