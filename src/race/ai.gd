class_name AIDriver
extends RefCounted
## Computer driver: follows the centre line with its own lane, slows for bends, reverses out of trouble,
## and uses weapons when a rival is lined up. Deterministic (own seeded RNG) so races replay the same.

var rng := RandomNumberGenerator.new()
var stuck_time := 0.0
var reverse_time := 0.0
var fire_wait := 1.5
var lane := 0.0
var swerve := 0.0

## Computer drivers this good drift through long bends to earn the boost, as a player would.
const DRIFT_SKILL := 0.9
const DRIFT_BEND := 0.45      ## how sharp the bend ahead must be to start a drift
const DRIFT_EXIT_BEND := 0.18 ## let go once the road ahead straightens out
## After the finish: the share of its top speed a car cruises at on its cool-down lap (the car coasts down to it).
const COOL_DOWN_THROTTLE := 0.55


func _init(seed_value: int, preferred_lane: float) -> void:
	rng.seed = seed_value
	lane = preferred_lane


func think(car: Car, cars: Array, dt: float) -> void:
	var c := car.controls
	var held_drift := c.drift
	c.clear()
	if not car.active() or car.airborne > 0.0:
		c.throttle = 1.0
		c.drift = car.drift_dir != 0 and held_drift
		return
	var t := car.track
	var spd := car.speed()
	var look := look_ahead(spd)
	var ahead := car.offset + look
	var tan_now := t.tangent_at(car.offset + 20.0)
	var bend := bend_ahead(t, car.offset, spd)
	var want := line(lane, bend) + swerve
	var racing := not car.finished
	if racing and car.level == 0 and car.alternate_route == null and car.driver.ammo.rocket + car.driver.ammo.homing <= 1:
		want = car.race.pickups.resupply_lane(car.offset, t.length, look + 85.0, want, car.driver.ammo)
	# Boost pad ahead: bolder drivers take its line.
	if racing and car.driver.aggression > 0.5:
		var pad := t.pad_ahead(car.offset, look + 160.0, car.level)
		if not pad.is_empty():
			want = clampf(pad.lat / t.half_width_at(ahead), -0.7, 0.7)
	want = t.gate_lane_ahead(car.offset, look + 180.0, want)
	var n := Vector2(-tan_now.y, tan_now.x)
	var target := t.point_at(ahead) + Vector2(-t.tangent_at(ahead).y, t.tangent_at(ahead).x) * want * t.half_width_at(ahead)
	var alternate := _alternate_target(car, look)
	if alternate.is_finite():
		target = alternate
		bend = tan_now.angle_to(car.global_position.direction_to(target))
	var jump := t.drop_jump_ahead(car.offset, look + 95.0)
	if not jump.is_empty():
		target = t.point_at(ahead)
		bend = 0.0   # line up the deck before taking off, with no drift
	var to := target - car.global_position
	var diff := car.drive_forward().angle_to(to)
	if reverse_time > 0.0:
		reverse_time -= dt
		c.brake = 1.0
		c.steer = -signf(diff)
		c.drift = car.drift_dir != 0 and held_drift
		return
	c.steer = clampf(diff * 2.8, -1.0, 1.0)
	# Speed for the bend ahead; slippery surfaces want more care. Full speed for jumps.
	var grip_k: float = car.surface_handling().grip
	var corner := lerpf(car.max_speed * 1.05, 105.0, clampf(absf(bend) / 1.25, 0.0, 1.0))
	corner *= lerpf(0.75, 1.0, clampf(grip_k, 0.0, 1.0))
	var gap := t.gap_ahead(car.offset, 260.0)
	if gap:
		corner = car.max_speed * 2.0
	# Traffic coming on the other road of a crossing: careful drivers ease off, hot-heads go for the gap.
	if t.busy_crossing_ahead(car.offset, 90.0 + maxf(spd, 0.0) * 0.6) >= 0.0:
		corner = minf(corner, car.max_speed * lerpf(0.55, 1.0, clampf(car.driver.aggression, 0.0, 1.0)))
	# Closed gate or train ahead: stop short of it.
	var braking_distance := 150.0 + maxf(spd, 0.0) * 0.7
	var stop := t.stop_ahead(car.offset, braking_distance)
	if car.alternate_route != null:
		stop = t.route_stop_ahead(car.alternate_route, car.global_position, braking_distance)
	var waiting := false
	if stop >= 0.0:
		corner = minf(corner, maxf(0.0, (stop - 40.0) * 2.4))
		waiting = corner < 20.0
	if waiting:
		c.brake = 1.0 if spd > 4.0 else 0.0
	elif car.drift_dir != 0 and spd <= corner + 45.0:
		c.throttle = 1.0   # keep pulling through the bend without braking out of the drift
	elif spd > corner + 12.0:
		c.brake = clampf((spd - corner) / 90.0, 0.25, 1.0)
	elif racing or gap:
		c.throttle = 1.0
	else:
		c.throttle = COOL_DOWN_THROTTLE   # a target speed: the car coasts down to it, then holds it
	# Don't sit behind a slower car: move over. Cars on their cool-down lap are no obstacle, and once
	# finished a car neither overtakes, drifts nor fires.
	swerve = move_toward(swerve, 0.0, dt * 0.5)
	if racing:
		for o in cars:
			if o == car or not o.active() or o.finished or o.level != car.level or o.airborne > 0.0:
				continue
			var rel: Vector2 = o.global_position - car.global_position
			var fwd_d := rel.dot(car.forward())
			var side := rel.dot(n)
			if fwd_d > 0.0 and fwd_d < 46.0 and absf(side) < 16.0 and o.speed() < spd:
				swerve = clampf(swerve - signf(side + 0.01) * dt * 2.5, -0.5, 0.5)
		_drift(car, bend, waiting, held_drift)
		_weapons(car, cars, dt, absf(bend))
	# Stuck against something: back out.
	if absf(spd) < 14.0 and car.race.racing() and not waiting:
		stuck_time += dt
	else:
		stuck_time = 0.0
	if stuck_time > 1.1:
		stuck_time = 0.0
		reverse_time = 0.7
	# An easy driver keeps to its pace, except just before a gap or a jump, which it takes flat out to clear it.
	if car.driver.pace < 1.0 and not t.gap_ahead(car.offset, 260.0):
		c.throttle = minf(c.throttle, car.driver.pace)


