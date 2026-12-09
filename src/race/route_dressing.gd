class_name RouteDressing
extends Node2D
## Mark a fork before the cut-through leaves the road, then give its surface the wear of a used service lane.

enum GateState { OPEN, CLOSING, CLOSED }

const APPROACH_DISTANCES := [96.0, 72.0, 120.0, 52.0, 144.0]
const SIGN_REACH := 16.0
const BRANCH_STEP := 12.0
const OPEN_COLOR := Color("ffe1a0")
const CLOSING_COLOR := Color("ffa33e")
const CLOSED_COLOR := Color("ff6761")
const INK := Color("24242d")

var approach_offset := INF
var approach_side := 0.0
var gate_state := GateState.OPEN

var _route: AlternateRoute
var _mark_pos := Vector2.ZERO
var _mark_angle := 0.0
var _mark_plate := INK
var _hard_surface := false
var _neon := false
var _wheel_shade := Color(0.19, 0.14, 0.11, 0.21)
var _wheel_light := Color(1, 0.94, 0.82, 0.14)
var _segments := PackedVector2Array()
var _chevrons := PackedVector2Array()


func build(track: Track, route: AlternateRoute) -> void:
	_route = route
	_hard_surface = route.surface in ["asphalt", "concrete"]
	_neon = track.data.get("theme", "") in Track.NEON_EDGES
	if not _hard_surface and not _neon:
		_mark_plate = Color("48382e")
	if route.surface in ["ice", "snow", "packed_snow"]:
		_wheel_shade = Color(0.18, 0.35, 0.52, 0.26)
		_wheel_light = Color(0.84, 0.96, 1.0, 0.42)
	_build_approach(track)
	_survey_branch(track)


func set_gate_state(shut: bool, warning: bool) -> void:
	var next := GateState.CLOSED if shut else (GateState.CLOSING if warning else GateState.OPEN)
	if next != gate_state:
		gate_state = next
		queue_redraw()


func _build_approach(track: Track) -> void:
	# Measure the side where the roads are actually separating. At the mathematical fork
	# their centre lines can begin nearly parallel, several car lengths before they split.
	var probe := _route.start.lerp(_route.end, 0.25)
	var along := track.offset_near(probe, _route.entry)
	approach_side = signf(track.lateral_of(probe, along))
	for distance: float in APPROACH_DISTANCES:
		var o := fposmod(_route.entry - distance, track.length)
		var lane := approach_side * maxf(0.0, track.half_width_at(o) - SIGN_REACH)
		if not _clear_approach(track, o, lane):
			continue
		approach_offset = o
		_mark_pos = track.point_at(o) + track.right_at(o) * lane
		_mark_angle = track.tangent_at(o).angle()
		return


func _clear_approach(track: Track, o: float, lane: float) -> bool:
	for d in [-SIGN_REACH, 0.0, SIGN_REACH]:
		var a := fposmod(o + d, track.length)
		if track.level_at(a) != 0 or track.near_crossing(a) or track.near_overpass(a):
			return false
		if track.is_gap(a, lane) or track.ramp_at(a, lane):
			return false
	for feature in track.gates + track.trains:
		if absf(track._signed_gap(o, feature.at)) < 40.0:
			return false
	var at := track.point_at(o) + track.right_at(o) * lane
	for pad in track.pads:
		if at.distance_to(pad.centre) < 36.0:
			return false
	return true


func _survey_branch(track: Track) -> void:
	var count := ceili(_route.length / BRANCH_STEP)
	var across := _route.direction.orthogonal() * (_route.half_width - 4.0)
	var gate_offset := _route.length * _route.gate_fraction
	for i in range(1, count):
		var p := _route.start.lerp(_route.end, float(i) / count)
		if not _route.gate.is_empty() and absf(_route.along(p) - gate_offset) < 16.0:
			continue
		if not _clear_branch_span(track, p - across, p + across):
			continue
		_segments.append(p)
	if _segments.size() >= 2:
		_chevrons = PackedVector2Array([_segments[0], _segments[-1]])


func _clear_branch_span(track: Track, left: Vector2, right: Vector2) -> bool:
	for p in [left, left.lerp(right, 0.5), right]:
		var o := track.offset_of(p)
		if absf(track.lateral_of(p, o)) < track.half_width_at(o) + BRANCH_STEP:
			return false
	return true


func _draw() -> void:
	if _route == null:
		return
	_draw_branch()
	if is_finite(approach_offset):
		_draw_approach()


func _draw_branch() -> void:
	var across := _route.direction.orthogonal()
	for p in _segments:
		if _hard_surface:
			# Recessed reflectors give a narrow service road a readable edge.
			for side in [-1.0, 1.0]:
				var edge: Vector2 = p + across * (_route.half_width - 4.0) * side
				draw_line(edge - _route.direction * 2.0, edge + _route.direction * 2.0, INK, 3.0)
				draw_line(edge - _route.direction, edge + _route.direction,
					Color("9adaea") if _neon else Color("c7b69b"), 1.0)
		else:
			for side in [-1.0, 1.0]:
				var wheel: Vector2 = p + across * 7.0 * side
				draw_line(wheel - _route.direction * 6.0, wheel + _route.direction * 6.0, _wheel_shade, 4.0)
				wheel += across * 2.0 * side
				draw_line(wheel - _route.direction * 6.0, wheel + _route.direction * 6.0, _wheel_light, 1.0)
	for p in _chevrons:
		var points := PackedVector2Array([p - _route.direction * 4.0 + across * 9.0,
			p + _route.direction * 5.0, p - _route.direction * 4.0 - across * 9.0])
		draw_polyline(points, INK, 5.0)
		draw_polyline(points, OPEN_COLOR, 2.0)


func _draw_approach() -> void:
	draw_set_transform(_mark_pos, _mark_angle)
	draw_rect(Rect2(-14, -10, 28, 20), _mark_plate)
	var rim := Color("7de0f2") if _neon else Color("c7b69b")
	draw_line(Vector2(-9, -9), Vector2(9, -9), rim, 1.0)
	draw_line(Vector2(-9, 9), Vector2(9, 9), rim, 1.0)
	if gate_state == GateState.CLOSED:
		draw_line(Vector2(-6, -5), Vector2(6, 5), CLOSED_COLOR, 3.0)
		draw_line(Vector2(-6, 5), Vector2(6, -5), CLOSED_COLOR, 3.0)
		return
	draw_set_transform(_mark_pos, _mark_angle + approach_side * PI / 4.0)
	var arrow := PackedVector2Array([Vector2(-9, -2), Vector2(1, -2), Vector2(1, -6), Vector2(9, 0),
		Vector2(1, 6), Vector2(1, 2), Vector2(-9, 2)])
	draw_colored_polygon(arrow, CLOSING_COLOR if gate_state == GateState.CLOSING else OPEN_COLOR)
