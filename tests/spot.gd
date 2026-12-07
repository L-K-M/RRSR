extends Node
## Screenshots of the track itself, for reviewing its art: the camera on one spot of a track, no cars.
## godot --fixed-fps 60 res://tests/spot.tscn -- <track> <out.png> <spot> [zoom]
## <spot> is a share of the lap (0.42), or from:N / to:N for where stretch N of the track file begins or ends.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var t := Track.new()
	add_child(t)
	t.build(Track.load_file(a[0]))
	var spot: String = a[2] if a.size() > 2 else "0"
	var o := float(spot) * t.length
	if spot.begins_with("from:") or spot.begins_with("to:"):
		var s: Dictionary = t.sections[int(spot.get_slice(":", 1))]
		o = s.from if spot.begins_with("from:") else s.to
	var cam := Camera2D.new()
	cam.position = t.point_at(o)
	cam.zoom = Vector2.ONE * (float(a[3]) if a.size() > 3 else 1.0)
	add_child(cam)
	cam.make_current()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	print("saved ", a[1])
	get_tree().quit()
