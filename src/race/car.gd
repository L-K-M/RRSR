class_name Car
extends CharacterBody2D
## One car on the track: arcade handling, collisions, damage, jumps, weapons.
## The race calls step() once per physics tick, in a fixed order, so races replay the same way.

signal wrecked(car: Car, by: Car)
signal fired(car: Car, kind: String)
signal bumped(car: Car, strength: float)

const WALL_LAYER := 1
const CAR_LAYER := 2
## Cars on a bridge (level 1) only meet the bridge rails and each other, never the road below.
const BRIDGE_WALL_LAYER := 3
const BRIDGE_CAR_LAYER := 4
const AIR_TIME_MAX := 0.9
const LANDING_BOOST := 0.65
const LANDING_ALIGNMENT := 0.94    ## within about 20 degrees of the direction of the road
const WRECK_TIME := 3.0
const RESPAWN_DAMAGE := 45.0       ## a wrecked car comes back patched up to this much damage
const REVERSE_SPEED := 90.0
const BRAKE_DECEL := 520.0
const STEER_FADE_START := 100.0
const STEER_FADE_END := 280.0
const STEER_FAST_SCALE := 0.55
## Drifting: hold the drift control while steering at speed. The car holds a sliding arc in that direction
## (steering into it tightens the arc, steering out widens it), and the longer the slide, the hotter the
## sparks. Letting go of the control at a spark tier gives a short boost; braking or slowing ends it for nothing.
const DRIFT_START_SPEED := 120.0
const DRIFT_KEEP_SPEED := 85.0
const DRIFT_START_STEER := 0.35
const DRIFT_TURN_WIDE := 0.10     ## arc turn rate relative to the base steering rate
const DRIFT_TURN_NEUTRAL := 0.52
const DRIFT_TURN_TIGHT := 0.82
const DRIFT_TIERS: Array[float] = [0.55, 1.5, 2.4]      ## seconds of charge for each spark tier
const DRIFT_BOOSTS: Array[float] = [0.45, 0.85, 1.3]    ## boost seconds for each tier
const DRIFT_BOOST_SPEED := 1.2
const DRIFT_BOOST_ACCEL := 4.0
const DRIFT_YAW := 0.48           ## radians the nose points inward from the driving line
const DRIFT_YAW_RATE := 3.8
const DRIFT_HOP := 0.15
const DRIFT_HOP_HEIGHT := 9.0
const JUMP_HEIGHT := 24.0
const CREST_GRAVITY := 480.0       ## world pixels/s² of vertical free fall
const GRADE_GRAVITY := 205.0       ## longitudinal arcade gravity, tuned against engine acceleration
const GRADE_SPEED_BIAS := 0.38    ## grade also affects the engine's full-throttle equilibrium
const DUST_MIN_SPEED := 45.0
const DUST_INTERVAL_SLOW := 0.16
const DUST_INTERVAL_FAST := 0.06
const IMPACT_FX_SPEED := 110.0
const FINISHED_ALPHA := 0.6        ## how solid a car on its cool-down lap is drawn: out of the race
const WRONG_WAY_SPEED := 25.0   ## rolling against the road faster than this counts as going the wrong way
const WRONG_WAY_TIME := 1.0     ## ...once it has gone on this long: a spin or a reverse out of a wall does not

var driver: Driver
var race: Node            ## Race (untyped to avoid a cycle)
var track: Track
var controls := Controls.new()
var _prev := Controls.new()
var _hold_inputs := false  ## set by hold_inputs(): the next step takes what is held as old

# Tuned values for this car (model + parts)
var max_speed := 300.0
var accel := 250.0
var grip := 7.0
var steer_rate := 3.3
var armour := 1.0
var size := Vector2(16, 26)
var mass := 1.0           ## collisions: heavier cars push lighter ones and take less damage from them
var offroad := 0.0        ## 0 … 1: how much less rough ground (dirt, grass, sand, snow, water) slows the car

# State
var heading := 0.0        ## radians, 0 = nose up (-y)
var damage := 0.0         ## 0 … 100
var offset := 0.0         ## distance along the centre line
var lateral := 0.0        ## signed distance from the centre line
var race_distance := 0.0  ## unwrapped track position (laps * length + offset)
var _line_up_shift := 0.0  ## distance added or removed by Knockout line-ups
var lap := 0
var lap_start := 0.0
var lap_timed := true     ## false after a catch-up move: the lap was not all driven, so it is not timed
var last_lap := 0.0       ## seconds of the last fully driven lap (0 before the first)
var best_lap := 0.0
var launch_start := false       ## earned the standing-start bonus
var _launch_ready := false
## Past the line for the last time: the race drives the car round a cool-down lap (Race.step), and it touches
## only the walls, so it is no obstacle to the cars still racing and nothing hits it.
var finished := false:
	set(value):
		finished = value
		_set_layers()
		if _model != null:
			_model.modulate.a = FINISHED_ALPHA if value else 1.0
