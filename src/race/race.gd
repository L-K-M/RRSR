class_name Race
extends Node2D
## One race: builds the track and the field, runs the simulation in a fixed order every physics tick,
## counts laps and places, handles weapons and effects, keeps the shared camera on the humans.

signal race_over(order: Array)

const COUNTDOWN := 3.0
const LAUNCH_WINDOW := 0.30     ## time after green to pick up the throttle
const FINISH_WAIT := 6.0
const PHOTO_FINISH := 0.05     ## two cars this close at the line get the photo-finish call
const OFFSCREEN_LIMIT := 3.0
const CATCH_UP_GAP := 46.0      ## a laggard comes back this far behind a car on screen
const TAKEDOWN_BOOST := 1.15
const TAKEDOWN_WINDOW := 3.0    ## credit a follow-up crash only shortly after the attack
const MAYHEM_REFILL := 4.0
## Knockout: the line-up for the next round waits this long, and the race ends this long after the first car
## crosses the line on the last lap.
const ROUND_PAUSE := 2.0
const KNOCKOUT_END_WAIT := 2.5
## How far outside the picture a car must be to count as off the screen: its whole body, not only its centre.
const OFF_SCREEN_MARGIN := 16.0
const LINE_UP_STEP := 16.0      ## how far back the line-up moves at a time to find a clear stretch
const LINE_UP_TRIES := 64

var track: Track
var world: Node2D
var cars: Array[Car] = []
var humans: Array[Car] = []
var ai := {}                     ## Car -> AIDriver
var weapons: Array[Weapon] = []
var pickups: Node2D
var particles: ParticleFx        ## ground effects under the cars: dust
var particles_air: ParticleFx    ## over the cars: explosions, smoke, debris
var particles_deck: ParticleFx      ## the same two for a bridge deck: over the deck, under the cars on it,
var particles_deck_air: ParticleFx  ## and over them
var camera: RaceCamera
var hud: Node
var state := "countdown"         ## countdown, racing, done
var clock := -COUNTDOWN
var _dt := 1.0 / 60.0           ## length of the step being counted
var frame := 0
var laps := 4
var quick_rules := Game.QuickRules.CLASSIC
var finish_order: Array[Car] = []
var _last_finish_time := 0.0     ## finish time of the car that crossed most recently, for the gap at the line
var end_timer := -1.0
var round_number := 1            ## Knockout: the round being played
var line_up_time := 0.0          ## Knockout: seconds the line-up still waits before the round starts
var headless := false            ## tests: no camera, HUD or scene change
var attract := false             ## title-screen background: computer cars only, restarts itself
var effects_enabled := true:
	set(value):
		effects_enabled = value
		if particles != null:
			for fx in [particles, particles_air, particles_deck, particles_deck_air]:
				fx.active = value
			for m in track.marks:
				m.active = value
			track.life.active = value

var _car_layer: Node2D
var _weapon_layer: Node2D
var _starting_ammo := {}  # Driver -> ammo at the start of the current attempt
var _cool_down := {}      # Car -> AIDriver: drives a finished human's cool-down lap


func _ready() -> void:
	if headless:
		return
	setup(Game.track_id(), Game.grid_order(), int(Game.settings.laps))


