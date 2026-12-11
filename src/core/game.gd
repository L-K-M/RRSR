extends Node
## Season state: who plays, the field of drivers, the series and round, settings. Scenes read and change it.

const SAVE_PATH := "user://settings.cfg"
## Maximum local humans in one race: two keyboard layouts, joypads and one touch player.
const MAX_HUMANS := 8
const MAX_LAPS := 9
const MAX_CARS := MAX_HUMANS + 1
## The full name (the project name, used for files and folders, is the short "RRSR").
const TITLE := "RRSR: Radical Ramming Speed Racing"

enum QuickRules { CLASSIC, STOCK, MAYHEM, KNOCKOUT }
## Knockout is a contest between players: it needs at least two, and it has no computer cars.
const KNOCKOUT_MIN_PLAYERS := 2
## The COMPUTER DRIVERS option. EASY drivers keep to DRIVER_PACE of their top speed, except just before a gap or a
## jump, which they take flat out. Their cars are no slower, so they clear every jump a NORMAL driver clears:
## lowering their skill instead left the slowest car, once damaged, falling through Pretzel Flyover's drop jump
## every lap. HARD drivers get more skill (top speed, acceleration, and drifting from 0.9 up). Aggression
## (boost-pad lines, corner entry, how often they fire) scales at both ends. NORMAL keeps each series' own numbers,
## and the random draws are the same at every level.
enum DriverLevel { EASY, NORMAL, HARD }
const DRIVER_SKILL_SHIFT := [0.0, 0.0, 0.04]
const DRIVER_PACE := [0.85, 1.0, 1.0]
const DRIVER_AGGRESSION_SCALE := [0.7, 1.0, 1.15]

const STOCK_AMMO := {"rocket": 0, "mine": 0, "homing": 0, "oil": 0, "boost": 1}
const MAYHEM_AMMO := {"rocket": 8, "mine": 5, "homing": 2, "oil": 2, "boost": 2}

