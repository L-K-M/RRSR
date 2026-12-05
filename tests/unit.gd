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


const TEST_GARAGE := "user://test_garage.cfg"


func _reset() -> void:
	# Never touch the player's real garage.
	DirAccess.remove_absolute(TEST_GARAGE)
	Garage.reset(TEST_GARAGE)
	Game.new_unlocks = []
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


# --- Cars and the garage ----------------------------------------------------------

## Over a hundred original cars, unique names, every class, 20 to start with, prices rising by class, and a
## sprite for every body.
func test_roster() -> void:
	var ids := Cars.ids()
	check(ids.size() >= 100, "only %d cars" % ids.size())
	var names := {}
	for id in ids:
		names[Cars.get_car(id).name] = true
	check(names.size() == ids.size(), "duplicate names")
	check(Cars.starters().size() == 20, "%d starter cars" % Cars.starters().size())
	for i in Cars.CLASS_ORDER.size() - 1:
		var lo := Cars.of_classes([Cars.CLASS_ORDER[i]]).map(func(id): return Cars.get_car(id).price)
		var hi := Cars.of_classes([Cars.CLASS_ORDER[i + 1]]).map(func(id): return Cars.get_car(id).price)
		check(not lo.is_empty() and not hi.is_empty(), "empty class")
		check(lo.max() < hi.min(), "class %s overlaps the next in price" % Cars.CLASS_ORDER[i])
	for b in Cars.BODIES:
		check(ResourceLoader.exists("res://assets/sprites/car_%s.png" % b), "no sprite for " + b)
	check(Cars.has(Catalog.DEFAULT_CAR) and Cars.get_car(Catalog.DEFAULT_CAR).start, "default car not a starter")


## The garage starts with the starters, keeps what is won across loads and ignores a damaged file.
func test_garage_save_and_load() -> void:
	check(Garage.count() == 20, "fresh garage has %d cars" % Garage.count())
	var id: String = Garage.locked()[0]
	check(Garage.unlock(id), "unlock failed")
	check(not Garage.unlock(id), "unlocked twice")
	Garage.set_last_pick(1, id)
	Garage.reset(TEST_GARAGE)
	check(Garage.is_unlocked(id) and Garage.count() == 21, "unlock lost on reload")
	check(Garage.last_pick(1) == id, "last pick lost")
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "unlocked", 5)
	cfg.set_value("garage", "last", "nope")
	cfg.save(TEST_GARAGE)
	Garage.reset(TEST_GARAGE)
	check(Garage.count() == 20 and Garage.last_pick(1) == "", "damaged garage file not ignored")


func _finish(order: Array[Driver]) -> void:
	Game.last_order = order
	Game.finish_race(order)


## A player on the podium wins a car a computer driver they beat was racing.
func test_podium_wins_a_beaten_car() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	var order := Game.grid_order()
	order.erase(h)
	order.push_front(h)
	var behind := order.slice(1).map(func(d): return d.model).filter(func(id): return not Garage.is_unlocked(id))
	check(not behind.is_empty(), "test needs a locked car in the field")
	_finish(order)
	check(Game.new_unlocks.size() == 1, "%d cars won" % Game.new_unlocks.size())
	if Game.new_unlocks.size() == 1:
		var u: Dictionary = Game.new_unlocks[0]
		check(u.driver == h and u.id in behind and Garage.is_unlocked(u.id), "wrong car won: %s" % u)


## No car off the podium, and none in a quick race.
func test_no_car_off_podium_or_in_quick_race() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	var order := Game.grid_order()
	order.erase(h)
	order.insert(3, h)
	_finish(order)
	check(Game.new_unlocks.is_empty(), "4th place won a car")
	Game.start_quick("greenfield")
	order = Game.grid_order()
	order.erase(h)
	order.push_front(h)
	_finish(order)
	check(Game.new_unlocks.is_empty() and Garage.count() == 20, "quick race won a car")