var finish_time := 0.0
var prev_distance := 0.0   ## race_distance at the start of the current step (Race sets it; see Race._crossing_time)
var has_prev := false     ## prev_distance belongs to the step being counted
var moved_by_teleport := false   ## put somewhere else during the current step: that is not a distance driven
var place := 0
var alternate_route: AlternateRoute
var airborne := 0.0
var _over_crest := false
var _ramp_touchdown := false   ## a ramp flight ended this tick; land after _move() has advanced the car
var _altitude := 0.0              ## absolute height in crest flight
var _vertical_speed := 0.0
var level := 0            ## 0 on the ground, 1 on a bridge (Track.level_at)
var air_total := 0.0
var wreck_timer := 0.0
var boost_timer := 0.0
var _on_pad := false      ## on a boost pad last step: a pad counts and sounds once each time a car drives onto it
var spin_timer := 0.0
var fire_cooldown := 0.0
var surface := "asphalt"
var off_track := false    ## beyond the verge in the runoff (not on an unpaved section): slow going
var last_hit_by: Car = null
var last_hit_at := -INF
var hits := 0
var wrecks_caused := 0
var wrecks := 0           ## times this car was wrecked
var offscreen_time := 0.0
var rounds := 0           ## Knockout: rounds won
## Knockout: out of the current round. The car is off the road, hidden and inert until the next round's line-up.
var knocked_out := false:
	set(value):
		knocked_out = value
		visible = not value
		_set_layers()
var wrong_way_time := 0.0  ## seconds spent rolling against the road; for the HUD only, it never feeds back into the race
var drift_dir := 0        ## -1 drifting left, 1 drifting right, 0 not drifting
var drift_charge := 0.0   ## seconds of charge in this drift
var drift_boost := 0.0    ## seconds of drift boost left
var drift_boosts := 0     ## drift boosts earned this race
var _drift_hop := 0.0
var _drift_yaw := 0.0
var _drift_used := false
var _drift_released_in_air := false

var _model: CarModel
var sparks: Node2D
var smoke_timer := 0.0
var dust_timer := 0.0


func setup(d: Driver, t: Track, r: Node) -> void:
	driver = d
	track = t
	race = r
	damage = d.damage
	var c: Dictionary = Cars.get_car(d.model)
	max_speed = c.speed * (1.0 + Catalog.PARTS.engine.gain * d.parts.engine)
	accel = c.accel * (1.0 + Catalog.PARTS.turbo.gain * d.parts.turbo)
	grip = c.grip * (1.0 + Catalog.PARTS.tyres.gain * d.parts.tyres)
	steer_rate = c.steer
	armour = c.armour * (1.0 + Catalog.PARTS.armour.gain * d.parts.armour)
	size = c.size
	mass = c.mass
	offroad = c.offroad
	if not d.human:
		max_speed *= d.skill
		accel *= lerpf(0.9, 1.0, d.skill)
	_set_layers()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size * Vector2(0.9, 0.92)
	shape.shape = rect
	add_child(shape)
	if race == null or not race.headless:
		sparks = Node2D.new()
		sparks.draw.connect(_draw_sparks)
		add_child(sparks)
		_model = CarModel.new()
		_model.setup(c, d.color)
		_model.pose(rotation, 0.0)
		add_child(_model)


## Put the car at `pos`. Pass the track offset `o` when it is known: at a crossing the position alone does not
## say which stretch of road the car is on.
func place_at(pos: Vector2, h: float, o := NAN) -> void:
	global_position = pos
	_reset_flight()
	heading = h
	rotation = h
	velocity = Vector2.ZERO
	alternate_route = null
	offset = track.offset_of(pos) if is_nan(o) else fposmod(o, track.length)
	lateral = track.lateral_of(pos, offset)
	drift_dir = 0
	drift_charge = 0.0
	drift_boost = 0.0
	_drift_hop = 0.0
	_drift_yaw = 0.0
	_drift_used = false
	_drift_released_in_air = false
	_on_pad = false   # a car put onto a pad arrives on it, like one that drives onto it
	wrong_way_time = 0.0
	moved_by_teleport = true
	level = track.level_at(offset)
	_set_layers()
	_update_pose()


## Collision layers for the car's state and level: wrecked cars touch nothing, cars in the air or on their
## cool-down lap only walls (cars on the ground pass under or through them), others walls and cars of their
## own level.
func _set_layers() -> void:
	var wall := BRIDGE_WALL_LAYER if level > 0 else WALL_LAYER
	var cars := BRIDGE_CAR_LAYER if level > 0 else CAR_LAYER
	if wreck_timer > 0.0 or knocked_out:
		collision_layer = 0
		collision_mask = 0
	elif airborne > 0.0 or finished:
		collision_layer = 0
		collision_mask = 1 << (wall - 1)
	else:
		collision_layer = 1 << (cars - 1)
		collision_mask = (1 << (wall - 1)) | (1 << (cars - 1))
	z_index = Track.DECK_Z + 1 if level > 0 else 0


