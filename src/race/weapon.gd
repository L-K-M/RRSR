class_name Weapon
extends Sprite2D
## Rockets, homing rockets and mines. Moved and checked by the race each tick (no physics callbacks).

var kind := "rocket"
var shooter: Car
var race: Race
var vel := Vector2.ZERO
var life := 2.2
var arm := 0.0
var radius := 5.0
var dead := false
var _from := Vector2.INF   ## where the next step's shot test starts: the shooter for the first step
var level := 0             ## 1 over a bridge deck: only cars on the same level are hit
var _offset := 0.0         ## where along the track the shot is, followed like a car's (Track.offset_near)


func setup(k: String, car: Car, r: Node) -> void:
	kind = k
	shooter = car
	race = r
	_offset = car.offset
	_set_level(car.level)
	texture = Art.tex(k)
	var fwd := car.forward()
	if kind == "mine":
		position = car.global_position - fwd * (car.size.y * 0.5 + 9.0)
		life = 45.0
		arm = 0.6
		radius = 7.0
		_fit(10.0)
	else:
		position = car.global_position + fwd * (car.size.y * 0.5 + 6.0)
		# The first step's shot test starts at the car, so a rocket fired nose-first into a wall cannot
		# start beyond it.
		_from = car.global_position
		vel = fwd * (maxf(car.speed(), 0.0) + (380.0 if kind == "homing" else 430.0))
		rotation = car.heading
		life = 2.6 if kind == "homing" else 2.0
		radius = 5.0
		_fit(13.0)


## A shot fired on a bridge flies over the road below, and comes back to the ground past the bridge's end.
func _set_level(lv: int) -> void:
	level = lv
	z_index = Track.DECK_Z + 1 if level > 0 else 0


func _fit(px: float) -> void:
	var k := px / maxf(texture.get_size().x, texture.get_size().y)
	scale = Vector2(k, k)


func step(dt: float) -> void:
	life -= dt
	arm -= dt
	if kind == "homing":
		var best: Car = null
		var best_d := 420.0
		for o in race.cars:
			if o == shooter or not o.active() or o.level != level:
				continue
			var rel: Vector2 = o.global_position - position
			var d := rel.length()
			if d < best_d and absf(vel.angle_to(rel)) < 1.1:
				best = o
				best_d = d
		if best != null:
			var want := (best.global_position - position).angle()
			var now := vel.angle()
			var turn := clampf(wrapf(want - now, -PI, PI), -3.2 * dt, 3.2 * dt)
			vel = vel.rotated(turn)
	if kind != "mine":
		var from := _from if _from.is_finite() else position
		_from = Vector2.INF
		position += vel * dt
		if race.track.blocks_shot(from, position, level):
			explode()
			return
		_offset = race.track.offset_near(position, _offset)
		var lv := race.track.level_at(_offset)
		if lv != level:
			_set_level(lv)
		rotation = vel.angle() + PI / 2.0
		if race.frame % 3 == 0:
			race.puff(position - vel.normalized() * 6.0, Color(0.85, 0.85, 0.85, 0.7), level)
		if not race.track.inside_walls(position, -2.0):
			explode()
			return
	for car in race.cars:
		if not car.active() or car.airborne > 0.0 or car.level != level:
			continue
		if car == shooter and (kind != "mine" or arm > -1.0):
			continue
		if kind == "mine" and arm > 0.0:
			continue
		if position.distance_to(car.global_position) < radius + car.size.x * 0.6:
			explode()
			return
	if life <= 0.0:
		if kind == "mine":
			dead = true
		else:
			explode()


func explode() -> void:
	if dead:
		return
	dead = true
	race.explode(position, 30.0 if kind == "mine" else 26.0, 34.0 if kind == "mine" else 26.0, shooter, kind == "mine", level)
