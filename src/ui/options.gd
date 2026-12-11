extends Screen
## Options: laps, field size, how good the computer drivers are, sound volumes, rumble, touch auto-gas,
## fullscreen. Saved to user://settings.cfg.

var sel := 0

## Row ids in the order they are listed; the fullscreen row exists only on desktop.
const IDS := ["laps", "cars", "drivers", "sfx", "music", "rumble", "touch_gas", "effects", "minimap"]
const DRIVER_LEVELS := ["EASY", "NORMAL", "HARD"]   ## Game.DriverLevel
const IDS_DESKTOP := IDS + ["fullscreen"]
const VOLUME_STEPS := 10   ## slider steps for sfx and music, 0 … 10


func _ids() -> Array:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return IDS + ["back"]
	return IDS_DESKTOP + ["back"]


func _is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


func _items() -> Array:
	var s := Game.settings
	var labels := [
		"LAPS: %d" % s.laps,
		"CARS IN A RACE: %d" % s.cars,
		"COMPUTER DRIVERS: %s" % DRIVER_LEVELS[s.drivers],
		"SOUND EFFECTS: %d%%" % roundi(float(s.sfx) * 100.0),
		"MUSIC: %d%%" % roundi(float(s.music) * 100.0),
		"RUMBLE: %s" % ("ON" if s.rumble else "OFF"),
		"TOUCH AUTO GAS: %s" % ("ON" if s.touch_gas else "OFF"),
		"VISUAL EFFECTS: %s" % ("ON" if s.effects else "OFF"),
		"MINIMAP: %s" % ("ON" if s.minimap else "OFF"),
	]
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		labels.append("FULLSCREEN: %s" % ("ON" if _is_fullscreen() else "OFF"))
	labels.append("BACK")
	return labels


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	var items := _items()
	var ids := _ids()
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
	if r[1] == "back" or (ids[sel] == "back" and (tap >= 0 or r[1] == "accept")):
		Game.save_settings()
		Game.goto("ui/title")
		return
	if dir == 0 or ids[sel] == "back":
		return
	var s := Game.settings
	# Values wrap around, so a tap (which can only step forward) reaches every value.
	match ids[sel]:
		"laps": s.laps = wrapi(int(s.laps) + dir, 1, Game.MAX_LAPS + 1)
		# wrapi's upper bound is exclusive: eight humans plus one computer means a 9-car option.
		"cars": s.cars = wrapi(int(s.cars) + dir, 2, Game.MAX_CARS + 1)
		"drivers": s.drivers = wrapi(int(s.drivers) + dir, 0, DRIVER_LEVELS.size())
		"sfx":
			_adjust_volume("sfx", dir)
			Sfx.play("beep", -8.0)   # preview the new level, including after confirm
		"music": _adjust_volume("music", dir)
		"rumble": s.rumble = not s.rumble
		"touch_gas": s.touch_gas = not s.touch_gas
		"effects": s.effects = not s.effects
		"minimap": s.minimap = not s.minimap
		"fullscreen":
			var fs := not _is_fullscreen()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
			s.fullscreen = fs


func _adjust_volume(key: String, dir: int) -> void:
	var step := roundi(float(Game.settings[key]) * VOLUME_STEPS)
	Game.settings[key] = float(wrapi(step + dir, 0, VOLUME_STEPS + 1)) / VOLUME_STEPS
	Sfx.apply_volumes()


func _draw_screen(size: Vector2) -> void:
	title("OPTIONS")
	_rows = menu(_items(), sel, 70.0, 260.0)
	centre("LEFT / RIGHT CHANGES A SETTING", size.y - 24, UI.DIM)
