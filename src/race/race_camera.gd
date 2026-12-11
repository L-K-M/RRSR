class_name RaceCamera
extends Camera2D
## One camera for every human: frames all of them (plus where they are heading), zooms out as they spread,
## and stops at the farthest zoom. Cars it cannot keep in view are reported back to the race.

const NEAR := 1.25   ## closest zoom (bigger = closer)
const FAR := 0.5     ## farthest zoom
## Knockout stays closer: the cars stay bigger, and a player who falls a screen behind is out sooner.
const KNOCKOUT_FAR := 0.75
const PAD := 70.0
const LOOK := 0.32   ## seconds of look-ahead

var relief := RoadRelief.new()
var targets: Array = []   ## Car
var far := FAR            ## this race's farthest zoom
var _zoom := 1.0
var _shake := 0.0
var _shake_rng := RandomNumberGenerator.new()


## Add a jolt (capped); the camera shakes this much and settles over about half a second.
func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 12.0)


func frame_targets(dt: float, instant := false) -> Array:
	## Moves the camera; returns the cars that do not fit (empty when all fit).
	# Players still racing come first; finished ones only matter once everyone is done.
	var live: Array = targets.filter(func(c): return not c.finished)
	if live.is_empty():
		live = targets.duplicate()
	if live.is_empty():
		return []
	# Leader first: if they don't all fit, keep the leading group.
	live.sort_custom(func(a, b): return a.race_distance > b.race_distance)
	var view := get_viewport_rect().size / RaceProjection.GROUND_SCALE
	var kept: Array = []
	var box := Rect2()
	var dropped: Array = []
	for c in live:
		var r := _car_box(c)
		var b := r if kept.is_empty() else box.merge(r)
		var need := minf(view.x / b.size.x, view.y / b.size.y)
		if kept.is_empty() or need >= far:
			kept.append(c)
			box = b
		else:
			dropped.append(c)
	var z := clampf(minf(view.x / box.size.x, view.y / box.size.y), far, NEAR)
	if kept.size() == 1:
		var spd := absf((kept[0] as Car).speed())
		z = lerpf(NEAR, 0.95, clampf(spd / 330.0, 0.0, 1.0))
	var k := 1.0 if instant else 1.0 - exp(-2.5 * dt)
	var kp := 1.0 if instant else 1.0 - exp(-6.0 * dt)
	_zoom = lerpf(_zoom, z, k)
	zoom = Vector2.ONE * _zoom * RaceProjection.GROUND_SCALE
	global_position = global_position.lerp(box.get_center(), kp)
	return dropped


func _process(dt: float) -> void:
	# The visual offset never changes the camera frame used for the race's off-screen rule.
	if _shake <= 0.05:
		offset = Vector2.ZERO
		return
	offset = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * _shake
	_shake = move_toward(_shake, 0.0, dt * 26.0)


func _car_box(c: Car) -> Rect2:
	var p := relief.project(c.global_position)
	var a := relief.project(c.global_position + c.velocity * LOOK)
	return Rect2(p.min(a), (p.max(a) - p.min(a))).grow(PAD)


func visible_rect() -> Rect2:
	var view := get_viewport_rect().size / zoom
	return Rect2(global_position - view / 2.0, view)
