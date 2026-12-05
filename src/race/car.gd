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
const WRECK_TIME := 3.0
const REVERSE_SPEED := 90.0
const BRAKE_DECEL := 520.0

var driver: Driver
var race: Node            ## Race (untyped to avoid a cycle)
var track: Track
var controls := Controls.new()
var _prev := Controls.new()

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
var race_distance := 0.0  ## total distance driven along the track (laps * length + offset)
var lap := 0
var lap_start := 0.0
var lap_timed := true     ## false after a catch-up move: the lap was not all driven, so it is not timed
var best_lap := 0.0
var finished := false
var finish_time := 0.0
var place := 0
var airborne := 0.0
var level := 0            ## 0 on the ground, 1 on a bridge (Track.level_at)
var air_total := 0.0
var wreck_timer := 0.0
var boost_timer := 0.0
var spin_timer := 0.0
var fire_cooldown := 0.0
var surface := "asphalt"
var last_hit_by: Car = null
var hits := 0
var wrecks_caused := 0
var wrecks := 0           ## times this car was wrecked
var offscreen_time := 0.0

var body: Sprite2D
var shadow: Sprite2D
var smoke_timer := 0.0


func setup(d: Driver, t: Track, r: Node) -> void:
	driver = d
	track = t
	race = r
	damage = d.damage
	var c: Dictionary = Cars.get_car(d.model)
	max_speed = c.speed * (1.0 + 0.06 * d.parts.engine)
	accel = c.accel * (1.0 + 0.11 * d.parts.turbo)
	grip = c.grip * (1.0 + 0.08 * d.parts.tyres)
	steer_rate = c.steer
	armour = c.armour * (1.0 + 0.15 * d.parts.armour)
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
	shadow = Sprite2D.new()
	shadow.texture = Art.car(d.model)
	shadow.modulate = Color(0, 0, 0, 0.35)
	shadow.position = Vector2(2, 3)
	add_child(shadow)
	body = Sprite2D.new()
	body.texture = shadow.texture
	body.material = Art.paint_material(d.color)
	add_child(body)
	_fit_sprite()


func _fit_sprite() -> void:
	var ts := body.texture.get_size()
	var s := minf(size.x / ts.x, size.y / ts.y) * 1.08
	body.scale = Vector2(s, s)
	shadow.scale = body.scale


## Put the car at `pos`. Pass the track offset `o` when it is known: at a crossing the position alone does not
## say which stretch of road the car is on.
func place_at(pos: Vector2, h: float, o := NAN) -> void:
	global_position = pos
	heading = h
	rotation = h
	velocity = Vector2.ZERO
	offset = track.offset_of(pos) if is_nan(o) else fposmod(o, track.length)
	lateral = track.lateral_of(pos, offset)
	level = track.level_at(offset)
	_set_layers()


## Collision layers for the car's state and level: wrecked cars touch nothing, cars in the air only walls
## (cars on the ground pass under them), others walls and cars of their own level.
func _set_layers() -> void:
	var wall := BRIDGE_WALL_LAYER if level > 0 else WALL_LAYER
	var cars := BRIDGE_CAR_LAYER if level > 0 else CAR_LAYER
	if wreck_timer > 0.0:
		collision_layer = 0
		collision_mask = 0
	elif airborne > 0.0:
		collision_layer = 0
		collision_mask = 1 << (wall - 1)
	else:
		collision_layer = 1 << (cars - 1)
		collision_mask = (1 << (wall - 1)) | (1 << (cars - 1))
	z_index = Track.DECK_Z + 1 if level > 0 else 0


func forward() -> Vector2:
	return Vector2.UP.rotated(heading)


func speed() -> float:
	return velocity.dot(forward())


func active() -> bool:
	return wreck_timer <= 0.0


func step(dt: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - dt)
	boost_timer = maxf(0.0, boost_timer - dt)
	spin_timer = maxf(0.0, spin_timer - dt)
	if wreck_timer > 0.0:
		wreck_timer -= dt
		if wreck_timer <= 0.0:
			_respawn()
		return
	if finished:
		controls.clear()
		controls.brake = 0.4
	_handle_weapons()
	_drive(dt)
	_move(dt)
	_track_progress()
	_update_visuals(dt)
	_prev.copy_from(controls)