func setup(track_id: String, order: Array[Driver], lap_count: int) -> void:
	laps = lap_count
	world = Node2D.new()
	world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	track = Track.new()
	track.build(Track.load_file(track_id))
	if not headless and track.road_relief.bounds.has_area():
		var view := RoadReliefView.new(track.road_relief)
		add_child(view)
		view.source.add_child(world)
	else:
		add_child(world)
	track.set_start_lights(1)
	world.add_child(track)
	pickups = preload("res://src/race/pickups.gd").new()
	quick_rules = Game.quick_rules if Game.quick else Game.QuickRules.CLASSIC
	match quick_rules:
		Game.QuickRules.STOCK: pickups.setup(track, ["boost"])
		Game.QuickRules.MAYHEM: pickups.setup(track, pickups.ITEMS, MAYHEM_REFILL)
		_: pickups.setup(track)
	pickups.collected.connect(_on_pickup)
	world.add_child(pickups)
	_weapon_layer = Node2D.new()
	_car_layer = Node2D.new()
	particles = ParticleFx.new()
	particles_air = ParticleFx.new()
	particles_air.rng.seed = particles.rng.seed + 1
	particles_deck = ParticleFx.new()
	particles_deck.rng.seed = particles.rng.seed + 2
	particles_deck.z_index = Track.DECK_Z
	particles_deck_air = ParticleFx.new()
	particles_deck_air.rng.seed = particles.rng.seed + 3
	particles_deck_air.z_index = Track.DECK_Z + 2
	if headless or not Game.settings.get("effects", true):
		effects_enabled = false
	for fx in [particles, particles_air, particles_deck, particles_deck_air]:
		fx.active = effects_enabled
	for m in track.marks:
		m.active = effects_enabled
	track.life.active = effects_enabled
	world.add_child(particles)     # after the road, before weapons and cars
	world.add_child(_weapon_layer)
	world.add_child(_car_layer)
	world.add_child(particles_air)
	world.add_child(particles_deck)       # after the track, so over its deck at the same z
	world.add_child(particles_deck_air)
	for i in order.size():
		var d := order[i]
		_starting_ammo[d] = d.ammo.duplicate()
		var car := Car.new()
		_car_layer.add_child(car)
		car.setup(d, track, self)
		car.place_at(track.grid_slot(i), track.heading_at(track.grid_offset(i)), track.grid_offset(i))
		car.place = i + 1     # grid position until the race starts
		car.race_distance = car.offset - track.length if car.offset > track.length * 0.5 else car.offset
		car.wrecked.connect(_on_wrecked)
		car.bumped.connect(_on_bumped)
		car.fired.connect(_on_fired)
		cars.append(car)
		if d.human:
			humans.append(car)
		if not d.human or d.device == "ai" or Game.autopilot:
			ai[car] = AIDriver.new(1000 + i * 7919, d.lane)
	track.cars = cars
	if headless:
		return
	if not attract:
		for c in humans:
			Sfx.engine_start(c)
		Sfx.music("race%d" % (maxi(Catalog.all_tracks().find(track_id), 0) % 3 + 1))
	camera = RaceCamera.new()
	camera.relief = track.road_relief
	if knockout():
		camera.far = RaceCamera.KNOCKOUT_FAR
	add_child(camera)
	camera.targets = humans.duplicate() if not humans.is_empty() else [cars[0]]
	camera.make_current()
	camera.global_position = cars[0].global_position
	camera.frame_targets(0.0, true)
	if attract:
		return
	Sfx.play("beep")   # the first red light; step() sounds the others as they come on
	hud = preload("res://src/race/hud.gd").new()
	hud.race = self
	add_child(hud)
	if humans.any(func(c): return c.driver.device == "touch"):
		var t := preload("res://src/race/touch_controls.gd").new()
		hud.pause_entered.connect(t.clear_input)
		add_child(t)


func restart() -> void:
	_restore_starting_ammo()
	Game.goto("race/race")


func _restore_starting_ammo() -> void:
	for driver: Driver in _starting_ammo:
		driver.ammo = _starting_ammo[driver].duplicate()


func racing() -> bool:
	return state == "racing"


## Knockout: the last player on the screen wins each round; there are no computer cars.
func knockout() -> bool:
	return quick_rules == Game.QuickRules.KNOCKOUT


func _physics_process(dt: float) -> void:
	if headless or get_tree().paused:
		return
	step(dt)


