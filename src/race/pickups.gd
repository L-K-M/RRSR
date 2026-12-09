extends Node2D
## Replenishing supply beacons grant one random item; the dedicated RNG keeps races repeatable.

signal collected(car: Car, item: String)

const RESPAWN := 8.0
const ITEMS := ["rocket", "mine", "homing", "oil", "boost"]
const BRIDGE_CLEARANCE := 40.0   ## how far beacons keep from the ends of a bridge deck: a car length
const DEFAULT_LINES := [
	{"at": 0.18, "lanes": [-0.6, 0.0, 0.6]},
	{"at": 0.38, "lanes": [-0.6, 0.0, 0.6]},
	{"at": 0.78, "lanes": [-0.6, 0.0, 0.6]},
]

var boxes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func setup(track: Track) -> void:
	_rng.seed = 11819
	for line: Dictionary in track.data.get("supply_lines", DEFAULT_LINES):
		var offset := _on_the_ground(track, track.length * float(line.at))
		var across := track.right_at(offset) * track.half_width_at(offset)
		for lane: float in line.lanes:
			boxes.append({"pos": track.point_at(offset) + across * lane, "offset": offset, "lane": lane,
				"cooldown": 0.0, "inside": {}})


## When low on ammunition, take the nearest live box on the approaching row. Use lap distance so
## the driver on one arm of a crossing never chases a box it can see across the infield.
func resupply_lane(offset: float, lap_length: float, ahead: float, preferred: float) -> float:
	var nearest := INF
	var best := preferred
	for box in boxes:
		if box.cooldown > 0.0:
			continue
		var distance := fposmod(box.offset - offset, lap_length)
		if distance > ahead or distance > nearest:
			continue
		if distance < nearest or absf(box.lane - preferred) < absf(best - preferred):
			nearest = distance
			best = box.lane
	return best


## Beacons stand on the ground, clear of where a bridge passes over the road: one on a deck would be drawn under
## it, and one below an overpass could be reached from above. A group that would stand there moves on down the road.
func _on_the_ground(track: Track, offset: float) -> float:
	var step := 16.0
	for i in int(track.length / step):
		if _on_ground_at(track, offset):
			return offset
		offset = fposmod(offset + step, track.length)
	push_error("%s: no stretch of road on the ground for a supply beacon" % track.id)
	return offset


func _on_ground_at(track: Track, offset: float) -> bool:
	for d in [-BRIDGE_CLEARANCE, 0.0, BRIDGE_CLEARANCE]:
		if track.level_at(fposmod(offset + d, track.length)) > 0:
			return false
	return not track.near_overpass(offset)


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
		var pos: Vector2 = box.pos
		_draw_dock(pos, 1.0 - box.cooldown / RESPAWN)
		if box.cooldown > 0.0:
			continue
		var bob := sin(_time * 3.0 + i) * 1.5
		var center := pos + Vector2(0, bob - 3.0)
		var diamond := PackedVector2Array([center + Vector2(0, -10), center + Vector2(9, 0), center + Vector2(0, 10), center + Vector2(-9, 0)])
		draw_colored_polygon(diamond, Color("253450"))
		var face := PackedVector2Array([center + Vector2(0, -8), center + Vector2(7, 0), center + Vector2(0, 8), center + Vector2(-7, 0)])
		draw_colored_polygon(face, Color("f3b544"))
		var spark := PackedVector2Array([center + Vector2(0, -5), center + Vector2(1, -1), center + Vector2(5, 0), center + Vector2(1, 1), center + Vector2(0, 5), center + Vector2(-1, 1), center + Vector2(-5, 0), center + Vector2(-1, -1)])
		draw_colored_polygon(spark, Color("fff5ca"))


func _draw_dock(pos: Vector2, charge: float) -> void:
	draw_rect(Rect2(pos + Vector2(-9, -5), Vector2(20, 16)), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(pos + Vector2(-10, -7), Vector2(20, 16)), Color("252b32"))
	draw_rect(Rect2(pos + Vector2(-8, -6), Vector2(16, 11)), Color("505650"))
	for i in 4:
		var light := Color("efb15b") if charge >= (i + 1) / 4.0 else Color("694e38")
		draw_rect(Rect2(pos + Vector2(-8 + i * 4, 6), Vector2(3, 2)), light)