## The settings a fresh install starts with; the test runner resets to these so a player's saved file
## cannot change what a test builds.
const DEFAULT_SETTINGS := {"laps": 4, "rumble": true, "cars": 8, "sfx": 1.0, "music": 0.7, "touch_gas": true, "fullscreen": false, "effects": true, "minimap": true, "drivers": DriverLevel.NORMAL}
var settings := DEFAULT_SETTINGS.duplicate()
var humans: Array[Driver] = []      ## joined players, slot order
var field: Array[Driver] = []       ## everyone in the season (humans + computer)
var series := 0
var round_index := 0
var quick := false                  ## single race, no season
var quick_track := "greenfield"
var quick_rules := QuickRules.CLASSIC
var last_order: Array[Driver] = []  ## finishing order of the last race
var last_track := ""
var autopilot := false              ## tests and demos: computer drives the human cars
var season_id := 0                  ## counts started seasons and quick races (keys per-race caches)
var new_unlocks: Array[Dictionary] = []  ## cars won in the last race: {driver, id, why}
var settings_path := SAVE_PATH      ## where save_settings() writes by default; tests point it elsewhere
var new_records: Array[Dictionary] = []  ## lap records set by humans in the last race: {driver, time, previous}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().title = TITLE
	_load_settings()
	# The fullscreen choice survives restarts; phones stay in their own mode.
	if settings.fullscreen and not OS.has_feature("mobile") and not OS.has_feature("web"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	Garage.load_file()
	Records.load_file()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	if connected:
		rebind_joypad("joy:%d" % id, Input.get_connected_joypads())


## A controller connected with an id no player uses (a pad that came back with a new id, or a spare one):
## give it to the first player whose controller is gone, so a race, the shop or the press room never waits
## for a device that cannot come back.
func rebind_joypad(device: String, connected: Array) -> bool:
	if humans.any(func(h): return h.device == device):
		return false
	for h in humans:
		if h.device.begins_with("joy:") and not (int(h.device.substr(4)) in connected):
			h.device = device
			return true
	return false


## F11 anywhere, or Ctrl+Cmd+F as in other Mac apps, switches fullscreen and remembers it. Not Alt+Enter: ENTER is
## the arrow keys' accept, and menus read the keys directly, so the same press would also pick a menu row.
func _unhandled_input(event: InputEvent) -> void:
	if is_fullscreen_shortcut(event) and not OS.has_feature("mobile") and not OS.has_feature("web"):
		set_fullscreen(DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


static func is_fullscreen_shortcut(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	return key.keycode == KEY_F11 or (key.keycode == KEY_F and key.ctrl_pressed and key.meta_pressed)


## Switches the window to fullscreen or back and saves the choice.
func set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	settings.fullscreen = on
	save_settings()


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
	if humans.size() >= MAX_HUMANS:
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
	for i in MAX_HUMANS:
		if not humans.any(func(h): return h.slot == i):
			return i
	return 0


func start_season(series_index: int) -> void:
	quick = false
	quick_rules = QuickRules.CLASSIC
	series = series_index
	round_index = 0
	_make_field()


func start_quick(track_id: String, rules := QuickRules.CLASSIC) -> void:
	quick = true
	quick_track = track_id
	quick_rules = rules
	series = 0
	round_index = 0
	_make_field()


func _make_field() -> void:
	season_id += 1
	last_order = []
	field.clear()
	for h in humans:
		h.money = Catalog.START_MONEY
		h.points = 0
		h.places = []
		h.licence = 3
		h.licence_bought = false
		h.out = false
		h.last_pos = 0
		h.last_hits = 0
		h.last_wrecks = 0
		h.best_lap = 0.0
		h.model = Catalog.DEFAULT_CAR   # the car screen picks the real one
		h.parts = {"engine": 0, "turbo": 0, "tyres": 0, "armour": 0}
		h.ram = false
		h.ammo = Catalog.START_AMMO.duplicate()
		h.damage = 0.0
		field.append(h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + series * 77 + humans.size()
	var names: Array = Catalog.AI_NAMES.duplicate()
	var total := field_size()
	var skill: float = Catalog.SERIES[series].skill
	var level: int = settings.drivers
	var shift: float = DRIVER_SKILL_SHIFT[level]
	var i := 0
	while field.size() < total:
		var d := Driver.new()
		d.name = names[(i * 5 + series * 3) % names.size()]
		d.color = Catalog.AI_COLORS[i % Catalog.AI_COLORS.size()]
		d.skill = clampf(skill + rng.randf_range(-0.05, 0.03) + shift, 0.75, 1.02 + shift)
		d.aggression = minf(rng.randf_range(0.3, 1.0) * DRIVER_AGGRESSION_SCALE[level], 1.0)
		d.lane = rng.randf_range(-0.35, 0.35)
		d.pace = DRIVER_PACE[level]
		d.ammo = {"rocket": 6, "mine": 4, "homing": 1 if series > 0 else 0, "oil": 1, "boost": 1}
		d.model = _ai_car(rng, field)
		field.append(d)
		i += 1
	if quick and quick_rules in [QuickRules.STOCK, QuickRules.MAYHEM]:
		var mayhem := quick_rules == QuickRules.MAYHEM
		var stock := MAYHEM_AMMO if mayhem else STOCK_AMMO
		for d in field:
			d.ram = mayhem
			d.ammo = stock.duplicate()


## Cars on the grid: the players and enough computer drivers to make up the field size in the options, at
## least one. A Knockout race is the players alone.
func field_size() -> int:
	if quick and quick_rules == QuickRules.KNOCKOUT:
		return humans.size()
	return maxi(int(settings.cars), humans.size() + 1)


## A car for a computer driver from the series' classes, different from the cars already in the field when
## there are enough to go round. Computer drivers race locked cars too: beat one and it may become yours.
func _ai_car(rng: RandomNumberGenerator, taken: Array) -> String:
	var classes: Array = Catalog.SERIES[series].ai
	var cls: String = classes[rng.randi() % classes.size()]
	var pool := Cars.of_classes([cls])
	var free := pool.filter(func(id): return not taken.any(func(d): return d.model == id))
	var list: Array = free if not free.is_empty() else pool
	return list[rng.randi() % list.size()]


## Quick race: once the players have picked their cars, match the computer drivers (series difficulty and
## car classes) to the best car among them.
func fit_quick_field() -> void:
	if not quick:
		return
	var best := 0
	for h in humans:
		best = maxi(best, Cars.CLASS_ORDER.find(Cars.get_car(h.model).class))
	var picks := {}
	for h in humans:
		picks[h] = h.model
	series = 0 if best <= 1 else (1 if best == 2 else (2 if best == 3 else 3))
	_make_field()
	for h in humans:
		h.model = picks[h]


func track_id() -> String:
	if quick:
		return quick_track
	var list: Array = Catalog.SERIES[series].tracks
	return list[round_index % list.size()]


func series_length() -> int:
	return 1 if quick else Catalog.SERIES[series].tracks.size()


## Grid order: first race shuffled (seeded), later ones in reverse cup order (standings()), leader at the back.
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
		order.sort_custom(func(a, b): return _ranks_above(b, a))
	return order


## The race reports its finishing order; prizes, points and qualifying follow.
func finish_race(order: Array[Driver]) -> void:
	last_order = order
	last_track = track_id()
	new_unlocks = []
	var mult: float = Catalog.SERIES[series].prize
	var fastest := fastest_lap(order)
	var hitter := most_hits(order)
	for i in order.size():
		var d := order[i]
		d.last_pos = i + 1
		d.last_prize = int(Catalog.PRIZES[mini(i, Catalog.PRIZES.size() - 1)] * mult)
		d.last_bonus = 0
		if d == fastest:
			d.last_bonus += int(Catalog.FASTEST_LAP_BONUS * mult)
		if d == hitter:
			d.last_bonus += int(Catalog.MOST_HITS_BONUS * mult)
		d.money += d.last_prize + d.last_bonus
		d.points += Catalog.POINTS[mini(i, Catalog.POINTS.size() - 1)]
		if not d.human:
			# Computer drivers repair and restock for free.
			d.damage = 0.0
			d.ammo.rocket = maxi(d.ammo.rocket, 5)
			d.ammo.mine = maxi(d.ammo.mine, 3)
	for d in field:
		d.places.append(order.find(d) + 1)
	if not quick:
		_award_cars(order)


## Season races win cars for the garage: one for each player on the podium (a locked car that a computer
## driver they beat was racing, if any), and a prize car from the class above the series for the champion.
func _award_cars(order: Array[Driver]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([season_id, series, round_index])
	for i in mini(3, order.size()):
		var d := order[i]
		if not d.human:
			continue
		var beaten: Array = []
		for j in range(i + 1, order.size()):
			var o := order[j]
			if not o.human and not Garage.is_unlocked(o.model) and not (o.model in beaten):
				beaten.append(o.model)
		var why := "BEATEN ON THE TRACK"
		var pool: Array = beaten
		if pool.is_empty():
			why = "%s PLACE" % UI.ordinal(i + 1)
			pool = _locked_in(Catalog.SERIES[series].ai + [Catalog.SERIES[series].start])
		_give_car(d, pool, rng, why)
	if round_index + 1 >= series_length():
		var champ: Driver = standings()[0]
		if champ.human:
			_give_car(champ, _locked_in([Catalog.SERIES[series].prize_car]), rng, "%s CHAMPION" % Catalog.SERIES[series].name)


func _locked_in(classes: Array) -> Array:
	return Cars.of_classes(classes).filter(func(id): return not Garage.is_unlocked(id))


func _give_car(d: Driver, pool: Array, rng: RandomNumberGenerator, why: String) -> void:
	if pool.is_empty():
		# Everything in those classes is collected: any locked car, lowest class first.
		pool = Cars.sorted(Garage.locked()).slice(0, 4)
	if pool.is_empty():
		return
	var id: String = pool[rng.randi() % pool.size()]
	if Garage.unlock(id):
		new_unlocks.append({"driver": d, "id": id, "why": why})


## The driver with the best lap of the race (null if nobody completed a lap).
static func fastest_lap(order: Array[Driver]) -> Driver:
	var best: Driver = null
	for d in order:
		if d.best_lap > 0.0 and (best == null or d.best_lap < best.best_lap):
			best = d
	return best


## The driver who wrecked the most rivals (null if nobody wrecked anyone, or on a tie for the most).
static func most_hits(order: Array[Driver]) -> Driver:
	var best: Driver = null
	var tie := false
	for d in order:
		if d.last_hits <= 0:
			continue
		if best == null or d.last_hits > best.last_hits:
			best = d
			tie = false
		elif d.last_hits == best.last_hits:
			tie = true
	return null if tie else best


func next_round() -> bool:
	## Returns false when the season is over.
	round_index += 1
	return not quick and round_index < series_length() and humans.any(func(h): return not h.out)


## After a race: is the season over? It goes on while a human is still in, or while one who is out can buy
## their licence back in the shop.
func season_over() -> bool:
	if quick or round_index + 1 >= series_length():
		return true
	return not humans.any(func(h): return not h.out or can_buy_licence(h))


func can_buy_licence(d: Driver) -> bool:
	return d.out and not d.licence_bought and d.money >= Catalog.LICENCE_PRICE


## The cup table, in the same order on every screen and for the title: see _ranks_above().
func standings() -> Array[Driver]:
	var s: Array[Driver] = field.duplicate()
	s.sort_custom(_ranks_above)
	return s


## Whether `a` is ahead of `b` in the cup: more points; on equal points more wins, then more second places and so
## on (countback); then the better place in the latest race both drove; then the earlier entry in the field.
## No two drivers compare equal, so sorting cannot shuffle a tie between screens.
func _ranks_above(a: Driver, b: Driver) -> bool:
	if a.points != b.points:
		return a.points > b.points
	for place in range(1, field.size() + 1):
		var count_a := a.places.count(place)
		var count_b := b.places.count(place)
		if count_a != count_b:
			return count_a > count_b
	var na := a.places.size()
	var nb := b.places.size()
	for k in mini(na, nb):
		var pa := a.places[na - 1 - k]
		var pb := b.places[nb - 1 - k]
		if pa > 0 and pb > 0 and pa != pb:
			return pa < pb
	return field.find(a) < field.find(b)


func goto(scene: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://src/%s.tscn" % scene)


func save_settings(path := "") -> void:
	if path == "":
		path = settings_path
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	cfg.save(path)


func _load_settings(path := SAVE_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for k in settings:
		var v = cfg.get_value("settings", k, settings[k])
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
			match k:
				"laps": settings[k] = int(clampf(v, 1, MAX_LAPS))
				"cars": settings[k] = int(clampf(v, 2, MAX_CARS))
				"sfx", "music": settings[k] = clampf(v, 0.0, 1.0)
				"drivers": settings[k] = int(clampf(v, 0, DriverLevel.size() - 1))
		elif typeof(v) == TYPE_BOOL and typeof(settings[k]) == TYPE_BOOL:
			settings[k] = v