## The series champion also wins a prize car from the class above the series.
func test_champion_wins_prize_car() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	Game.round_index = Game.series_length() - 1
	h.points = 100
	var order := Game.grid_order()
	order.erase(h)
	order.push_front(h)
	_finish(order)
	var prize := Game.new_unlocks.filter(func(u): return u.why.ends_with("CHAMPION"))
	check(prize.size() == 1 and Cars.get_car(prize[0].id).class == Catalog.SERIES[0].prize_car, "no prize car: %s" % [Game.new_unlocks])


## A season limits the starting car to the series' class; a quick race offers the whole garage.
func test_car_choices() -> void:
	_human("kb_a")
	var screen := load("res://src/ui/cars.gd")
	Game.start_season(0)
	var list: Array = screen.choices()
	check(not list.is_empty() and list.all(func(id): return Cars.get_car(id).class == "D" and Garage.is_unlocked(id)), "rookie choices: %s" % [list])
	Game.start_season(2)
	check(screen.choices().any(func(id): return Cars.get_car(id).class == "B"), "ace offers no class B car")
	Game.start_quick("greenfield")
	check(screen.choices().size() == Garage.count(), "quick race does not offer the whole garage")


## Computer drivers race cars of the series' classes; a quick race matches the best car the players picked.
func test_ai_car_classes() -> void:
	var h := _human("kb_a")
	Game.start_season(2)
	for d in Game.field:
		if not d.human:
			check(Cars.get_car(d.model).class in Catalog.SERIES[2].ai, "ace rival in class %s" % Cars.get_car(d.model).class)
	Game.start_quick("greenfield")
	h.model = Cars.of_classes(["S"])[0]
	Game.fit_quick_field()
	check(h.model == Cars.of_classes(["S"])[0], "player's pick lost")
	check(Game.series == 2 and Game.field.all(func(d): return d.human or Cars.get_car(d.model).class in Catalog.SERIES[2].ai), "quick field not matched to an S car")


## Changing car in the shop costs the new price less 60 % of the old car's, and only garage cars are offered.
func test_shop_changes_car() -> void:
	var d := _human("kb_a")
	Game.start_season(0)
	var shop = load("res://src/ui/shop.gd")
	var list: Array = shop.for_sale(d)
	check(not (d.model in list) and list.all(func(id): return Garage.is_unlocked(id)), "shop offers a car not in the garage")
	var target: String = list.filter(func(id): return Cars.get_car(id).class == "C")[0]
	var want: int = Cars.get_car(target).price - int(Cars.get_car(d.model).price * Catalog.TRADE_IN)
	check(shop.car_price(d, target) == want, "trade-in price %d, want %d" % [shop.car_price(d, target), want])
	var s: Control = shop.new()
	add_child(s)
	d.money = want
	d.damage = 30.0
	s._buy_car(s.panels[0], target)
	check(d.model == target and d.money == 0 and d.damage == 0.0, "car not bought")
	s.free()


## In a collision the heavier car is pushed less, and the lighter one takes more damage.
func test_mass_in_collisions() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	var results := []
	for masses in [[1.5, 0.65], [0.65, 1.5]]:
		a.mass = masses[0]
		b.mass = masses[1]
		a.damage = 0.0
		b.damage = 0.0
		a.velocity = Vector2(0, -260)
		b.velocity = Vector2.ZERO
		a._hit_car(b, Vector2(0, 1))
		results.append({"a_lost": 260.0 + a.velocity.y, "b_got": -b.velocity.y, "a_dmg": a.damage, "b_dmg": b.damage})
	check(results[0].b_got > results[1].b_got, "light car not pushed further by a heavy one")
	check(results[0].a_lost < results[1].a_lost, "heavy rammer slowed as much as a light one")
	check(results[0].b_dmg > results[1].b_dmg and results[0].a_dmg < results[1].a_dmg, "damage not shared by mass: %s" % [results])
	_drop(r)