func forward() -> Vector2:
	return Vector2.UP.rotated(heading)


## The steering axis follows the arc while the chassis points into the slide.
func drive_forward() -> Vector2:
	return Vector2.UP.rotated(heading - _drift_yaw)


## Ground position of the rear tyres.
func rear_wheels() -> PackedVector2Array:
	var wheels := PackedVector2Array()
	for side in [-1.0, 1.0]:
		var at := Vector2(side * size.x * TyreMarks.WHEEL_SPAN, size.y * TyreMarks.WHEEL_BACK)
		wheels.append(global_position + at.rotated(rotation))
	return wheels


func speed() -> float:
	return velocity.dot(drive_forward())


func active() -> bool:
	return wreck_timer <= 0.0 and not knocked_out


## True while the car has been rolling against the direction of its road for more than a second.
func wrong_way() -> bool:
	return wrong_way_time > WRONG_WAY_TIME


## Whether `now` is a new personal best lap given the previous best `prev` (0: none yet).
static func is_new_best(prev: float, now: float) -> bool:
	return now > 0.0 and (prev <= 0.0 or now < prev - 0.0001)


## The last red sample decides eligibility. Holding gas through the lights is a normal start.
func sample_start(race_clock: float, auto_gas: bool) -> void:
	if race_clock < 0.0:
		_launch_ready = controls.throttle < 0.15 and (not auto_gas or controls.brake > 0.05)
		return
	if not _launch_ready or controls.throttle < 0.55 or controls.brake > 0.05:
		return
	_launch_ready = false
	launch_start = true
	velocity += forward() * max_speed * 0.23
	fired.emit(self, "boost")


func step(dt: float) -> void:
	if knocked_out:
		_prev.copy_from(controls)
		return
	if _hold_inputs:
		_hold_inputs = false
		_prev.copy_from(controls)
	_count_down(dt)
	if wreck_timer > 0.0:
		wreck_timer -= dt
		if wreck_timer <= 0.0:
			_respawn()
		# Keep the edge state in step with what is held: a button pressed while the car is
		# down must not read as a fresh press on the first step after the respawn.
		_prev.copy_from(controls)
		return
	_handle_weapons()
	_drive(dt)
	_move(dt)
	var was_grounded := airborne <= 0.0
	_track_progress()
	if was_grounded:
		_try_crest_takeoff(dt)
	_update_visuals(dt)
	_prev.copy_from(controls)


## Per-step timers. A drift boost earned during a turbo waits for the turbo to run out: the turbo's speed wins
## while both are on, so counting both down together would waste the drift boost.
func _count_down(dt: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - dt)
	boost_timer = maxf(0.0, boost_timer - dt)
	if boost_timer <= 0.0:
		drift_boost = maxf(0.0, drift_boost - dt)
	_drift_hop = maxf(0.0, _drift_hop - dt)
	spin_timer = maxf(0.0, spin_timer - dt)


