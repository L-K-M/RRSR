extends Node
## Headless regression tests for game rules (season, money, press room, input), one function per bug.
## godot --headless res://tests/unit.tscn   → prints "UNIT DONE failures=0", exit code 1 on any failure.

var failures := 0
var _name := ""


func _ready() -> void:
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_"):
			_name = n
			_reset()
			call(n)
	print("UNIT DONE failures=%d" % failures)
	_reset()
	get_tree().quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL %s: %s" % [_name, what])


func _reset() -> void:
	Game.humans.clear()
	Game.field.clear()
	Game.last_order = []
	Game.quick = false
	Game.autopilot = false


func _human(device: String) -> Driver:
	return Game.join(device)


# --- Season and money -----------------------------------------------------------

## A new season must not reuse the press-room interview cached for the same round of an earlier season
## (it held a Driver from the old season, who got the money).
func test_press_pick_is_per_season() -> void:
	var devices := ["kb_a", "kb_b", "joy:0", "joy:1"]
	var old := {}
	for n in range(1, 5):
		# Find a field size that gets an interview in round 1.
		_reset()
		Press._picked = {}
		for i in n:
			_human(devices[i])
		Game.start_season(0)
		Game.last_order = Game.grid_order()
		Game.finish_race(Game.last_order)
		old = Press.pick()
		if not old.is_empty():
			break
	check(not old.is_empty(), "no interview in any setup")
	var count := Game.humans.size()
	_reset()
	for i in count:
		_human(devices[i])
	Game.start_season(0)
	Game.last_order = Game.grid_order()
	Game.finish_race(Game.last_order)
	var d := Press.pick()
	check(d.is_empty() or d.player in Game.humans, "interview for a driver from an earlier season")


## Only players who drove in the race can be interviewed, not one knocked out in an earlier round.
func test_press_skips_players_who_did_not_race() -> void:
	var a := _human("kb_a")
	var b := _human("kb_b")
	Game.start_season(0)
	a.last_pos = 5      # stale result from an earlier round
	a.out = true
	var order := Game.grid_order()
	check(not (a in order), "an eliminated driver is on the grid")
	for r in 8:
		Game.round_index = r % 3
		Game.season_id += 1
		Game.finish_race(order)
		var d := Press.pick()
		check(d.is_empty() or d.player == b, "interviewed a player who did not race")


## A licence can be bought back once per season, and a lone player who is out can still reach the shop.
func test_licence_buy_back_once() -> void:
	var a := _human("kb_a")
	Game.start_season(0)
	a.out = true
	a.licence = 0
	a.money = Catalog.LICENCE_PRICE
	check(Game.can_buy_licence(a), "cannot buy a licence")
	check(not Game.season_over(), "season over although the player can buy a licence back")
	a.licence_bought = true
	check(not Game.can_buy_licence(a), "a second licence is for sale")
	check(Game.season_over(), "season goes on with every human out for good")
	Game.start_season(0)
	check(not a.licence_bought, "licence purchase carried into a new season")


func test_season_over_at_last_round() -> void:
	_human("kb_a")
	Game.start_season(0)
	Game.round_index = Game.series_length() - 1
	check(Game.season_over(), "season not over after the last round")
	Game.round_index = 0
	check(not Game.season_over(), "season over after round 1")


## Results pay bonuses for the fastest lap and the most wrecks caused (DESIGN.md "Results").
func test_bonuses() -> void:
	var a := _human("kb_a")
	Game.start_season(1)
	var order := Game.grid_order()
	for d in order:
		d.best_lap = 30.0
		d.last_hits = 0
	order[3].best_lap = 25.0
	order[5].last_hits = 2
	var money := {}
	for d in order:
		money[d] = d.money
	Game.finish_race(order)
	var mult: float = Catalog.SERIES[1].prize
	check(order[3].money - money[order[3]] == int(Catalog.PRIZES[3] * mult) + int(Catalog.FASTEST_LAP_BONUS * mult), "fastest lap bonus")
	check(order[5].money - money[order[5]] == int(Catalog.PRIZES[5] * mult) + int(Catalog.MOST_HITS_BONUS * mult), "most hits bonus")
	check(order[0].last_bonus == 0, "bonus for nothing")
	order[6].last_hits = 2
	check(Game.most_hits(order) == null, "most-hits bonus on a tie")
	check(a in order, "human not on the grid")


