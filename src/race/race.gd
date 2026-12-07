class_name Race
extends Node2D
## One race: builds the track and the field, runs the simulation in a fixed order every physics tick,
## counts laps and places, handles weapons and effects, keeps the shared camera on the humans.

signal race_over(order: Array)

const COUNTDOWN := 3.0
const FINISH_WAIT := 6.0
const OFFSCREEN_LIMIT := 3.0
const CATCH_UP_GAP := 46.0      ## a laggard comes back this far behind a car on screen

var track: Track
var world: Node2D
var cars: Array[Car] = []
var humans: Array[Car] = []
var ai := {}                     ## Car -> AIDriver
var weapons: Array[Weapon] = []
var pickups: Node2D
var fx: Array[Dictionary] = []
var camera: RaceCamera
var hud: Node
var state := "countdown"         ## countdown, racing, done
var clock := -COUNTDOWN
var frame := 0
var laps := 4
var finish_order: Array[Car] = []
var end_timer := -1.0
var headless := false            ## tests: no camera, HUD or scene change
var attract := false             ## title-screen background: computer cars only, restarts itself

var _car_layer: Node2D
var _weapon_layer: Node2D
var _fx_layer: Node2D


func _ready() -> void:
	if headless:
		return
	setup(Game.track_id(), Game.grid_order(), int(Game.settings.laps))


func setup(track_id: String, order: Array[Driver], lap_count: int) -> void:
	laps = lap_count
	world = Node2D.new()
	world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	add_child(world)
	track = Track.new()
	track.build(Track.load_file(track_id))
	world.add_child(track)
	pickups = preload("res://src/race/pickups.gd").new()
	pickups.setup(track)
	pickups.collected.connect(_on_pickup)
	world.add_child(pickups)
	_weapon_layer = Node2D.new()
	_car_layer = Node2D.new()
	_fx_layer = Node2D.new()
	world.add_child(_weapon_layer)
	world.add_child(_car_layer)
	world.add_child(_fx_layer)
	for i in order.size():
		var d := order[i]
		var car := Car.new()
		_car_layer.add_child(car)
		car.setup(d, track, self)
		car.place_at(track.grid_slot(i), track.heading_at(0.0))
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
	add_child(camera)
	camera.targets = humans.duplicate() if not humans.is_empty() else [cars[0]]
	camera.make_current()
	camera.global_position = cars[0].global_position
	camera.frame_targets(0.0, true)
	if attract:
		return
	hud = preload("res://src/race/hud.gd").new()
	hud.race = self
	add_child(hud)
	if humans.any(func(c): return c.driver.device == "touch"):
		var t := preload("res://src/race/touch_controls.gd").new()
		add_child(t)


func racing() -> bool:
	return state == "racing"


func _physics_process(dt: float) -> void:
	if headless or get_tree().paused:
		return
	step(dt)


func step(dt: float) -> void:
	frame += 1
	var before := clock
	clock += dt
	if not headless and not attract and state == "countdown" and ceili(-before) != ceili(-clock):
		Sfx.play("go" if clock >= 0.0 else "beep")
	if state == "countdown" and clock >= 0.0:
		state = "racing"
	for car in cars:
		if state != "racing":
			car.controls.clear()
		elif car.driver.human and car.driver.device != "ai" and not Game.autopilot:
			Devices.read(car.driver.device, car.controls)
		else:
			ai[car].think(car, cars, dt)
	if state != "countdown":
		for car in cars:
			car.step(dt)
		if state == "racing":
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
			Sfx.engine_update(c, absf(c.speed()) / c.max_speed if c.active() else 0.0, state != "done")


func _laps_and_places() -> void:
	for car in cars:
		if car.finished:
			continue
		var lap_now := int(floor(car.race_distance / track.length))
		if lap_now > car.lap:
			var t := clock - car.lap_start
			if car.lap_timed and lap_now == car.lap + 1 and (car.best_lap == 0.0 or t < car.best_lap):
				car.best_lap = t
			car.lap_timed = true
			car.lap = lap_now
			car.lap_start = clock
		if car.race_distance >= laps * track.length:
			car.finished = true
			car.finish_time = clock
			finish_order.append(car)
	var order := ranking()
	for i in order.size():
		order[i].place = i + 1


## Finished cars in finishing order, then everyone else by distance.
func ranking() -> Array[Car]:
	var rest: Array[Car] = cars.filter(func(c): return not c.finished)
	rest.sort_custom(func(a, b): return a.race_distance > b.race_distance)
	var out: Array[Car] = finish_order.duplicate()
	out.append_array(rest)
	return out


func _check_end(dt: float) -> void:
	if state == "done":
		return
	var waiting_for: Array = humans if not humans.is_empty() else cars
	var all_in := waiting_for.all(func(c): return c.finished)
	if all_in and end_timer < 0.0:
		end_timer = FINISH_WAIT if finish_order.size() < cars.size() else 1.5
	if end_timer >= 0.0:
		end_timer -= dt
		if end_timer <= 0.0 or finish_order.size() == cars.size():
			_end()
	elif clock > laps * 150.0:
		_end()


