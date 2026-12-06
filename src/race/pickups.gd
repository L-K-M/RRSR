extends Node2D
## Replenishing supply beacons grant one random item; the dedicated RNG keeps races repeatable.

signal collected(car: Car, item: String)

const RESPAWN := 8.0
const ITEMS := ["rocket", "mine", "homing", "oil", "boost"]
var boxes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func setup(track: Track) -> void:
	_rng.seed = 11819
	for fraction in [0.18, 0.38, 0.78]:
		var offset: float = track.length * fraction
		var side := track.tangent_at(offset).orthogonal()
		for lane in [-0.6, 0.0, 0.6]:
			boxes.append({"pos": track.point_at(offset) + side * track.half_width_at(offset) * lane, "cooldown": 0.0, "inside": {}})


func tick(dt: float, cars: Array) -> void:
	_time += dt
	var claimed := {}
	for box in boxes:
		box.cooldown = maxf(0.0, box.cooldown - dt)
		var inside := {}
		for car in cars:
			if not car.active() or car.finished or car.airborne > 0.0:
				continue
			var radius: float = 9.0 + car.size.x * 0.25
			if car.global_position.distance_squared_to(box.pos) > radius * radius:
				continue
			var id: int = car.get_instance_id()
			inside[id] = true
			if box.cooldown > 0.0 or box.inside.has(id) or claimed.has(id):
				continue
			var available: Array[String] = []
			for kind in ITEMS:
				if car.driver.ammo[kind] < Catalog.ITEMS[kind].max:
					available.append(kind)
			if available.is_empty():
				continue
			var item := available[_rng.randi_range(0, available.size() - 1)]
			car.driver.ammo[item] += 1
			claimed[id] = true
			box.cooldown = RESPAWN
			collected.emit(car, item)
		box.inside = inside
	queue_redraw()


func _draw() -> void:
	for i in boxes.size():
		var box: Dictionary = boxes[i]
		if box.cooldown > 0.0:
			continue
		var pos: Vector2 = box.pos
		var bob := sin(_time * 3.0 + i) * 1.5
		draw_circle(pos + Vector2(2, 3), 9.0, Color(0, 0, 0, 0.3))
		var center := pos + Vector2(0, bob - 3.0)
		var diamond := PackedVector2Array([center + Vector2(0, -10), center + Vector2(9, 0), center + Vector2(0, 10), center + Vector2(-9, 0)])
		draw_colored_polygon(diamond, Color("253450"))
		var face := PackedVector2Array([center + Vector2(0, -8), center + Vector2(7, 0), center + Vector2(0, 8), center + Vector2(-7, 0)])
		draw_colored_polygon(face, Color("f3b544"))
		var spark := PackedVector2Array([center + Vector2(0, -5), center + Vector2(1, -1), center + Vector2(5, 0), center + Vector2(1, 1), center + Vector2(0, 5), center + Vector2(-1, 1), center + Vector2(-5, 0), center + Vector2(-1, -1)])
		draw_colored_polygon(spark, Color("fff5ca"))