func _alternate_target(car: Car, look: float) -> Vector2:
	var route := car.alternate_route
	if route != null:
		var distance := route.along(car.global_position) + look
		if distance >= route.length:
			return car.track.point_at(route.exit + distance - route.length)
		return route.start + route.direction * distance
	if car.level > 0 or car.driver.aggression < 0.66:
		return Vector2.INF
	for option in car.track.alternate_routes:
		# Wrap so an entry just past the start/finish reads as just ahead, not a whole lap away.
		var to_entry := wrapf(option.entry - car.offset, -car.track.length * 0.5, car.track.length * 0.5)
		if to_entry >= look or to_entry < -100.0:
			continue
		var gate_distance: float = maxf(to_entry, 0.0) + option.length * option.gate_fraction
		if car.track.route_entry_open(option, gate_distance / maxf(car.speed(), 100.0) + 0.45):
			return option.start + option.direction * clampf(look - to_entry, 0.0, option.length)
	return Vector2.INF


## How far ahead of itself a driver at `speed` aims.
static func look_ahead(speed: float) -> float:
	return 34.0 + maxf(speed, 0.0) * 0.4


## How sharply the road ahead turns (radians, signed) for a driver at `offset` going at `speed`.
static func bend_ahead(t: Track, offset: float, speed: float) -> float:
	var far := offset + look_ahead(speed) + 50.0 + maxf(speed, 0.0) * 0.45
	return t.tangent_at(offset + 20.0).angle_to(t.tangent_at(far))


## The racing line, as the share of the half-width a driver keeping to `lane` aims for with `bend` ahead: the
## inside of a bend, or its own lane on a straight. The rubber laid on the road follows it too (tyre_marks.gd).
static func line(lane: float, bend: float) -> float:
	return clampf(lane - signf(bend) * clampf(absf(bend) * 0.9, 0.0, 0.55), -0.6, 0.6)


func _drift(car: Car, bend: float, waiting: bool, held: bool) -> void:
	var c := car.controls
	if car.driver.skill < DRIFT_SKILL or waiting or c.brake > 0.0:
		return
	# Read c.steer as the requested share of the base turn rate. Find the stick position that gives that
	# turn within the range of the drift arc.
	var dir := car.drift_dir if car.drift_dir != 0 else int(signf(bend))
	var want := c.steer * dir
	if car.drift_dir == 0:
		if held or absf(bend) < DRIFT_BEND or want < Car.DRIFT_TURN_WIDE or car.speed() < Car.DRIFT_START_SPEED + 20.0:
			return
	elif absf(bend) < DRIFT_EXIT_BEND or signf(bend) != dir or want < Car.DRIFT_TURN_WIDE - 0.1:
		return   # the road straightens or turns back: let go and take the boost
	c.drift = true
	if car.drift_dir == 0:
		c.steer = dir * maxf(want, Car.DRIFT_START_STEER)
	else:
		var into := inverse_lerp(Car.DRIFT_TURN_NEUTRAL, Car.DRIFT_TURN_TIGHT, want) if want >= Car.DRIFT_TURN_NEUTRAL \
			else -inverse_lerp(Car.DRIFT_TURN_NEUTRAL, Car.DRIFT_TURN_WIDE, want)
		c.steer = clampf(into, -1.0, 1.0) * dir


func _weapons(car: Car, cars: Array, dt: float, bend: float) -> void:
	var c := car.controls
	fire_wait -= dt
	if fire_wait > 0.0 or not car.race.racing():
		return
	var ammo: Dictionary = car.driver.ammo
	for o in cars:
		if o == car or not o.active() or o.finished or o.level != car.level or o.airborne > 0.0:
			continue
		var rel: Vector2 = o.global_position - car.global_position
		var dist := rel.length()
		var ang := absf(car.forward().angle_to(rel))
		if dist < 240.0 and ang < 0.12 and (ammo.rocket > 0 or ammo.homing > 0):
			c.fire_front = true
			fire_wait = rng.randf_range(1.2, 3.5) / maxf(car.driver.aggression, 0.2)
			return
		if dist < 90.0 and ang > PI - 0.35 and (ammo.mine > 0 or ammo.oil > 0):
			c.fire_rear = true
			fire_wait = rng.randf_range(1.5, 4.0) / maxf(car.driver.aggression, 0.2)
			return
	if ammo.boost > 0 and bend < 0.15 and car.speed() > car.max_speed * 0.8 and rng.randf() < 0.01:
		c.item = true
		fire_wait = 2.0