func _end() -> void:
	state = "done"
	var order: Array[Driver] = []
	for c in ranking():
		c.driver.best_lap = c.best_lap
		c.driver.last_hits = c.wrecks_caused
		c.driver.last_wrecks = c.wrecks
		if c.driver.human:
			c.driver.damage = c.damage
		order.append(c.driver)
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
	track.update_prop_depth(camera.global_position)
	for car in humans:
		if car in dropped and not car.finished:
			car.offscreen_time += dt
			if car.offscreen_time > OFFSCREEN_LIMIT:
				# Tries again next tick if there is no fair spot yet (gap, gate or train there).
				var target := catch_up_target(car, camera.targets.filter(func(c): return not (c in dropped)))
				if target != null and car.respawn_behind(target, CATCH_UP_GAP):
					car.offscreen_time = 0.0
		else:
			car.offscreen_time = 0.0


## The car a laggard is put behind: the last kept car that is far enough ahead of it, so the move never takes
## it backwards (the leading group can include a car behind a dropped one).
static func catch_up_target(car: Car, kept: Array) -> Car:
	var best: Car = null
	for c in kept:
		if c != car and c.race_distance - CATCH_UP_GAP > car.race_distance:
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
		track.add_patch("oil", car.global_position - car.forward() * (car.size.y * 0.5 + 16.0), 15.0, 14.0)
		return
	var w := Weapon.new()
	_weapon_layer.add_child(w)
	w.setup(kind, car, self)
	weapons.append(w)


func explode(pos: Vector2, radius: float, dmg: float, by: Car, spin: bool) -> void:
	_add_fx("boom", pos, Vector2.ZERO, 0.45, 1.0, 2.2, Color.WHITE)
	_sound("boom", pos)
	for car in cars:
		if not car.active() or car.airborne > 0.0:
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


func puff(pos: Vector2, c: Color) -> void:
	if headless or fx.size() > 220:
		return
	_add_fx("puff", pos, Vector2(randf_range(-8, 8), randf_range(-8, 8)), 0.5, 0.6, 1.6, c)


func dust(pos: Vector2, forward: Vector2, velocity: Vector2, size: Vector2, surface: String) -> void:
	if headless or fx.size() >= 218:
		return
	var color := Color("d6bd91")
	if surface in ["snow", "packed_snow"]:
		color = Color("d9e5e8")
	elif surface == "grass":
		color = Color("a89569")
	color.a = 0.68
	var side := forward.orthogonal()
	for sign_side in [-1.0, 1.0]:
		var origin: Vector2 = pos - forward * size.y * 0.48 + side * size.x * 0.32 * sign_side
		var drift := velocity * 0.12 - forward * randf_range(14.0, 28.0) + side * randf_range(-20.0, 20.0)
		_add_fx("puff", origin, drift, randf_range(0.9, 1.2), 1.0, randf_range(3.5, 4.5), color)


func _add_fx(tex_name: String, pos: Vector2, vel: Vector2, life: float, s0: float, s1: float, c: Color) -> void:
	if headless:
		return
	var s := Sprite2D.new()
	s.texture = Art.tex(tex_name)
	s.position = pos
	s.modulate = c
	s.rotation = randf() * TAU
	var base := (10.0 if tex_name == "puff" else 34.0) / maxf(s.texture.get_size().x, 1.0)
	s.scale = Vector2.ONE * base * s0
	_fx_layer.add_child(s)
	fx.append({"node": s, "vel": vel, "life": life, "max": life, "s0": s0 * base, "s1": s1 * base, "a": c.a})


func _step_fx(dt: float) -> void:
	for i in range(fx.size() - 1, -1, -1):
		var f := fx[i]
		f.life -= dt
		var s: Sprite2D = f.node
		if f.life <= 0.0:
			s.queue_free()
			fx.remove_at(i)
			continue
		var t: float = 1.0 - f.life / f.max
		s.position += f.vel * dt
		s.scale = Vector2.ONE * lerpf(f.s0, f.s1, t)
		s.modulate.a = f.a * (1.0 - t)


func _on_wrecked(car: Car, by: Car) -> void:
	_add_fx("boom", car.global_position, Vector2.ZERO, 0.7, 1.2, 3.0, Color.WHITE)
	_sound("splash" if car.surface == "gap" else "wreck", car.global_position)
	if car.driver.human:
		Devices.rumble(car.driver.device, 0.8, 1.0, 0.6)
	if hud != null and (car.driver.human or (by != null and by.driver.human)):
		hud.message("%s WRECKED%s" % [car.driver.label(), "" if by == null else " BY " + by.driver.label()], car.driver.color)


func _on_fired(car: Car, kind: String) -> void:
	match kind:
		"rocket", "homing": _sound("rocket", car.global_position, -4.0)
		"mine", "oil": _sound("mine", car.global_position)
		"boost": _sound("boost", car.global_position, -2.0)
		"drift": _sound("skid", car.global_position, -8.0)
		"drift_boost": _sound("boost", car.global_position, -6.0)


## A sound for something in the world: quieter when it happens off screen, silent in tests and attract mode.
func _sound(name: String, pos: Vector2, db := 0.0) -> void:
	if headless or attract or camera == null:
		return
	var seen := camera.visible_rect().grow(40.0).has_point(pos)
	Sfx.play(name, db + (0.0 if seen else -12.0), randf_range(0.93, 1.07))


func _exit_tree() -> void:
	if not headless and not attract:
		Sfx.engines_stop()


func _on_bumped(car: Car, strength: float) -> void:
	if strength > 110.0:
		_sound("bump", car.global_position, -6.0)
	if car.driver.human:
		Devices.rumble(car.driver.device, clampf(strength / 300.0, 0.1, 0.6), 0.0, 0.12)