## Off-road cars lose less on rough ground, but nothing on ice.
func test_offroad() -> void:
	var r := _race("greenfield")
	var c: Car = r.cars[0]
	c.surface = "sand"
	c.offroad = 0.0
	var road := c.surface_handling()
	c.offroad = 1.0
	var rough := c.surface_handling()
	check(rough.speed > road.speed and rough.grip > road.grip and rough.drag < road.drag, "off-road no help on sand")
	c.surface = "ice"
	check(c.surface_handling().grip == Track.SURFACES.ice.grip, "off-road helps on ice")
	_drop(r)


# --- Crossings ------------------------------------------------------------------

## The figure of eight crosses itself once; the other tracks never do.
func test_crossings_found() -> void:
	for id in Catalog.TRACKS:
		var r := _race(id)
		var want: int = {"scissor_junction": 1, "pretzel_flyover": 2}.get(id, 0)
		check(r.track.crossings.size() == want, "%s has %d crossings" % [id, r.track.crossings.size()])
		_drop(r)


## No wall across either road of a crossing, but the walls are still there away from it.
func test_crossing_roads_open() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	var segs := t.wall_segments
	check(segs.size() > 400, "walls missing (%d points)" % segs.size())
	for at in [c.a, c.b]:
		var from := t.point_at(at - 150.0)
		var to := t.point_at(at + 150.0)
		for i in range(0, segs.size(), 2):
			if Geometry2D.segment_intersects_segment(from, to, segs[i], segs[i + 1]) != null:
				check(false, "wall across the road at offset %.0f: %s-%s" % [at, segs[i], segs[i + 1]])
				break
	_drop(r)


## A car driving through the crossing stays on its own road (the global closest point would jump to the other).
func test_car_keeps_its_road_in_crossing() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var car: Car = r.cars[0]
	var c: Dictionary = t.crossings[0]
	for lane in [-24.0, 0.0, 24.0]:
		var o: float = c.a - 60.0
		car.place_at(t.point_at(o), t.heading_at(o), o)
		car.race_distance = o
		while o < c.a + 60.0:
			o += 4.0
			var tan := t.tangent_at(o)
			car.global_position = t.point_at(o) + Vector2(-tan.y, tan.x) * lane
			car._track_progress()
			if absf(car.offset - o) > 2.0:
				break
		check(absf(car.offset - o) < 2.0, "lane %.0f: offset %.0f, expected %.0f (other road at %.0f)" % [lane, car.offset, o, c.b])
		check(absf(car.race_distance - o) < 2.0, "lane %.0f: race distance %.0f, expected %.0f" % [lane, car.race_distance, o])
	_drop(r)


## A car that turns onto the other road follows it from there, and the switch adds no distance.
func test_switch_road_adds_no_distance() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var car: Car = r.cars[0]
	var c: Dictionary = t.crossings[0]
	car.place_at(t.point_at(c.a), t.heading_at(c.a), c.a)
	car.race_distance = 1000.0
	var o: float = c.b
	while o < c.b + 120.0:
		o += 4.0
		car.global_position = t.point_at(o)
		car._track_progress()
	check(absf(car.offset - o) < 2.0, "not following the other road: offset %.0f, expected %.0f" % [car.offset, o])
	check(car.race_distance < 1000.0 + 120.0, "switch gave distance: %.0f" % car.race_distance)
	_drop(r)


## The other road of a crossing is road, not grass, for a car on this one.
func test_crossing_surface() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	var p := t.point_at(c.b + 50.0)
	var lat := t.lateral_of(p, c.a)
	check(absf(lat) > t.half_width, "test point is on road A anyway (lat %.0f)" % lat)
	check(t.surface_at(p, c.a, lat) == t.road_surface, "other road is %s" % t.surface_at(p, c.a, lat))
	_drop(r)