## Settings with the wrong type (hand-edited file) are ignored instead of breaking the options screen.
func test_settings_type_check() -> void:
	var keep := Game.settings.duplicate()
	var path := "user://unit_settings.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "laps", "four")
	cfg.set_value("settings", "cars", 6)
	cfg.set_value("settings", "sfx", 1)
	cfg.save(path)
	Game._load_settings(path)
	check(typeof(Game.settings.laps) == TYPE_INT and Game.settings.laps == keep.laps, "string laps accepted")
	check(Game.settings.cars == 6, "valid value ignored")
	check(typeof(Game.settings.sfx) == TYPE_FLOAT, "int volume not converted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings = keep


# --- Input --------------------------------------------------------------------

## A pad that comes back with a new id (or a spare pad) takes over for the player whose pad is gone.
func test_rebind_joypad() -> void:
	var a := _human("joy:0")
	var b := _human("joy:1")
	check(not Game.rebind_joypad("joy:1", [0, 1]), "rebound a pad that is in use")
	check(not Game.rebind_joypad("joy:2", [0, 1, 2]), "rebound with nobody missing a pad")
	check(Game.rebind_joypad("joy:2", [1, 2]), "no rebind for a lost pad")
	check(a.device == "joy:2" and b.device == "joy:1", "wrong player rebound")


# --- Race -----------------------------------------------------------------------

func _race(track_id: String) -> Race:
	Game.start_quick(track_id)
	var r := Race.new()
	r.headless = true
	add_child(r)
	r.setup(track_id, Game.grid_order(), 3)
	return r


func _drop(r: Race) -> void:
	r.queue_free()


## A laggard moved up behind the pack must not get a lap time for a lap it did not drive.
func test_catch_up_does_not_time_laps() -> void:
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	r.clock = 30.0
	var lead: Car = r.cars[0]
	var lag: Car = r.cars[1]
	lead.place_at(r.track.point_at(L * 0.995 + 46.0), 0.0)
	lead.race_distance = L * 1.995 + 46.0
	check(Race.catch_up_target(lag, [lead]) == lead, "no catch-up target ahead")
	check(lag.respawn_behind(lead, Race.CATCH_UP_GAP), "catch-up refused on open road")
	r._laps_and_places()
	check(lag.lap == 1, "skipped lap not counted (lap %d)" % lag.lap)
	lag.race_distance = L * 2.0 + 1.0
	r.clock += 0.2
	r._laps_and_places()
	check(lag.lap == 2, "lap not counted after catch-up")
	check(lag.best_lap == 0.0, "fake fastest lap %.2f after a catch-up" % lag.best_lap)
	lag.race_distance = L * 3.0 + 1.0
	r.clock += 25.0
	r._laps_and_places()
	check(is_equal_approx(lag.best_lap, 25.0), "a fully driven lap is not timed (%.2f)" % lag.best_lap)
	_drop(r)


## The catch-up never moves a car backwards (a kept car can be behind a dropped one).
func test_catch_up_never_backwards() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	a.race_distance = 1000.0
	b.race_distance = 1020.0
	check(Race.catch_up_target(a, [b]) == null, "target only 20 px ahead puts the car back")
	b.race_distance = 600.0
	check(Race.catch_up_target(a, [b]) == null, "target behind the car")
	_drop(r)


## The catch-up does not drop a car into the water gap.
func test_catch_up_avoids_gap() -> void:
	var r := _race("red_mesa")
	var g: Dictionary = r.track.gaps[0]
	var lead: Car = r.cars[0]
	var lag: Car = r.cars[1]
	var o: float = g.from + 20.0 + Race.CATCH_UP_GAP
	lead.place_at(r.track.point_at(o), r.track.heading_at(o))
	lead.race_distance = r.track.length + o
	var before := lag.global_position
	check(not lag.respawn_behind(lead, Race.CATCH_UP_GAP), "catch-up into the gap")
	check(lag.global_position == before, "car moved although the spot was refused")
	_drop(r)


## An oil slick over the water gap must not bridge it.
func test_oil_does_not_bridge_gap() -> void:
	var r := _race("red_mesa")
	var t := r.track
	var g: Dictionary = t.gaps[0]
	var o: float = (g.from + g.to) / 2.0
	var p := t.point_at(o)
	t.add_patch("oil", p, 15.0, 14.0)
	check(t.surface_at(p, o, t.lateral_of(p, o)) == "gap", "oil over the gap is drivable")
	_drop(r)


## A car in the air is off the car layer, so cars on the ground are not blocked by it.
func test_airborne_car_is_not_an_obstacle() -> void:
	var r := _race("greenfield")
	var c: Car = r.cars[0]
	c.launch(300.0)
	check(c.collision_layer == 0, "airborne car still on the car layer")
	c._land()
	check(c.collision_layer == 1 << (Car.CAR_LAYER - 1), "landed car not back on the car layer")
	_drop(r)


## Rockets stop at a closed gate and at a train.
func test_shots_hit_gates_and_trains() -> void:
	var r := _race("greenfield")
	var t := r.track
	var g: Dictionary = t.gates[0]
	var along: Vector2 = g.across.orthogonal()
	g.shut = true
	check(t.blocks_shot(g.centre - along * 10.0, g.centre + along * 10.0), "rocket through a closed gate")
	g.shut = false
	check(not t.blocks_shot(g.centre - along * 10.0, g.centre + along * 10.0), "open gate stops a rocket")
	_drop(r)
	r = _race("red_mesa")
	t = r.track
	var tr: Dictionary = t.trains[0]
	tr.head = 30.0
	check(t.blocks_shot(tr.centre - tr.along * 12.0, tr.centre), "rocket through a train")
	tr.head = -INF
	check(not t.blocks_shot(tr.centre - tr.along * 12.0, tr.centre), "no train, but the shot stopped")
	_drop(r)


# --- Input and HUD ----------------------------------------------------------------

## Touch events reach _input in viewport coordinates; the overlay used to apply the stretch transform again,
## so on a scaled screen the buttons on the right could not be hit.
func test_touch_buttons_hit() -> void:
	var t: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(t)
	t._layout()
	var fire: Dictionary = t._buttons.filter(func(b): return b.role == "fire_front")[0]
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = fire.pos
	e.pressed = true
	t._input(e)
	check(Devices.touch.fire_front, "FIRE button not hit")
	e.pressed = false
	t._input(e)
	check(not Devices.touch.fire_front, "FIRE still held after release")
	t.free()
	Devices.touch.clear()


## A lost controller pauses the race; the other players (any device) can still use the pause menu, and
## RESUME waits until the controller is back.
func test_pause_menu_with_lost_controller() -> void:
	var h := _human("joy:7")    # no such pad: lost
	var r := _race("greenfield")
	var hud: CanvasLayer = preload("res://src/race/hud.gd").new()
	hud.race = r
	add_child(hud)
	r.state = "racing"
	Devices._prev = {}
	Devices._now = {}
	hud._pause_input()
	check(get_tree().paused, "race not paused for a lost controller")
	Devices._now = {"kb_a": {"down": true}}
	hud._pause_input()
	check(hud._pause_index == 1, "other players cannot use the menu while a pad is lost")
	Devices._prev = Devices._now
	Devices._now = {"kb_a": {"back": true}}
	hud._pause_input()
	check(get_tree().paused, "resumed while the pad is still lost")
	h.device = "kb_b"           # the player came back on another device
	Devices._prev = {}
	hud._pause_input()
	check(not get_tree().paused, "cannot resume once every controller is back")
	get_tree().paused = false
	Devices._prev = {}
	Devices._now = {}
	hud.free()
	_drop(r)


## Engine loops go quiet while the game is paused (the race stops updating them).
func test_engines_quiet_when_paused() -> void:
	var car := Node.new()
	Sfx.engine_start(car)
	if not Sfx._engines.has(car):
		print("skip test_engines_quiet_when_paused: no engine sound")
		car.free()
		return
	get_tree().paused = true
	Sfx._process(0.0)
	check(Sfx._engines[car].stream_paused, "engine keeps running in the pause menu")
	get_tree().paused = false
	Sfx.engines_stop()
	car.free()


## The Android Back gesture (injected as the touch player's "back") must not sell an item in the shop.
func test_back_gesture_does_not_sell() -> void:
	var d := _human("touch")
	Game.start_season(0)
	var shop: Control = load("res://src/ui/shop.gd").new()
	add_child(shop)
	var p: Dictionary = shop.panels[0]
	p.sel = 1                     # ROCKETS
	var rockets: int = d.ammo.rocket
	var money := d.money
	Devices._prev = {}
	Devices._now = {"touch": {"back": true}}
	shop._input_screen()
	check(d.ammo.rocket == rockets and d.money == money, "Back gesture sold a rocket")
	Devices._now = {}
	shop.free()


## Cars show their grid position before the start, not "0TH".
func test_grid_places() -> void:
	var r := _race("greenfield")
	check(r.cars.all(func(c): return c.place == r.cars.find(c) + 1), "place not set on the grid")
	_drop(r)
