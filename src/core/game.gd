extends Node
## Season state: who plays, the field of drivers, the series and round, settings. Scenes read and change it.

const SAVE_PATH := "user://settings.cfg"
## The full name (the project name, used for files and folders, is the short "RRSR").
const TITLE := "RRSR: Radical Ramming Speed Racing"

var settings := {"laps": 4, "rumble": true, "cars": 8, "sfx": 1.0, "music": 0.7, "touch_gas": true}
var humans: Array[Driver] = []      ## joined players, slot order
var field: Array[Driver] = []       ## everyone in the season (humans + computer)
var series := 0
var round_index := 0
var quick := false                  ## single race, no season
var quick_track := "greenfield"
var last_order: Array[Driver] = []  ## finishing order of the last race
var last_track := ""
var autopilot := false              ## tests and demos: computer drives the human cars


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().title = TITLE
	_load_settings()


func _notification(what: int) -> void:
	# Android Back gesture / button: acts as "back" in menus and pause in a race, never quits.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Devices.inject("touch", "back")
		Devices.inject("touch", "pause")
		for h in humans:
			if h.device != "touch":
				Devices.inject(h.device, "pause")
				break


func join(device: String) -> Driver:
	for h in humans:
		if h.device == device:
			return null
	if humans.size() >= 4:
		return null
	var d := Driver.new()
	d.human = true
	d.device = device
	d.slot = _free_slot()
	d.name = "PLAYER %d" % (d.slot + 1)
	d.color = Catalog.PLAYER_COLORS[d.slot]
	humans.append(d)
	humans.sort_custom(func(a, b): return a.slot < b.slot)
	return d


func leave(device: String) -> void:
	humans = humans.filter(func(h): return h.device != device)


func _free_slot() -> int:
	for i in 4:
		if not humans.any(func(h): return h.slot == i):
			return i
	return 0


func start_season(series_index: int) -> void:
	quick = false
	series = series_index
	round_index = 0
	_make_field()


func start_quick(track_id: String) -> void:
	quick = true
	quick_track = track_id
	series = 0
	round_index = 0
	_make_field()


func _make_field() -> void:
	field.clear()
	for h in humans:
		h.money = Catalog.START_MONEY
		h.points = 0
		h.licence = 3
		h.out = false
		h.chassis = "hatch"
		h.parts = {"engine": 0, "turbo": 0, "tyres": 0, "armour": 0}
		h.ram = false
		h.ammo = Catalog.START_AMMO.duplicate()
		h.damage = 0.0
		field.append(h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + series * 77 + humans.size()
	var names: Array = Catalog.AI_NAMES.duplicate()
	var total := maxi(int(settings.cars), humans.size() + 1)
	var skill: float = Catalog.SERIES[series].skill
	var i := 0
	while field.size() < total:
		var d := Driver.new()
		d.name = names[(i * 5 + series * 3) % names.size()]
		d.color = Catalog.AI_COLORS[i % Catalog.AI_COLORS.size()]
		d.skill = clampf(skill + rng.randf_range(-0.05, 0.03), 0.75, 1.02)
		d.aggression = rng.randf_range(0.3, 1.0)
		d.lane = rng.randf_range(-0.35, 0.35)
		d.ammo = {"rocket": 6, "mine": 4, "homing": 1 if series > 0 else 0, "oil": 1, "boost": 1}
		if series >= 1:
			d.chassis = "coupe"
		if series >= 2:
			d.chassis = "gt" if i % 2 == 0 else "coupe"
		field.append(d)
		i += 1


func track_id() -> String:
	if quick:
		return quick_track
	var list: Array = Catalog.SERIES[series].tracks
	return list[round_index % list.size()]


func series_length() -> int:
	return 1 if quick else Catalog.SERIES[series].tracks.size()


## Grid order: first race shuffled (seeded), later ones by points, leader at the back.
func grid_order() -> Array[Driver]:
	var order: Array[Driver] = field.filter(func(d): return not d.out)
	if round_index == 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = 42 + series
		for k in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var t := order[k]
			order[k] = order[j]
			order[j] = t
	else:
		order.sort_custom(func(a, b): return a.points < b.points)
	return order


## The race reports its finishing order; prizes, points and qualifying follow.
func finish_race(order: Array[Driver]) -> void:
	last_order = order
	last_track = track_id()
	var mult: float = Catalog.SERIES[series].prize
	var qualify := ceili(order.size() / 2.0)
	for i in order.size():
		var d := order[i]
		d.last_pos = i + 1
		d.last_prize = int(Catalog.PRIZES[mini(i, Catalog.PRIZES.size() - 1)] * mult)
		d.money += d.last_prize
		d.points += Catalog.POINTS[mini(i, Catalog.POINTS.size() - 1)]
		if d.human and not quick and i >= qualify:
			d.licence -= 1
			if d.licence <= 0:
				d.out = true
		if not d.human:
			# Computer drivers repair and restock for free.
			d.damage = 0.0
			d.ammo.rocket = maxi(d.ammo.rocket, 5)
			d.ammo.mine = maxi(d.ammo.mine, 3)


func qualify_count() -> int:
	return ceili(field.filter(func(d): return not d.out).size() / 2.0)


func next_round() -> bool:
	## Returns false when the season is over.
	round_index += 1
	return not quick and round_index < series_length() and humans.any(func(h): return not h.out)


func standings() -> Array[Driver]:
	var s: Array[Driver] = field.duplicate()
	s.sort_custom(func(a, b): return a.points > b.points)
	return s


func goto(scene: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://src/%s.tscn" % scene)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	cfg.save(SAVE_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for k in settings:
		settings[k] = cfg.get_value("settings", k, settings[k])
