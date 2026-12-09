extends Screen
## Race, sound and display settings. Saved to user://settings.cfg.

const VOLUME_STEPS := 10

var sel := 0


func _items() -> Array:
	var s := Game.settings
	var items := [
		"LAPS: %d" % s.laps,
		"CARS IN A RACE: %d" % s.cars,
		"RUMBLE: %s" % ("ON" if s.rumble else "OFF"),
		"TOUCH AUTO GAS: %s" % ("ON" if s.touch_gas else "OFF"),
		"MUSIC: %d%%" % roundi(float(s.music) * 100.0),
		"SOUND EFFECTS: %d%%" % roundi(float(s.sfx) * 100.0),
	]
	if not OS.has_feature("mobile"):
		items.append("FULLSCREEN: %s" % ("ON" if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else "OFF"))
	items.append("BACK")
	return items


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var items := _items()
	var r := nav(items.size(), sel)
	sel = r[0]
	var tap := take_tap()
	if tap >= 0:
		sel = tap
		r[1] = "accept"
	var dir := 0
	if Devices.any_just_pressed("right") != "":
		dir = 1
	elif Devices.any_just_pressed("left") != "":
		dir = -1
	elif r[1] == "accept":
		dir = 1
	if r[1] == "back" or (r[1] == "accept" and sel == items.size() - 1):
		Game.save_settings()
		Game.goto("ui/title")
		return
	if dir == 0:
		return
	var s := Game.settings
	# Values wrap around, so a tap (which can only step forward) reaches every value.
	match sel:
		0: s.laps = wrapi(int(s.laps) + dir, 1, 10)
		# wrapi's upper bound is exclusive: eight humans plus one computer means a 9-car option.
		1: s.cars = wrapi(int(s.cars) + dir, 2, Game.MAX_HUMANS + 2)
		2: s.rumble = not s.rumble
		3: s.touch_gas = not s.touch_gas
		4: _adjust_volume("music", dir)
		5: _adjust_volume("sfx", dir)
		6:
			if not OS.has_feature("mobile"):
				var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _adjust_volume(key: String, dir: int) -> void:
	var step := roundi(clampf(float(Game.settings[key]), 0.0, 1.0) * VOLUME_STEPS)
	Game.settings[key] = float(wrapi(step + dir, 0, VOLUME_STEPS + 1)) / VOLUME_STEPS
	Sfx.apply_volumes()


func _draw_screen(size: Vector2) -> void:
	title("OPTIONS")
	_rows = menu(_items(), sel, 80.0, 260.0)
	centre("LEFT / RIGHT CHANGES A SETTING", size.y - 24, UI.DIM)