func step(dt: float) -> void:
	frame += 1
	_dt = dt
	var before := clock
	clock += dt
	if not headless and not attract and state == "countdown" and ceili(-before) != ceili(-clock):
		Sfx.play("go" if clock >= 0.0 else "beep")
	if state == "countdown":
		track.set_start_lights(4 - ceili(-clock) if clock < 0.0 else 0)
	elif before < 1.0 and clock >= 1.0:
		track.set_start_lights(-1)
	if state == "countdown" and clock >= 0.0:
		state = "racing"
	# A Knockout line-up holds every car still until the next round starts.
	var lined_up := line_up_time > 0.0
	if lined_up:
		line_up_time -= dt
		if line_up_time <= 0.0 and hud != null:
			hud.round_started()
	for car in cars:
		if car.finished:
			_cool_down_driver(car).think(car, cars, dt)
		elif state != "done" and not ai.has(car):
			Devices.read(car.driver.device, car.controls)
			if clock <= LAUNCH_WINDOW:
				var auto_gas: bool = car.driver.device == "touch" and Game.settings.get("touch_gas", true)
				car.sample_start(clock, auto_gas)
		elif state != "racing" or lined_up:
			car.controls.clear()
		else:
			ai[car].think(car, cars, dt)
	if state != "countdown":
		if not lined_up:
			for car in cars:
				car.prev_distance = car.race_distance
				car.has_prev = true
				car.moved_by_teleport = false
				car.step(dt)
		if state == "racing" and not lined_up:
			pickups.tick(dt, cars)
		for w in weapons:
			w.step(dt)
		for i in range(weapons.size() - 1, -1, -1):
			if weapons[i].dead:
				weapons[i].queue_free()
				weapons.remove_at(i)
		track.tick(dt)
		_laps_and_places()
		_check_end(dt)
	_step_fx(dt)
	if camera != null:
		_camera(dt)
	if not headless and not attract:
		for c in humans:
			var revs := absf(c.speed()) / c.max_speed if c.active() else 0.0
			if state == "countdown":
				revs = 0.65 * c.controls.throttle
			Sfx.engine_update(c, revs, state != "done")


func _laps_and_places() -> void:
	for car in cars:
		if car.finished or car.knocked_out:
			car.has_prev = false
			continue
		var crossed_finish := car.race_distance >= car.finish_distance(laps)
		var lap_now := floori(car.credited_distance() / track.length)
		if knockout():
			lap_now = laps if crossed_finish else mini(lap_now, laps - 1)
		if lap_now > car.lap:
			var at := _crossing_time(car, car.lap_line(lap_now))
			if car.lap_timed and lap_now == car.lap + 1:
				car.last_lap = at - car.lap_start
				if car.best_lap == 0.0 or car.last_lap < car.best_lap:
					car.best_lap = car.last_lap
			car.lap_timed = true
			car.lap = lap_now
			car.lap_start = at
			if laps > 1 and lap_now == laps - 1 and car.driver.human and hud != null:
				hud.final_lap(car)
		if crossed_finish:
			car.finished = true
			car.finish_time = _crossing_time(car, car.finish_distance(laps))
			# Cars that crossed in this same step go in the order they crossed; an exact tie keeps grid order.
			var ahead := finish_order.size()
			while ahead > 0 and finish_order[ahead - 1].finish_time > car.finish_time:
				ahead -= 1
			# The gap to the car that crossed just before this one (INF for the first finisher).
			var gap := car.finish_time - _last_finish_time if not finish_order.is_empty() else INF
			_last_finish_time = maxf(_last_finish_time, car.finish_time)
			# Knockout ends on the line, so only the first car across takes that last round.
			var first_across := finish_order.is_empty()
			finish_order.insert(ahead, car)
			if knockout():
				if first_across:
					# The line ends the last round: the first car across it wins that round too.
					car.rounds += 1
					if hud != null:
						hud.round_won(car, round_number)
			elif car.driver.human and hud != null:
				hud.player_finished(car, gap)
		car.has_prev = false
	var order := ranking()
	for i in order.size():
		order[i].place = i + 1


## Who drives `car` once it has finished: its own computer driver, or for a human a new one with its own seed,
## so the cool-down lap replays the same way.
func _cool_down_driver(car: Car) -> AIDriver:
	if ai.has(car):
		return ai[car]
	if not _cool_down.has(car):
		_cool_down[car] = AIDriver.new(5000 + cars.find(car) * 7919, car.driver.lane)
	return _cool_down[car]


## When in the current step `car` passed the line at `line` distance. A car covers a few pixels per step, so the
## clock alone puts every close finish in the same step. Without a measured step (a direct call), or after a
## teleport, the crossing counts as the end of the step.
func _crossing_time(car: Car, line: float) -> float:
	if not car.has_prev or car.moved_by_teleport:
		return clock
	var span := car.race_distance - car.prev_distance
	if span <= 0.0:
		return clock
	var fraction := clampf((line - car.prev_distance) / span, 0.0, 1.0)
	return clock - _dt * (1.0 - fraction)


