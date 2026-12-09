class_name Minimap
extends RefCounted
## A small map of the circuit in a corner of the race HUD: the centre line, the start line,
## water gaps and crossings, a dot for every car and the camera's view.
##
## Purely cosmetic and built from the track, so it never touches the race simulation. The
## outline is the centre line thinned to a few dozen points and projected into a fixed box;
## the projection is a pure function (project_into) so it can be tested on its own.

const OUTLINE_POINTS := 140   ## maximum number of samples in the drawn centre line
const WIDTH := 78.0             ## the map's size on screen, in viewport pixels
const HEIGHT := 58.0

var routes: Array[AlternateRoute] = []
var outline := PackedVector2Array()   ## the centre line, thinned, in world pixels
var bounds := Rect2()                 ## the outline's bounds grown by the road's half width
var start := Vector2.ZERO             ## the start line's middle, in world pixels
var start_dir := Vector2.UP           ## along the road at the start
var jump_marks: Array[PackedVector2Array] = []
var gap_marks: Array[PackedVector2Array] = []   ## the two ends of each water gap
var crossing_marks := PackedVector2Array()      ## the middle of each crossing
var half := 0.0                       ## the widest half width, the margin around the outline


func setup(track: Track) -> void:
	var n := track.centre.size()
	if n < 2:
		return
	var stride := ceili(float(n) / OUTLINE_POINTS)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in n:
		var p := track.centre[i]
		if i % stride == 0:
			outline.append(p)
		lo = lo.min(p)
		hi = hi.max(p)
		half = maxf(half, track.half_width_at(float(i) / n * track.length))
	routes = track.alternate_routes
	bounds = Rect2(lo, hi - lo).grow(half + 4.0)
	start = track.point_at(0.0)
	start_dir = track.tangent_at(0.0)
	for g in track.gaps:
		gap_marks.append(PackedVector2Array([track.point_at(g.from), track.point_at(g.to)]))
	for jump in track.drop_jumps:
		jump_marks.append(PackedVector2Array([track.point_at(jump.from), track.point_at(jump.to)]))
	for c in track.crossings:
		crossing_marks.append(c.pos)


## A map box centred at the top of the screen, or the bottom when a touch player would use the
## pause button there.
static func box_for(size: Vector2, touch: bool) -> Rect2:
	var x := size.x / 2.0 - WIDTH / 2.0
	var y := size.y - HEIGHT - 6.0 if touch else 6.0
	return Rect2(x, y, WIDTH, HEIGHT)


## Where a world point `p` appears in `box` when `bounds` is fitted into it, keeping the
## aspect ratio and centring the shorter axis.
static func project_into(p: Vector2, bounds: Rect2, box: Rect2) -> Vector2:
	var scale := minf(box.size.x / maxf(bounds.size.x, 0.001), box.size.y / maxf(bounds.size.y, 0.001))
	var drawn := bounds.size * scale
	var origin := box.position + (box.size - drawn) * 0.5
	return origin + (p - bounds.position) * scale


func project(p: Vector2, box: Rect2) -> Vector2:
	return project_into(p, bounds, box)


## Draws the circuit, current camera view and active supply beacons, with human cars on top.
func draw_map(ci: CanvasItem, box: Rect2, cars: Array[Car], view: Rect2, beacons: Array[Dictionary]) -> void:
	if outline.is_empty():
		return
	ci.draw_rect(box, UI.PANEL)
	ci.draw_rect(box, Color(1, 1, 1, 0.16), false, 1.0)
	var area := box.grow(-4.0)
	var line := PackedVector2Array()
	for p in outline:
		line.append(project(p, area))
	line.append(line[0])
	ci.draw_polyline(line, Color(0.74, 0.78, 0.88, 0.9), 1.5, true)
	for route in routes:
		var color := Color("eec57b")
		if not route.gate.is_empty() and route.gate.shut:
			color = Color("d4847b")
			var boom := route.start.lerp(route.end, route.gate_fraction)
			ci.draw_line(project(route.start, area), project(boom, area), color, 1.0, true)
			var crossbar := route.direction.orthogonal() * 38.0
			ci.draw_line(project(boom - crossbar, area), project(boom + crossbar, area), color, 2.0)
		else:
			ci.draw_line(project(route.start, area), project(route.end, area), color, 1.0, true)
	for mark in gap_marks:
		ci.draw_line(project(mark[0], area), project(mark[1], area), Color(0.35, 0.6, 0.9, 0.95), 2.0)
	for mark in jump_marks:
		for end in mark:
			ci.draw_circle(project(end, area), 1.25, Color("b4e6ff"))
	for at in crossing_marks:
		ci.draw_arc(project(at, area), 2.5, 0, TAU, 8, UI.GOLD)
	var across := start_dir.orthogonal() * half
	ci.draw_line(project(start + across, area), project(start - across, area), UI.INK, 1.5)
	var view_start := project(view.position, area)
	var view_box := Rect2(view_start, project(view.end, area) - view_start).intersection(area)
	if view_box.has_area():
		ci.draw_rect(view_box, Color(1, 1, 1, 0.22), false, 1.0)
	for beacon in beacons:
		if beacon.cooldown <= 0.0:
			var at := project(beacon.pos, area)
			if box.grow(-2.0).has_point(at):
				ci.draw_circle(at, 1.5, UI.GOLD)
	for car in cars:
		if not car.driver.human:
			var at := project(car.global_position, area)
			if box.grow(-2.0).has_point(at):
				ci.draw_circle(at, 1.6, Color(0.55, 0.58, 0.66, 0.9))
	for car in cars:
		if car.driver.human:
			var at := project(car.global_position, area)
			if box.grow(-3.0).has_point(at):
				ci.draw_circle(at, 3.0, Color(0, 0, 0, 0.6))
				ci.draw_circle(at, 2.2, car.driver.color)