## Wrecked and caught-up cars are never put back in a crossing, where the cross traffic would hit them.
func test_no_respawn_in_crossing() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	for at in [c.a, c.b]:
		check(not t.respawn_clear(at), "respawn allowed in the crossing at %.0f" % at)
		var back := t.safe_respawn(at + 10.0)
		check(t._signed_gap(back, at) < -t.crossing_clearance(), "respawn at %.0f is in the crossing at %.0f" % [back, at])
	_drop(r)


## The warning lamps flash for the road that has traffic coming on the other one, and careful drivers slow.
func test_crossing_warning() -> void:
	var r := _race("scissor_junction")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	for car in r.cars:
		car.place_at(t.point_at(c.a - 1500.0), t.heading_at(c.a - 1500.0), c.a - 1500.0)
	var other: Car = r.cars[1]
	other.place_at(t.point_at(c.b - 120.0), t.heading_at(c.b - 120.0), c.b - 120.0)
	t._tick_crossings()
	check(c.busy_b and not c.busy_a, "busy flags a=%s b=%s" % [c.busy_a, c.busy_b])
	check(t.busy_crossing_ahead(c.a - 100.0, 200.0) > 0.0, "no warning for road A")
	check(t.busy_crossing_ahead(c.b - 100.0, 200.0) < 0.0, "warning for the road that has the traffic")
	check(c.lamps.size() == 2, "%d warning lamps" % c.lamps.size())
	_drop(r)


# --- Bridges --------------------------------------------------------------------

func _overpass(r: Race) -> Array:
	var ov: Dictionary = r.track.overpasses[0]
	var low: float = ov.b if ov.upper == ov.a else ov.a
	return [ov.upper, low]


## The flyover passes over one road (an overpass, not a crossing); the other two meetings are crossings.
func test_overpass_found() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	check(t.overpasses.size() == 1 and t.crossings.size() == 2, "%d overpasses, %d crossings" % [t.overpasses.size(), t.crossings.size()])
	var p := _overpass(r)
	check(t.level_at(p[0]) == 1 and t.level_at(p[1]) == 0, "levels %d/%d" % [t.level_at(p[0]), t.level_at(p[1])])
	check(not t.near_crossing(p[0]) and not t.near_crossing(p[1]), "overpass treated as a crossing")
	_drop(r)


## Cars on the bridge only meet the rails and other bridge cars; in the air they only meet the rails.
func test_bridge_layers() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var up: Car = r.cars[0]
	var down: Car = r.cars[1]
	up.place_at(t.point_at(p[0]), t.heading_at(p[0]), p[0])
	down.place_at(t.point_at(p[1]), t.heading_at(p[1]), p[1])
	var bw := 1 << (Car.BRIDGE_WALL_LAYER - 1)
	var bc := 1 << (Car.BRIDGE_CAR_LAYER - 1)
	check(up.level == 1 and up.collision_layer == bc and up.collision_mask == bw | bc, "bridge car layers %d/%d" % [up.collision_layer, up.collision_mask])
	check(down.level == 0 and down.collision_layer == 1 << (Car.CAR_LAYER - 1), "ground car on the bridge layer")
	check(up.z_index > Track.DECK_Z and down.z_index < Track.DECK_Z, "drawing order z %d/%d" % [up.z_index, down.z_index])
	up.launch(300.0)
	check(up.collision_layer == 0 and up.collision_mask == bw, "airborne bridge car layers %d/%d" % [up.collision_layer, up.collision_mask])
	up._land()
	check(up.collision_layer == bc, "landed bridge car not back on the bridge layer")
	# Driving off the end of the bridge brings the car back to the ground layers.
	var o: float = t.bridges[0].to + 30.0
	up.global_position = t.point_at(o)
	up.offset = o - 4.0
	up._track_progress()
	check(up.level == 0 and up.collision_layer == 1 << (Car.CAR_LAYER - 1), "car still on the bridge level after it")
	_drop(r)