func _drive(dt: float) -> void:
	var c := controls
	if not c.drift:
		_drift_used = false
	if airborne > 0.0:
		if drift_dir != 0 and not c.drift:
			_drift_released_in_air = true
		if _over_crest:
			_altitude += (_vertical_speed - 0.5 * CREST_GRAVITY * dt) * dt
			_vertical_speed -= CREST_GRAVITY * dt
		else:
			airborne -= dt
			if airborne <= 0.0:
				# Touch down in _track_progress(), after this tick's movement, so a jump that
				# reaches the far bank this tick is not splashed against the water behind it.
				airborne = 0.0
				_ramp_touchdown = true
		return
	var vf := speed()
	_update_drift(dt, vf)
	var s := surface_handling()
	var top: float = max_speed * s.speed * (1.0 - 0.3 * clampf((damage - 40.0) / 60.0, 0.0, 1.0))
	var boost_accel := 1.0
	if boost_timer > 0.0:
		top *= 1.35
		boost_accel = 1.6
	elif drift_boost > 0.0:
		top *= DRIFT_BOOST_SPEED
		boost_accel = DRIFT_BOOST_ACCEL
	var grade := Vector2.ZERO
	var tyre_load := 1.0
	if track != null:
		grade = track.road_relief.gradient_at(global_position)
		tyre_load = clampf(1.0 + track.road_relief.vertical_acceleration(global_position, velocity) / CREST_GRAVITY, 0.0, 1.0)
	top *= clampf(1.0 - grade.dot(drive_forward()) * GRADE_SPEED_BIAS, 0.7, 1.25)
	var grip_now: float = grip * s.grip * lerpf(0.25, 1.0, tyre_load)
	var speed_k := clampf(absf(vf) / 70.0, 0.0, 1.0) * lerpf(1.0, 0.8, clampf(absf(vf) / max_speed, 0.0, 1.0))
	var base_turn := steer_rate * speed_k * lerpf(0.38, 1.0, tyre_load)
	var turn: float
	if drift_dir != 0:
		var into := c.steer * drift_dir
		var arc := lerpf(DRIFT_TURN_NEUTRAL, DRIFT_TURN_WIDE, -into) if into < 0.0 \
			else lerpf(DRIFT_TURN_NEUTRAL, DRIFT_TURN_TIGHT, into)
		turn = drift_dir * base_turn * arc
	else:
		# Grip turns open up as forward speed rises. Slow down or drift to hold a tighter line.
		var road_scale := lerpf(1.0, STEER_FAST_SCALE, smoothstep(STEER_FADE_START, STEER_FADE_END, vf))
		turn = c.steer * base_turn * road_scale * (1.0 if vf >= -5.0 else -1.0)
	if spin_timer > 0.0:
		turn = 9.0
	var old_yaw := _drift_yaw
	_drift_yaw = move_toward(old_yaw, DRIFT_YAW * drift_dir, dt * DRIFT_YAW_RATE)
	heading = wrapf(heading + turn * dt + _drift_yaw - old_yaw, -PI, PI)
	if drift_dir != 0:
		# Carry speed around the drift arc. Slippery ground leaves more of the old momentum.
		velocity = velocity.rotated(turn * dt * lerpf(0.6, 1.0, s.grip))
	var fwd := drive_forward()
	var right := fwd.orthogonal() * -1.0
	vf = velocity.dot(fwd)
	var vl := velocity.dot(right)
	# Engine, brakes, drag.
	var gas := c.throttle
	if boost_accel > 1.0:
		gas = 1.0
	if c.brake > 0.05 and vf > 8.0:
		vf = move_toward(vf, 0.0, BRAKE_DECEL * c.brake * dt)
	elif c.brake > 0.05:
		vf = move_toward(vf, -REVERSE_SPEED * c.brake, accel * 0.6 * dt)
	elif gas > 0.01:
		var target := top * gas
		if vf < target:
			var a := accel * boost_accel
			vf = move_toward(vf, target, a * (1.0 - 0.55 * clampf(vf / top, 0.0, 1.0)) * dt)
		else:
			vf = move_toward(vf, target, s.drag * dt)
	else:
		vf = move_toward(vf, 0.0, (s.drag + 40.0) * dt)
	if vf > top:
		vf = move_toward(vf, top, (s.drag * 2.0 + 60.0) * dt)
	# Sideways grip: low grip (ice, oil) lets the car slide.
	vl *= exp(-grip_now * dt)
	# Tyres and rolling resistance hold a stationary car. At speed gravity
	# acts along the actual line of travel, including when reversing.
	var grade_pull := -GRADE_GRAVITY * grade.dot(fwd) / (1.0 + grade.length_squared())
	vf += grade_pull * smoothstep(0.0, 25.0, absf(vf)) * dt
	velocity = fwd * vf + right * vl
	if track != null and track.crosswind != 0.0:
		velocity += track.tangent_at(offset).orthogonal() * track.gust() * track.crosswind * dt


## Start, charge, cash in or drop a drift. Called each tick on the ground, before steering.
func _update_drift(dt: float, vf: float) -> void:
	var c := controls
	if drift_dir == 0:
		if c.drift and not _drift_used and absf(c.steer) >= DRIFT_START_STEER \
				and vf >= DRIFT_START_SPEED and c.brake < 0.05 \
				and spin_timer <= 0.0 and not finished:
			drift_dir = 1 if c.steer > 0.0 else -1
			_drift_used = true
			_drift_hop = DRIFT_HOP
			fired.emit(self, "drift")
		return
	if spin_timer > 0.0 or finished:
		end_drift(false)
		return
	# A release already made in the air is settled on landing, even if the player is now braking.
	if _drift_released_in_air:
		end_drift(true)
		return
	if c.brake >= 0.05 or vf < DRIFT_KEEP_SPEED:
		end_drift(false)
		return
	if not c.drift:
		end_drift(true)
		return
	# Steering into the slide charges faster; loose ground charges slower.
	var into := (c.steer * drift_dir + 1.0) * 0.5
	var rough: bool = Track.SURFACES.get(surface, Track.SURFACES.asphalt).get("rough", false)
	drift_charge += dt * lerpf(0.6, 1.25, into) * (0.6 if rough else 1.0)


## The spark tier reached in this drift: 0 (none yet) to 3.
func drift_tier() -> int:
	var tier := 0
	for t in DRIFT_TIERS:
		if drift_charge >= t:
			tier += 1
	return tier