## Finished cars in finishing order, then everyone else by distance. In Knockout the rounds won come first,
## and that order breaks ties.
func ranking() -> Array[Car]:
	var rest: Array[Car] = cars.filter(func(c): return not c.finished)
	# Equal distances keep grid order: sort_custom is not stable, so without a tie-break two cars at
	# exactly the same distance could swap places between ticks.
	var index := {}
	for i in cars.size():
		index[cars[i]] = i
	rest.sort_custom(func(a, b):
		if a.credited_distance() != b.credited_distance():
			return a.credited_distance() > b.credited_distance()
		return index[a] < index[b])
	var out: Array[Car] = finish_order.duplicate()
	out.append_array(rest)
	if knockout():
		var at := {}
		for i in out.size():
			at[out[i]] = i
		out.sort_custom(func(a, b): return a.rounds > b.rounds or (a.rounds == b.rounds and at[a] < at[b]))
	return out


func _check_end(dt: float) -> void:
	if state == "done":
		return
	if knockout() and not finish_order.is_empty() and end_timer < 0.0:
		end_timer = KNOCKOUT_END_WAIT
	var waiting_for: Array = humans if not humans.is_empty() else cars
	var all_in := waiting_for.all(func(c): return c.finished)
	if all_in and end_timer < 0.0:
		end_timer = FINISH_WAIT if finish_order.size() < cars.size() else 1.5
	if end_timer >= 0.0:
		end_timer -= dt
		# Knockout waits out its timer, so the call for the last round stays up.
		if end_timer <= 0.0 or (finish_order.size() == cars.size() and not knockout()):
			_end()
	elif clock > laps * 150.0:
		_end()


func _end() -> void:
	state = "done"
	var order: Array[Driver] = []
	var records: Array[Dictionary] = []
	for c in ranking():
		c.driver.last_finished = c.finished
		c.driver.best_lap = c.best_lap
		c.driver.last_rounds = c.rounds
		c.driver.finish_time = c.finish_time
		c.driver.last_hits = c.wrecks_caused
		c.driver.last_wrecks = c.wrecks
		if c.driver.human:
			c.driver.damage = c.damage
			# A player's best lap of the race is a candidate for the circuit's record (a fully driven lap only).
			var previous := Records.best(track.id)
			if c.best_lap > 0.0 and Records.submit(track.id, c.best_lap, c.driver.label()):
				records.append({"driver": c.driver, "time": c.best_lap, "previous": previous})
		order.append(c.driver)
	Game.new_records = records
	race_over.emit(order)
	if headless:
		return
	if attract:
		var again := Race.new()
		again.attract = true
		var tracks := Catalog.all_tracks()
		Game.start_quick(tracks[randi() % tracks.size()])
		get_parent().add_child(again)
		queue_free()
		return
	Game.finish_race(order)
	await get_tree().create_timer(0.6).timeout
	Game.goto("ui/results")


func _camera(dt: float) -> void:
	if attract and frame % 30 == 0:
		camera.targets = [ranking()[0]]
	var dropped := camera.frame_targets(dt)
	track.update_prop_depth(track.road_relief.unproject(camera.global_position))
	if knockout():
		_knock_out(dropped)
		return
	for car in humans:
		if car in dropped and not car.finished:
			car.offscreen_time += dt
			if car.offscreen_time > OFFSCREEN_LIMIT:
				# Tries again next tick if there is no fair spot yet (gap, gate or train there).
				var target := catch_up_target(car, camera.targets.filter(func(c): return not (c in dropped)))
				var was := car.global_position
				if target != null and car.respawn_behind(target, CATCH_UP_GAP):
					car.offscreen_time = 0.0
					_blast_off_screen(car, was)
		else:
			car.offscreen_time = 0.0


## Leaving the screen looks like a crash: the car's arrow blows up at the edge, where the car was last
## heading. Presentation only; the race does not depend on it.
func _blast_off_screen(car: Car, was: Vector2) -> void:
	Devices.rumble(car.driver.device, 0.6, 0.8, 0.4)
	if hud != null:
		hud.blast_off_screen(was)


## Knockout: a player the camera has let go of is out of the round once the car has left the screen. The last
## player left wins the round, and everyone lines up again.
func _knock_out(dropped: Array) -> void:
	if state != "racing" or line_up_time > 0.0 or not finish_order.is_empty():
		return
	var view := camera.visible_rect().grow(OFF_SCREEN_MARGIN)
	for car: Car in dropped:
		if car.knocked_out or view.has_point(track.road_relief.project(car.global_position)):
			continue
		_blast_off_screen(car, car.global_position)
		car.knocked_out = true
		camera.targets.erase(car)
		if hud != null:
			hud.message("%s KNOCKED OUT" % car.driver.label(), car.driver.color)
	var left := humans.filter(func(c): return not c.knocked_out)
	if left.size() == 1 and humans.size() > 1:
		_win_round(left[0])


