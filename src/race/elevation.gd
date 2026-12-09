class_name Elevation
extends Node2D
## Pseudo-3D for scenery. Anything at a height goes in a level that is scaled about the camera centre the way a
## pinhole camera CAMERA_HEIGHT above the ground would see it: tall things lean away from the middle of the
## screen, and stacked slices of one sprite at rising heights form its walls. Levels below the ground (the sky
## under a road in the clouds) shrink towards the centre instead and drift behind the road.
##
## Costs one transform per level per frame, however many sprites the levels hold.

const CAMERA_HEIGHT := 900.0
const OVER_CARS_Z := 4   ## levels above the ground draw over the cars: tall scenery hides what is behind it
const MAX_HEIGHT := CAMERA_HEIGHT * 0.5

var _overpass_height: float
var _overpass_z: int
var _levels := {}   ## whole-pixel height -> Node2D


func _init(overpass_height := INF, overpass_z := OVER_CARS_Z) -> void:
	_overpass_height = overpass_height
	_overpass_z = overpass_z


## The node to put scenery in at `height` world units above the ground (negative: below it).
func level(height: float) -> Node2D:
	var h := roundi(clampf(height, -CAMERA_HEIGHT * 4.0, MAX_HEIGHT))
	if _levels.has(h):
		return _levels[h]
	var n := Node2D.new()
	if h > 0:
		n.z_index = _overpass_z if h > _overpass_height else OVER_CARS_Z
	n.set_meta("height", float(h))
	_levels[h] = n
	add_child(n)
	# Within a z level children draw in tree order: keep the levels sorted, lowest first.
	var keys: Array = _levels.keys()
	keys.sort()
	move_child(n, keys.find(h))
	return n


func level_count() -> int:
	return _levels.size()


func set_camera(centre: Vector2) -> void:
	for h in _levels:
		var n: Node2D = _levels[h]
		var s := scale_at(float(h))
		n.scale = Vector2(s, s)
		n.position = centre * (1.0 - s)


## How much bigger, about the camera centre, something `height` above the ground looks.
static func scale_at(height: float) -> float:
	return CAMERA_HEIGHT / (CAMERA_HEIGHT - minf(height, MAX_HEIGHT))


## Where a point `height` above `ground` appears with the camera over `centre`.
static func project(ground: Vector2, height: float, centre: Vector2) -> Vector2:
	return centre + (ground - centre) * scale_at(height)