## Stop drifting; with `cash_in`, a reached spark tier turns into a boost.
func end_drift(cash_in: bool) -> void:
	if drift_dir == 0:
		return
	var tier := drift_tier()
	drift_dir = 0
	drift_charge = 0.0
	_drift_released_in_air = false
	if cash_in and tier > 0:
		drift_boost = maxf(drift_boost, DRIFT_BOOSTS[tier - 1])
		drift_boosts += 1
		fired.emit(self, "drift_boost")


## The surface under the car as this car feels it: off-road cars lose less on rough ground. Off the track (in the
## runoff beyond the verge) every car is slow, off-road cars less so.
func surface_handling() -> Dictionary:
	var s := _ground_handling()
	if not off_track:
		return s
	return {
		"speed": minf(s.speed, lerpf(Track.OFF_TRACK_SPEED, Track.OFF_TRACK_SPEED_OFFROAD, offroad)),
		"grip": s.grip,
		"drag": maxf(s.drag, lerpf(Track.OFF_TRACK_DRAG, Track.OFF_TRACK_DRAG_OFFROAD, offroad)),
	}


func _ground_handling() -> Dictionary:
	var s: Dictionary = Track.SURFACES.get(surface, Track.SURFACES.asphalt)
	if surface in ["dirt", "sand"]:
		return {
			"speed": s.speed - (1.0 - offroad) * 0.09,
			"grip": lerpf(s.grip, 0.7, offroad * 0.55),
			"drag": s.drag + (1.0 - offroad) * 10.0,
		}
	if offroad <= 0.0 or not s.get("rough", false):
		return s
	var asphalt: Dictionary = Track.SURFACES.asphalt
	return {
		"speed": lerpf(s.speed, asphalt.speed, offroad * 0.6),
		"grip": lerpf(s.grip, asphalt.grip, offroad * 0.45),
		"drag": lerpf(s.drag, asphalt.drag, offroad * 0.6),
	}


func _move(dt: float) -> void:
	var motion := velocity * dt
	for i in 3:
		var col := move_and_collide(motion)
		if col == null:
			break
		var n := col.get_normal()
		var other := col.get_collider()
		if other is Car:
			_hit_car(other as Car, n)
		else:
			_hit_wall(n)
		motion = col.get_remainder().slide(n)
		if motion.length() < 0.01:
			break
	rotation = heading


func _hit_wall(n: Vector2) -> void:
	var vn := velocity.dot(n)
	if vn >= 0.0:
		return
	velocity -= 1.35 * vn * n
	velocity *= 0.92
	var impact := -vn
	if impact > 70.0:
		end_drift(false)
		take_damage((impact - 70.0) * 0.09, null)
		bumped.emit(self, impact)
	if impact > IMPACT_FX_SPEED and race != null:
		race.impact(global_position, n, impact, surface, level)
	# Glancing hits turn the car along the wall a little.
	var along := n.orthogonal()
	if along.dot(forward()) < 0.0:
		along = -along
	heading = lerp_angle(heading, along.angle() + PI / 2.0, 0.15)


func _hit_car(o: Car, n: Vector2) -> void:
	if not o.active() or o.airborne > 0.0:
		return
	var rel := (velocity - o.velocity).dot(n)
	if rel >= 0.0:
		return
	# Impulse shared by mass: the heavier car is pushed less (equal masses: half each, as before).
	var impact := -rel
	# Decide who drove into whom before the impulse: unequal masses shift both velocities enough to
	# flip the comparison and credit the rammed car with the ram.
	var attacker := velocity.dot(-n) > o.velocity.dot(n)
	var j := -1.4 * rel / (1.0 / mass + 1.0 / o.mass)
	velocity += j / mass * n
	o.velocity -= j / o.mass * n
	if impact > 60.0:
		var base := (impact - 60.0) * 0.06
		# The car that drove into the other one hurts it more (ram plates double that).
		var mine := base * (0.6 if attacker else 1.0)
		var theirs := base * (1.0 if attacker else 0.6)
		# The lighter car suffers more.
		mine *= sqrt(o.mass / mass)
		theirs *= sqrt(mass / o.mass)
		if driver.ram:
			theirs *= 2.0
		if o.driver.ram:
			mine *= 2.0
		take_damage(mine, o)
		o.take_damage(theirs, self)
		bumped.emit(self, impact)
		o.bumped.emit(o, impact)


func take_damage(amount: float, by: Car) -> void:
	if not active() or finished:
		return
	damage += amount / armour
	if by != null and by != self:
		last_hit_by = by
		if race != null:
			last_hit_at = race.clock
	if damage >= 100.0:
		damage = 100.0
		_wreck()


func _wreck() -> void:
	wrecks += 1
	end_drift(false)
	wreck_timer = WRECK_TIME
	wrong_way_time = 0.0
	_reset_flight()
	boost_timer = 0.0
	drift_boost = 0.0
	_set_layers()
	if _model != null:
		_model.modulate = Color(0.35, 0.35, 0.35)
		_update_pose()
	if last_hit_by != null:
		last_hit_by.wrecks_caused += 1
	wrecked.emit(self, last_hit_by)
	velocity = Vector2.ZERO


