class_name RoadRelief
extends RefCounted
## World-space hills shared by the tyres and the camera. Crossing arms and shortcut
## mouths consequently agree on a height even if their lap offsets are far apart.

var bounds := Rect2()
var _centres := PackedVector2Array()
var _inverse_radii := PackedVector2Array()
var _rises := PackedFloat32Array()


func _init(hills: Array = []) -> void:
	for spec: Array in hills:
		var centre := Vector2(spec[0], spec[1])
		var radius := Vector2(spec[2], spec[3])
		var extent := Rect2(centre - radius, radius * 2.0)
		bounds = extent if _centres.is_empty() else bounds.merge(extent)
		_centres.append(centre)
		_inverse_radii.append(Vector2.ONE / radius)
		_rises.append(spec[4])


## The cubic falloff joins level ground with continuous slope and curvature.
func height_at(point: Vector2) -> float:
	var height := 0.0
	for i in _centres.size():
		var d := (point - _centres[i]) * _inverse_radii[i]
		var f := 1.0 - d.length_squared()
		if f > 0.0:
			height += _rises[i] * f * f * f
	return height


func gradient_at(point: Vector2) -> Vector2:
	var slope := Vector2.ZERO
	for i in _centres.size():
		var d := (point - _centres[i]) * _inverse_radii[i]
		var f := 1.0 - d.length_squared()
		if f > 0.0:
			slope += d * _inverse_radii[i] * (-6.0 * _rises[i] * f * f)
	return slope


## Second derivative of height along the current horizontal velocity, in
## world pixels/s². Negative values unload the tyres on a convex crest.
func vertical_acceleration(point: Vector2, velocity: Vector2) -> float:
	var acceleration := 0.0
	for i in _centres.size():
		var d := (point - _centres[i]) * _inverse_radii[i]
		var f := 1.0 - d.length_squared()
		if f > 0.0:
			var speed := velocity * _inverse_radii[i]
			var along := d.dot(speed)
			acceleration += 6.0 * _rises[i] * f * (4.0 * along * along - f * speed.length_squared())
	return acceleration


func project(point: Vector2) -> Vector2:
	return point + RaceProjection.height_offset(height_at(point))


## Find the ground directly under the camera's projected centre. Authored grades
## are shallow enough that each iteration contracts the vertical error.
func unproject(point: Vector2) -> Vector2:
	var ground := point
	for i in 8:
		var error := project(ground).y - point.y
		ground.y -= error
		if absf(error) < 0.05:
			break
	return ground
