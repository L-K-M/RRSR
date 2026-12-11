extends Node

var prefix := "/tmp/flow"
var scene := ""
var st := 0.0
var done := {}
var count := {}
var releases: Array = []
var total := 0.0
var capture_failed := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Game.settings.laps = 1
	Game.autopilot = true
	# A fresh garage of its own: never the player's.
	DirAccess.remove_absolute("user://flow_garage.cfg")
	Garage.reset("user://flow_garage.cfg")
	DirAccess.remove_absolute("user://flow_records.cfg")
	Records.reset("user://flow_records.cfg")


func _process(dt: float) -> void:
	total += dt
	for r in releases.duplicate():
		r.frames -= 1
		if r.frames <= 0:
			_key(r.key, false)
			releases.erase(r)
	var cs := get_tree().current_scene
	if cs == null:
		return
	var name := cs.scene_file_path.get_file().get_basename()
	if name != scene:
		scene = name
		st = 0.0
		done = {}
		count[name] = count.get(name, 0) + 1
		print("[flow] %6.1fs %s #%d" % [total, name, count[name]])
	st += dt
	if total > 900.0:
		print("[flow] TIMEOUT in ", name)
		get_tree().quit(1)
	match name:
		"title":
			if count[name] == 1:
				# First visit: look at the garage, then come back and start a season.
				at(1.2, func(): shot("title"); tap(KEY_S))
				at(1.4, func(): tap(KEY_S))
				at(1.6, func(): tap(KEY_SPACE))
			else:
				at(1.0, func(): tap(KEY_SPACE))
		"garage":
			at(0.6, func(): tap(KEY_RIGHT))
			at(0.8, func(): tap(KEY_DOWN))
			at(1.0, func(): shot("garage"); tap(KEY_ESCAPE))
		"cars":
			at(0.6, func(): tap(KEY_D); tap(KEY_RIGHT))
			at(0.9, func(): shot("cars"); tap(KEY_SPACE); tap(KEY_ENTER))
		"join":
			if count[name] == 2:
				at(0.5, _check_lobby)
			else:
				at(0.5, func(): tap(KEY_SPACE); tap(KEY_ENTER))
			at(1.0, func(): shot("join"); tap(KEY_SPACE))
		"select":
			if count[name] == 1:
				at(0.6, func(): tap(KEY_ESCAPE))
			else:
				at(0.6, func(): shot("select"); tap(KEY_SPACE))
		"race":
			at(6.0, func(): shot("race%d_a" % count[name]))
			at(14.0, func(): shot("race%d_b" % count[name]))
		"results":
			at(1.3, func(): shot("results%d" % count[name]); tap(KEY_SPACE))
		"unlock":
			at(1.0, func(): shot("unlock%d" % count[name]); tap(KEY_SPACE))
			for k in 6:
				at(1.5 + k * 0.5, func(): tap(KEY_SPACE))
		"standings":
			at(1.0, func(): shot("standings%d" % count[name]); tap(KEY_SPACE))
		"press":
			at(0.8, func(): shot("press%d" % count[name]); tap(KEY_S); tap(KEY_DOWN))
			at(1.0, func(): tap(KEY_SPACE); tap(KEY_ENTER))
			at(1.9, func(): shot("press%d_answer" % count[name]); tap(KEY_SPACE); tap(KEY_ENTER))
		"shop":
			at(0.7, func(): tap(KEY_SPACE); tap(KEY_ENTER))
			at(0.9, func(): tap(KEY_S); tap(KEY_DOWN))
			at(1.1, func(): tap(KEY_SPACE); tap(KEY_ENTER))
			at(1.3, func(): shot("shop%d" % count[name]))
			at(1.5, func(): tap(KEY_TAB); tap(KEY_P))
		"podium":
			at(1.6, _finish)


func _check_lobby() -> void:
	var devices := Game.humans.map(func(h): return h.device)
	var slots := Game.humans.map(func(h): return h.slot)
	if devices != ["kb_a", "kb_b"] or slots != [0, 1]:
		push_error("Backing out of cup selection lost the joined players")
		get_tree().quit(1)


func at(time: float, f: Callable) -> void:
	if st >= time and not done.has(time):
		done[time] = true
		f.call()


func tap(key: Key) -> void:
	_key(key, true)
	releases.append({"key": key, "frames": 3})


func _key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)


func _finish() -> void:
	shot("podium")
	if not capture_failed:
		print("[flow] DONE")
	get_tree().quit(1 if capture_failed else 0)


func shot(tag: String) -> void:
	# An occluded window can keep its previous frame while the season advances.
	RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	var path := "%s_%s.png" % [prefix, tag]
	if img == null or img.is_empty():
		push_error("Empty viewport capturing %s" % path)
		capture_failed = true
		return
	var err := img.save_png(path)
	if err != OK:
		push_error("Could not save %s: %s" % [path, error_string(err)])
		capture_failed = true