func _respawn() -> void:
	var old := offset
	var back := track.safe_respawn(fposmod(offset - 70.0, track.length))
	place_at(track.point_at(back), track.heading_at(back), back)
	race_distance += _unwrap(offset - old)
	damage = RESPAWN_DAMAGE
	last_hit_by = null
	last_hit_at = -INF
	_set_layers()
	if _model != null:
		_model.modulate = Color(1.0, 1.0, 1.0, FINISHED_ALPHA if finished else 1.0)


## Put an off-screen laggard back on the road just behind `target` (a car the camera keeps). Returns false,
## and leaves the car where it is, when that spot is in or before a gap, under a gate or on a busy crossing.
func respawn_behind(target: Car, gap: float) -> bool:
	var o := fposmod(target.offset - gap, track.length)
	if not track.respawn_clear(o):
		return false
	place_at(track.point_at(o), track.heading_at(o), o)
	race_distance = target.race_distance - gap
	# Laps skipped this way count as done but are not timed (no fake fastest lap).
	lap = maxi(lap, floori(race_distance / track.length))
	lap_timed = false
	return true


## Put the car on the next round's grid without changing its credited progress.
## An ongoing wreck ends as if the car had respawned.
func line_up(pos: Vector2, h: float, o: float, distance: float) -> void:
	knocked_out = false
	if wreck_timer > 0.0:
		wreck_timer = 0.0
		damage = RESPAWN_DAMAGE
		if _model != null:
			_model.modulate = Color.WHITE
	boost_timer = 0.0
	spin_timer = 0.0
	place_at(pos, h, o)
	_line_up_shift += distance - race_distance
	race_distance = distance
	lap_timed = false
	offscreen_time = 0.0
	last_hit_by = null
	last_hit_at = -INF


## Knockout line-ups change where the car is on the track without counting towards its laps.
func credited_distance() -> float:
	return race_distance - _line_up_shift


## The race distance at which the car has covered `laps` whole laps. Without a line-up this is a multiple of
## the lap length; after one it is as far past it as the line-up moved the car.
func lap_line(laps: int) -> float:
	return laps * track.length + _line_up_shift


## The first painted finish line at or after the credited distance needed to finish.
func finish_distance(laps: int) -> float:
	return (laps + ceilf(snappedf(_line_up_shift, 0.001) / track.length)) * track.length


func _unwrap(delta: float) -> float:
	if delta < -track.length * 0.5:
		return delta + track.length
	if delta > track.length * 0.5:
		return delta - track.length
	return delta


func _reset_flight() -> void:
	airborne = 0.0
	air_total = 0.0
	_over_crest = false
	_ramp_touchdown = false
	_altitude = 0.0
	_vertical_speed = 0.0


## Ramps keep their authored flight. At a natural crest the tyres can only
## push: when following the falling road would need more than gravity, the
## car keeps its vertical momentum until it intersects the surface again.
func _try_crest_takeoff(dt: float) -> void:
	var relief := track.road_relief
	if not active() or airborne > 0.0 or finished or relief.vertical_acceleration(global_position, velocity) >= -CREST_GRAVITY:
		return
	_over_crest = true
	_altitude = relief.height_at(global_position)
	_vertical_speed = relief.gradient_at(global_position).dot(velocity)
	airborne = dt  # Positive until contact; ramp flights count down instead.
	_set_layers()


func launch(strength: float) -> void:
	if airborne > 0.0:
		return
	var jump_scale := clampf(float(track.data.get("jump_scale", 1.0)), 0.5, 1.5) if track != null else 1.0
	air_total = clampf(strength / 420.0, 0.35, AIR_TIME_MAX) * jump_scale
	# The elevated ramp gives more hang time before reaching the lower road.
	if level > 0 and not track.drop_jump_ahead(offset, 22.0).is_empty():
		air_total += 0.28
	airborne = air_total
	_set_layers()


## Returns true when the tyres can interact with features on this road.
func _land() -> bool:
	var landed_from_ramp := not _over_crest
	_over_crest = false
	airborne = 0.0
	if level > 0 and _fall_to_lower_road(track.missed_jump_deck(offset, lateral)):
		return false
	_set_layers()
	if track.is_gap(offset, lateral):
		_splash()
		return false
	if race != null:
		var ground := track.surface_at(global_position, offset, lateral, level)
		race.landing(global_position, velocity, ground, level)
		if landed_from_ramp and race.racing() and not finished and _clean_landing(ground):
			drift_boost = maxf(drift_boost, LANDING_BOOST)
			fired.emit(self, "landing_boost")
	return true