func _win_round(winner: Car) -> void:
	winner.rounds += 1
	if hud != null:
		hud.round_won(winner, round_number)
	round_number += 1
	_line_up(winner)
	line_up_time = ROUND_PAUSE


## Knockout: every car back on the road at a standstill for the next round, in two columns with the round's
## winner in front. Shots and mines from the last round are gone.
func _line_up(lead: Car) -> void:
	for w in weapons:
		w.queue_free()
	weapons.clear()
	var order: Array[Car] = [lead]
	for c in ranking():
		if c != lead:
			order.append(c)
	var front := _line_up_front(lead.offset, order.size())
	var front_distance := lead.race_distance + wrapf(front - lead.offset, -track.length * 0.5, track.length * 0.5)
	for i in order.size():
		var o := track.lineup_offset(front, i)
		order[i].line_up(track.lineup_slot(front, i), track.heading_at(o), o, front_distance + (o - front))
	if camera != null:
		camera.targets = humans.duplicate()
		camera.frame_targets(0.0, true)


## The front of a line-up of `count` cars at or behind offset `o`, on the nearest stretch where every slot is a
## fair place to start once the line-up has waited (Track.respawn_clear). If there is none within reach, the
## safe respawn point for `o`.
func _line_up_front(o: float, count: int) -> float:
	var front := o
	for k in LINE_UP_TRIES:
		var clear := true
		for i in count:
			if not track.respawn_clear(fposmod(track.lineup_offset(front, i), track.length), ROUND_PAUSE):
				clear = false
				break
		if clear:
			return front
		front -= LINE_UP_STEP
	return track.safe_respawn(fposmod(o, track.length))


## The car a laggard is put behind: the last kept car that is far enough ahead of it, so the move never takes
## it backwards (the leading group can include a car behind a dropped one). Never a finished car: the camera
## keeps finished players while others race, and a place behind one on its cool-down lap is past the line.
static func catch_up_target(car: Car, kept: Array) -> Car:
	var best: Car = null
	for c in kept:
		if c != car and not c.finished and c.race_distance - CATCH_UP_GAP > car.race_distance:
			if best == null or c.race_distance < best.race_distance:
				best = c
	return best


# --- Weapons and effects ------------------------------------------------------

func _on_pickup(car: Car, item: String) -> void:
	_sound("buy", car.global_position, -3.0)
	if hud != null and car.driver.human:
		hud.message("%s FOUND %s" % [car.driver.label(), Catalog.ITEMS[item].name], car.driver.color)


func spawn_weapon(car: Car, kind: String) -> void:
	if kind == "oil":
		track.add_patch("oil", car.global_position - car.forward() * (car.size.y * 0.5 + 16.0), 15.0, 14.0, car.level)
		return
	var w := Weapon.new()
	_weapon_layer.add_child(w)
	w.setup(kind, car, self)
	weapons.append(w)


## Only cars on `level` are hurt: a blast on a bridge does not reach the road below, nor the other way round.
func explode(pos: Vector2, radius: float, dmg: float, by: Car, spin: bool, level := 0) -> void:
	_fx(level, true).explosion(pos)
	_sound("boom", pos)
	_shake_near(pos, 8.0)
	for car in cars:
		if not car.active() or car.finished or car.airborne > 0.0 or car.level != level:
			continue
		var d := car.global_position.distance_to(pos)
		if d > radius + car.size.x * 0.5:
			continue
		var k := clampf(1.0 - d / (radius + car.size.x * 0.5), 0.35, 1.0)
		var away := (car.global_position - pos).normalized() if d > 0.5 else -car.forward()
		car.velocity += away * 140.0 * k
		if spin:
			car.spin_timer = 0.45
		car.take_damage(dmg * k, by)
		if car.driver.human:
			Devices.rumble(car.driver.device, 0.5, 0.9 * k, 0.3)


## The effects layer for `level` (1 on a bridge deck): under the cars there, or over them (`air`).
func _fx(level: int, air: bool) -> ParticleFx:
	if level > 0:
		return particles_deck_air if air else particles_deck
	return particles_air if air else particles