## Neither road of the overpass has a wall across it on its own level. (The walls of the road below do run
## under the bridge; bridge cars do not collide with them, see test_bridge_layers.)
func test_overpass_roads_open() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var rails: PackedVector2Array = t.bridges[0].rail_segments
	check(rails.size() > 100, "bridge rails missing")
	var cases := [[p[1], t.wall_segments, "ground wall across the road under the bridge"],
		[p[0], rails, "rail across the bridge"]]
	for cs in cases:
		var at: float = cs[0]
		var segs: PackedVector2Array = cs[1]
		var from := t.point_at(at - 150.0)
		var to := t.point_at(at + 150.0)
		for i in range(0, segs.size(), 2):
			if Geometry2D.segment_intersects_segment(from, to, segs[i], segs[i + 1]) != null:
				check(false, "%s at %.0f" % [cs[2], at])
				break
	_drop(r)


## A blast on the bridge does not reach the road below, and oil on the bridge is only on the bridge.
func test_bridge_blasts_and_oil() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var down: Car = r.cars[1]
	down.place_at(t.point_at(p[1]), t.heading_at(p[1]), p[1])
	down.damage = 0.0
	r.explode(down.global_position, 30.0, 30.0, null, false, 1)
	check(down.damage == 0.0, "bridge blast hurt the car below (%.0f)" % down.damage)
	r.explode(down.global_position, 30.0, 30.0, null, false, 0)
	check(down.damage > 0.0, "ground blast missed the car on the ground")
	var pos := t.point_at(p[0])
	t.add_patch("oil", pos, 15.0, 14.0, 1)
	check(t.surface_at(pos, p[1], t.lateral_of(pos, p[1]), 0) != "oil", "bridge oil under the bridge")
	check(t.surface_at(pos, p[0], t.lateral_of(pos, p[0]), 1) == "oil", "no oil on the bridge")
	_drop(r)


## A car under the bridge keeps its own road (the global closest point may be the bridge).
func test_car_keeps_its_road_under_bridge() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var car: Car = r.cars[0]
	for start in [p[0], p[1]]:
		for lane in [-24.0, 24.0]:
			var o: float = start - 60.0
			car.place_at(t.point_at(o), t.heading_at(o), o)
			while o < start + 60.0:
				o += 4.0
				var tan := t.tangent_at(o)
				car.global_position = t.point_at(o) + Vector2(-tan.y, tan.x) * lane
				car._track_progress()
			check(absf(car.offset - o) < 2.0, "pass %.0f lane %.0f: offset %.0f, expected %.0f" % [start, lane, car.offset, o])
	_drop(r)


# --- Boost pads -----------------------------------------------------------------

## Driving over a pad gives a short boost; next to it gives none. Pads on a bridge only work on the bridge.
func test_boost_pads() -> void:
	for id in Catalog.TRACKS:
		var r := _race(id)
		check(r.track.pads.size() >= 2, "%s has %d boost pads" % [id, r.track.pads.size()])
		_drop(r)
	var r := _race("greenfield")
	var t := r.track
	var car: Car = r.cars[0]
	var pad: Dictionary = t.pads[0]
	var o: float = (pad.from + pad.to) / 2.0
	var tan := t.tangent_at(o)
	var n := Vector2(-tan.y, tan.x)
	car.place_at(t.point_at(o) + n * (pad.lat + 2.0 * Track.PAD_HALF_WIDTH), t.heading_at(o), o)
	car.boost_timer = 0.0
	car._track_progress()
	check(car.boost_timer == 0.0, "boost beside the pad")
	car.global_position = t.point_at(o) + n * pad.lat
	car._track_progress()
	check(is_equal_approx(car.boost_timer, Track.PAD_BOOST), "no boost on the pad (%.2f)" % car.boost_timer)
	_drop(r)
	r = _race("pretzel_flyover")
	t = r.track
	var up: Dictionary = t.pads.filter(func(p: Dictionary) -> bool: return p.level > 0)[0]
	o = (up.from + up.to) / 2.0
	check(t.pad_at(o, up.lat, 1) and not t.pad_at(o, up.lat, 0), "bridge pad works below the bridge or not on it")
	_drop(r)