func _clean_landing(ground: String) -> bool:
	return air_total > 0.0 and absf(lateral) + size.x * 0.5 <= track.half_width_at(offset) \
		and not track.ramp_at(offset, lateral) and ground != "oil" and spin_timer <= 0.0 \
		and velocity.length() >= maxf(DRIFT_START_SPEED, max_speed * 0.65) \
		and velocity.normalized().dot(track.tangent_at(offset)) >= LANDING_ALIGNMENT


## The opening belongs to the upper road until the car comes down. Project
## onto the known lower arm, never the nearest unrelated piece of track.
func _fall_to_lower_road(jump: Dictionary) -> bool:
	if jump.is_empty():
		return false
	var lower := track.offset_near(global_position, jump.below)
	var lat := track.lateral_of(global_position, lower)
	var width := track.half_width_at(lower) - size.x * 0.5
	var landing := track.point_at(lower) + track.right_at(lower) * clampf(lat, -width, width)
	var landing_speed := minf(80.0, velocity.length() * 0.55)
	jump.drops += 1
	race_distance -= fposmod(offset - lower, track.length)
	place_at(landing, track.heading_at(lower), lower)
	velocity = track.tangent_at(lower) * landing_speed
	surface = track.surface_at(global_position, offset, lateral)
	off_track = false
	if race != null:
		race.landing(global_position, velocity, surface, level)
	return true


func _splash() -> void:
	surface = "gap"
	if finished:
		# Out of the race, so no wreck to sit out: straight back on the road past the water, as after a wreck.
		var back := track.safe_respawn(fposmod(offset - 70.0, track.length))
		place_at(track.point_at(back), track.heading_at(back), back)
		return
	take_damage(200.0, null)


func _track_progress() -> void:
	var crest_touchdown := _over_crest and _altitude <= track.road_relief.height_at(global_position)
	var ramp_touchdown := _ramp_touchdown
	_ramp_touchdown = false
	var o := track.offset_near(global_position, offset)
	if alternate_route != null:
		if not alternate_route.contains(global_position, AlternateRoute.SHOULDER + 8.0):
			alternate_route = null
		else:
			o = alternate_route.offset_at(global_position)
	elif level == 0 and (airborne <= 0.0 or crest_touchdown):
		alternate_route = track.route_at(global_position, o)
		if alternate_route != null:
			o = alternate_route.offset_at(global_position)
			alternate_route.uses += 1
	var lat := track.lateral_of(global_position, o)
	if alternate_route == null and absf(lat) > track.half_width_at(o) + track.verge + 12.0 and track.near_crossing(offset):
		# Turned or knocked onto the other road of a crossing: follow that one from now on. The switch itself
		# adds no distance, so a race is always the same distance of road driven whichever way a car goes,
		# and a detour that comes back to its own road costs only the time.
		var g := track.offset_of(global_position)
		var g_lat := track.lateral_of(global_position, g)
		if absf(g_lat) < absf(lat) - 8.0:
			offset = g
			o = g
			lat = g_lat
	race_distance += _unwrap(o - offset)
	offset = o
	lateral = lat
	var lv := track.level_at(offset)
	if lv != level:
		level = lv
		_set_layers()
	if (crest_touchdown or ramp_touchdown) and not _land():
		return
	var on_pad := false
	if airborne <= 0.0:
		if level > 0 and _fall_to_lower_road(track.drop_jump_at(offset)):
			return
		surface = track.surface_at(global_position, offset, lateral, level, alternate_route)
		off_track = alternate_route == null and level == 0 and track.off_track(offset, lateral, global_position)
		if surface == "gap":
			_on_pad = false
			_splash()
			return
		on_pad = not finished and track.pad_at(global_position, level)   # a finished car takes no boosts
		if on_pad:
			if not _on_pad:
				track.pad_hits += 1
				fired.emit(self, "boost")
			boost_timer = maxf(boost_timer, Track.PAD_BOOST)
		var ramp := alternate_route == null and track.ramp_at(offset, lateral)
		if ramp and speed() > 110.0:
			launch(speed())
	_on_pad = on_pad


## The next step takes every control already held as old: it fires nothing until it is let go and pressed again.
## The race calls this on resuming, since the key that chose RESUME often fires too (SPACE, L, or K for a mine).
func hold_inputs() -> void:
	_hold_inputs = true


func _handle_weapons() -> void:
	if fire_cooldown > 0.0 or finished or race == null or not race.racing():
		return
	if controls.fire_front and not _prev.fire_front:
		# A rocket is the default forward shot; homing is used only when no rocket is left.
		if driver.ammo.rocket > 0:
			_fire("rocket")
		elif driver.ammo.homing > 0:
			_fire("homing")
	elif controls.fire_rear and not _prev.fire_rear:
		if driver.ammo.mine > 0:
			_fire("mine")
		elif driver.ammo.oil > 0:
			_fire("oil")
	elif controls.item and not _prev.item:
		if driver.ammo.boost > 0 and boost_timer <= 0.0:
			driver.ammo.boost -= 1
			boost_timer = 2.2
			fired.emit(self, "boost")
		elif driver.ammo.homing > 0:
			_fire("homing")
		elif driver.ammo.oil > 0:
			_fire("oil")