func puff(pos: Vector2, c: Color, level := 0) -> void:
	_fx(level, true).puff(pos, c)


func dust(pos: Vector2, forward: Vector2, velocity: Vector2, size: Vector2, surface: String, level := 0) -> void:
	_fx(level, false).dust(pos, forward, velocity, size, surface)


## The marks `car`'s tyres leave this step, on the level it drives on.
func tyre_marks(car: Car) -> void:
	track.marks_on(car.level).lay(car)


func landing(pos: Vector2, velocity: Vector2, surface: String, level := 0) -> void:
	_fx(level, false).landing(pos, velocity, surface)


## Wall-hit dust stays under the cars like all dust; the fragments fly over them.
func impact(pos: Vector2, normal: Vector2, strength: float, surface: String, level := 0) -> void:
	_fx(level, false).impact(pos, normal, strength, surface)
	_fx(level, true).impact_debris(pos, normal, strength)


func _step_fx(dt: float) -> void:
	for fx in [particles, particles_air, particles_deck, particles_deck_air]:
		fx.step(dt)


func _on_wrecked(car: Car, by: Car) -> void:
	var recent_attack := by != null and clock - car.last_hit_at <= TAKEDOWN_WINDOW
	var takedown := racing() and recent_attack and by.active() and not by.finished
	if takedown:
		by.boost_timer = maxf(by.boost_timer, TAKEDOWN_BOOST)
		_sound("boost", by.global_position, -4.0)
	var bloody := recent_attack and car.surface != "gap"
	_fx(car.level, true).wreck(car.global_position, car.velocity, bloody)
	if bloody:
		_fx(car.level, false).wreck_stain(car.global_position, car.velocity)
	_sound("splash" if car.surface == "gap" else "wreck", car.global_position)
	_shake_near(car.global_position, 6.0)
	if car.driver.human:
		Devices.rumble(car.driver.device, 0.8, 1.0, 0.6)
	if hud != null and takedown and by.driver.human:
		hud.message("%s TAKEDOWN: %s  +TURBO" % [by.driver.label(), car.driver.label()], UI.GOLD)
	elif hud != null and (car.driver.human or (by != null and by.driver.human)):
		hud.message("%s WRECKED%s" % [car.driver.label(), "" if by == null else " BY " + by.driver.label()], car.driver.color)


func _on_fired(car: Car, kind: String) -> void:
	match kind:
		"rocket", "homing": _sound("rocket", car.global_position, -4.0)
		"mine", "oil": _sound("mine", car.global_position)
		"boost": _sound("boost", car.global_position, -2.0)
		"drift": _sound("skid", car.global_position, -8.0)
		"drift_boost": _sound("boost", car.global_position, -6.0)
		"landing_boost":
			_sound("boost", car.global_position, -6.0)
			if hud != null and car.driver.human:
				hud.message("%s CLEAN LANDING  +TURBO" % car.driver.label(), UI.GOLD)


## A camera jolt for something violent at `pos`, scaled by how close a human car is.
## Visual only: the shake never feeds back into the simulation.
func _shake_near(pos: Vector2, amount: float) -> void:
	if not effects_enabled or camera == null or humans.is_empty():
		return
	var d_min := INF
	for c in humans:
		d_min = minf(d_min, c.global_position.distance_to(pos))
	if d_min < 420.0:
		camera.add_shake(amount * clampf(1.0 - d_min / 420.0, 0.0, 1.0))


## A sound for something in the world: quieter when it happens off screen, silent in tests and attract mode.
func _sound(name: String, pos: Vector2, db := 0.0) -> void:
	if headless or attract or camera == null:
		return
	var seen := camera.visible_rect().grow(40.0).has_point(track.road_relief.project(pos))
	Sfx.play(name, db + (0.0 if seen else -12.0), randf_range(0.93, 1.07))


func _exit_tree() -> void:
	if not headless and not attract:
		Sfx.engines_stop()


func _on_bumped(car: Car, strength: float) -> void:
	if strength > 110.0:
		_sound("bump", car.global_position, -6.0)
	if strength > 220.0:
		_shake_near(car.global_position, 3.0)
	if car.driver.human:
		Devices.rumble(car.driver.device, clampf(strength / 300.0, 0.1, 0.6), 0.0, 0.12)