func _drive(dt: float) -> void:
	var c := controls
	var s := surface_handling()
	var top: float = max_speed * s.speed * (1.0 - 0.3 * clampf((damage - 40.0) / 60.0, 0.0, 1.0))
	if boost_timer > 0.0:
		top *= 1.35
	var fwd := forward()
	var vf := velocity.dot(fwd)
	if airborne > 0.0:
		airborne -= dt
		if airborne <= 0.0:
			_land()
		return
	# Steering: needs speed, reverses when going backwards, a bit slower at full speed.
	var steer := c.steer
	if spin_timer > 0.0:
		steer = 1.0
	var grip_now: float = grip * s.grip
	var speed_k := clampf(absf(vf) / 70.0, 0.0, 1.0) * lerpf(1.0, 0.8, clampf(absf(vf) / max_speed, 0.0, 1.0))
	var turn := steer * steer_rate * speed_k * (1.0 if vf >= -5.0 else -1.0)
	if spin_timer > 0.0:
		turn = 9.0
	heading = wrapf(heading + turn * dt, -PI, PI)
	fwd = forward()
	var right := fwd.orthogonal() * -1.0
	vf = velocity.dot(fwd)
	var vl := velocity.dot(right)
	# Engine, brakes, drag.
	var gas := c.throttle
	if boost_timer > 0.0:
		gas = 1.0
	if c.brake > 0.05 and vf > 8.0:
		vf = move_toward(vf, 0.0, BRAKE_DECEL * c.brake * dt)
	elif c.brake > 0.05:
		vf = move_toward(vf, -REVERSE_SPEED * c.brake, accel * 0.6 * dt)
	elif gas > 0.01:
		var target := top * gas
		if vf < target:
			var a := accel * (1.6 if boost_timer > 0.0 else 1.0)
			vf = move_toward(vf, target, a * (1.0 - 0.55 * clampf(vf / top, 0.0, 1.0)) * dt)
		else:
			vf = move_toward(vf, target, s.drag * dt)
	else:
		vf = move_toward(vf, 0.0, (s.drag + 40.0) * dt)
	if vf > top:
		vf = move_toward(vf, top, (s.drag * 2.0 + 60.0) * dt)
	# Sideways grip: low grip (ice, oil) lets the car slide.
	vl *= exp(-grip_now * dt)
	velocity = fwd * vf + right * vl


## The surface under the car as this car feels it: off-road cars lose less on rough ground.
func surface_handling() -> Dictionary:
	var s: Dictionary = Track.SURFACES.get(surface, Track.SURFACES.asphalt)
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
		take_damage((impact - 70.0) * 0.09, null)
		bumped.emit(self, impact)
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
	var j := -1.4 * rel / (1.0 / mass + 1.0 / o.mass)
	velocity += j / mass * n
	o.velocity -= j / o.mass * n
	var impact := -rel
	if impact > 60.0:
		var base := (impact - 60.0) * 0.06
		# The car that drove into the other one hurts it more (ram plates double that).
		var mine := base * (0.6 if velocity.dot(-n) > o.velocity.dot(n) else 1.0)
		var theirs := base * (1.0 if velocity.dot(-n) > o.velocity.dot(n) else 0.6)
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
	if damage >= 100.0:
		damage = 100.0
		_wreck()


func _wreck() -> void:
	wrecks += 1
	wreck_timer = WRECK_TIME
	airborne = 0.0
	velocity = Vector2.ZERO
	_set_layers()
	body.modulate = Color(0.25, 0.25, 0.25)
	if last_hit_by != null:
		last_hit_by.wrecks_caused += 1
	wrecked.emit(self, last_hit_by)


func _respawn() -> void:
	var old := offset
	var back := track.safe_respawn(fposmod(offset - 70.0, track.length))
	place_at(track.point_at(back), track.heading_at(back), back)
	race_distance += _unwrap(offset - old)
	damage = 45.0
	last_hit_by = null
	_set_layers()
	body.modulate = Color.WHITE
	body.scale = shadow.scale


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
	airborne = 0.0
	body.scale = shadow.scale
	_set_layers()
	return true


func _unwrap(delta: float) -> float:
	if delta < -track.length * 0.5:
		return delta + track.length
	if delta > track.length * 0.5:
		return delta - track.length
	return delta


func launch(strength: float) -> void:
	if airborne > 0.0:
		return
	air_total = clampf(strength / 420.0, 0.35, AIR_TIME_MAX)
	airborne = air_total
	_set_layers()


func _land() -> void:
	airborne = 0.0
	_set_layers()
	body.scale = shadow.scale
	if track.is_gap(offset, lateral):
		_splash()


func _splash() -> void:
	take_damage(200.0, last_hit_by)


func _track_progress() -> void:
	var o := track.offset_near(global_position, offset)
	var lat := track.lateral_of(global_position, o)
	if absf(lat) > track.half_width + track.verge + 12.0 and track.near_crossing(offset):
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
	if airborne <= 0.0:
		surface = track.surface_at(global_position, offset, lateral, level)
		if surface == "gap":
			_splash()
			return
		if track.pad_at(offset, lateral, level):
			if boost_timer <= 0.0:
				track.pad_hits += 1
				fired.emit(self, "boost")
			boost_timer = maxf(boost_timer, Track.PAD_BOOST)
		var ramp := track.ramp_at(offset, lateral)
		if ramp and speed() > 110.0:
			launch(speed())


func _handle_weapons() -> void:
	if fire_cooldown > 0.0 or finished or race == null or not race.racing():
		return
	if controls.fire_front and not _prev.fire_front:
		if driver.ammo.homing > 0 and driver.ammo.rocket == 0:
			_fire("homing")
		elif driver.ammo.rocket > 0:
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


func _update_visuals(dt: float) -> void:
	if airborne > 0.0:
		var t := 1.0 - airborne / air_total
		var lift := sin(t * PI)
		body.scale = shadow.scale * (1.0 + 0.35 * lift)
		shadow.position = Vector2(2, 3) + Vector2(6, 9) * lift
	else:
		shadow.position = Vector2(2, 3)
	if damage > 60.0:
		smoke_timer -= dt
		if smoke_timer <= 0.0:
			smoke_timer = lerpf(0.25, 0.06, (damage - 60.0) / 40.0)
			race.puff(global_position - forward() * size.y * 0.4, Color(0.3, 0.3, 0.3, 0.8), level)