func _fire(kind: String) -> void:
	driver.ammo[kind] -= 1
	fire_cooldown = 0.35
	race.spawn_weapon(self, kind)
	fired.emit(self, kind)


## Sparks from the rear wheels while drifting, in the colour of the tier reached: a few grey flecks while
## charging, then blue, orange and violet.
func _draw_sparks() -> void:
	if race != null and race.effects_enabled and not finished and active() and (boost_timer > 0.0 or drift_boost > 0.0):
		_draw_exhaust()
	if drift_dir == 0 or airborne > 0.0:
		return
	var colours := [Color(0.85, 0.85, 0.8, 0.6), Color("72dfff"), Color("ff9c3f"), Color("ed8fff")]
	var tier := drift_tier()
	var col: Color = colours[tier]
	var count := 2 + tier * 2
	var frame := Engine.get_physics_frames()
	for side in [-1.0, 1.0]:
		var wheel := Vector2(side * size.x * 0.42, size.y * 0.42)
		for i in count:
			var h := float(hash(frame * 31 + i * 7 + int(side)) % 1000) / 1000.0
			var dir := Vector2(side * lerpf(0.1, 0.9, h) - drift_dir * 0.4, 1.0).normalized()
			var reach := lerpf(3.0, 6.0 + tier * 2.0, fposmod(h * 7.3, 1.0))
			sparks.draw_line(wheel, wheel + dir * reach, col, 1.0 if tier < 2 else 2.0)
			if tier > 0:
				sparks.draw_rect(Rect2(wheel + dir * (reach + 1.0), Vector2.ONE), col.lightened(0.6))


func _draw_exhaust() -> void:
	var heat := Color("ff7c3c") if boost_timer > 0.0 else Color("68e6ff")
	var reach := 9.0 + floorf(float(Engine.get_physics_frames() % 9) / 3.0) * 2.0
	for side in [-1.0, 1.0]:
		var pipe := Vector2(side * size.x * 0.25, size.y * 0.42)
		sparks.draw_colored_polygon(PackedVector2Array([
			pipe + Vector2(-3, 0), pipe + Vector2(3, 0),
			pipe + Vector2(2, reach * 0.6), pipe + Vector2(0, reach),
			pipe + Vector2(-2, reach * 0.6),
		]), heat)
		sparks.draw_rect(Rect2(pipe + Vector2(-1, 0), Vector2(2, reach * 0.42)), Color("fff0c7"))


func visual_height() -> float:
	if _over_crest:
		return maxf(0.0, _altitude - track.road_relief.height_at(global_position))
	if airborne > 0.0:
		return sin((1.0 - airborne / air_total) * PI) * JUMP_HEIGHT
	var hop_phase := _drift_hop / DRIFT_HOP
	return 4.0 * hop_phase * (1.0 - hop_phase) * DRIFT_HOP_HEIGHT


func _update_pose() -> void:
	if _model == null:
		return
	var lift := visual_height()
	var ground_grade := track.road_relief.gradient_at(global_position)
	var body_grade := ground_grade
	if _over_crest and velocity.length_squared() > 1.0:
		var direction := velocity.normalized()
		body_grade += direction * (_vertical_speed / velocity.length() - ground_grade.dot(direction))
	_model.pose(rotation, lift, ground_grade, body_grade)
	sparks.position = RaceProjection.height_offset(lift).rotated(-rotation)
	sparks.queue_redraw()


func _update_visuals(dt: float) -> void:
	_update_pose()
	# On a shortcut the road is the branch's own straight line.
	var road := track.tangent_at(offset) if alternate_route == null else alternate_route.direction
	if airborne <= 0.0 and velocity.dot(road) < -WRONG_WAY_SPEED:
		wrong_way_time += dt
	else:
		wrong_way_time = 0.0
	race.tyre_marks(self)
	if airborne <= 0.0 and ParticleFx.loose(surface) and velocity.length() > DUST_MIN_SPEED:
		dust_timer -= dt
		if dust_timer <= 0.0:
			var fwd := forward()
			var intensity := ParticleFx.dust_intensity(fwd, velocity)
			dust_timer = lerpf(DUST_INTERVAL_SLOW, DUST_INTERVAL_FAST, intensity)
			race.dust(global_position, fwd, velocity, size, surface, level)
	else:
		dust_timer = 0.0
	if damage > 60.0:
		smoke_timer -= dt
		if smoke_timer <= 0.0:
			smoke_timer = lerpf(0.25, 0.06, (damage - 60.0) / 40.0)
			race.puff(global_position - forward() * size.y * 0.4, Color(0.3, 0.3, 0.3, 0.8), level)
