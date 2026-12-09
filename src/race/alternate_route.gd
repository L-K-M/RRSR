class_name AlternateRoute
extends RefCounted
## A road between two points on one lap. Position along it maps to the same
## interval of race distance as the main road between its forks.

const SHOULDER := 6.0

var entry: float
var exit: float
var start: Vector2
var end: Vector2
var direction: Vector2
var length: float
var half_width: float
var surface: String
var gate_fraction := 0.0
var gate: Dictionary = {}
var uses := 0


func _init(track: Track, spec: Dictionary) -> void:
	entry = float(spec.from) * track.length
	exit = float(spec.to) * track.length
	start = track.point_at(entry)
	end = track.point_at(exit)
	length = start.distance_to(end)
	direction = start.direction_to(end)
	half_width = float(spec.width) * 0.5
	surface = spec.surface
	if spec.has("gate"):
		var timing: Dictionary = spec.gate
		gate_fraction = float(timing.at)
		gate = {"open": float(timing.open), "closed": float(timing.closed), "phase": float(timing.phase), "shut": false}


func along(pos: Vector2) -> float:
	return (pos - start).dot(direction)


func contains(pos: Vector2, margin := 0.0) -> bool:
	var d := along(pos)
	return d >= -margin and d <= length + margin and absf((pos - start).cross(direction)) <= half_width + margin


func offset_at(pos: Vector2) -> float:
	return lerpf(entry, exit, clampf(along(pos) / length, 0.0, 1.0))
