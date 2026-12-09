class_name Minimap
extends RefCounted
## A small map of the circuit in a corner of the race HUD: the centre line, the start line,
## water gaps and crossings, a dot for every car and the camera's view.
##
## Purely cosmetic and built from the track, so it never touches the race simulation. The
## outline is the centre line thinned to a few dozen points and projected into a fixed box;
## the projection is a pure function (project_into) so it can be tested on its own.

const OUTLINE_POINTS := 140.0   ## points the centre line is thinned to
const WIDTH := 78.0             ## the map's size on screen, in viewport pixels
const HEIGHT := 58.0

var outline := PackedVector2Array()   ## the centre line, thinned, in world pixels
var bounds := Rect2()                 ## the outline's bounds grown by the road's half width
var start := Vector2.ZERO             ## the start line's middle, in world pixels
var start_dir := Vector2.UP           ## along the road at the start
var gap_marks: Array[PackedVector2Array] = []   ## the two ends of each water gap
var crossing_marks := PackedVector2Array()      ## the middle of each crossing
var half := 0.0                       ## the widest half width, the margin around the outline


func setup(track: Track) -> void:
	var n := track.centre.size()
	if n < 2:
		return
	var stride := maxi(1, int(n / OUTLINE_POINTS))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in range(0, n, stride):
		var p := track.centre[i]
		outline.append(p)
		lo = lo.min(p)
		hi = hi.max(p)
	half = 0.0
	for i in n:
		half = maxf(half, track.half_width_at(float(i) / n * track.length))
	bounds = Rect2(lo, hi - lo).grow(half + 4.0)
	start = track.point_at(0.0)
	start_dir = track.tangent_at(0.0)
	for g in track.gaps:
		gap_marks.append(PackedVector2Array([track.point_at(g.from), track.point_at(g.to)]))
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


## Draws the map: cars are Car nodes (dots in their driver's colour), `view` the camera's
## visible rectangle in world pixels.
func draw_map(ci: CanvasItem, box: Rect2, cars: Array, view: Rect2) -> void:
	if outline.is_empty():
		return
	ci.draw_rect(box, Color(0.02, 0.03, 0.08, 0.55))
	ci.draw_rect(box, Color(1, 1, 1, 0.16), false, 1.0)
	var line := PackedVector2Array()
	for p in outline:
		line.append(project(p, box))
	line.append(line[0])
	ci.draw_polyline(line, Color(0.74, 0.78, 0.88, 0.9), 1.5, true)
	# The water gaps and the crossings, so the figure-of-eight and the creeks read.
	for mark in gap_marks:
		ci.draw_line(project(mark[0], box), project(mark[1], box), Color(0.35, 0.6, 0.9, 0.95), 2.0)
	for at in crossing_marks:
		ci.draw_circle(project(at, box), 2.0, Color(0.95, 0.76, 0.19, 0.95))
	# The start line across the road.
	var t := start_dir.orthogonal()
	ci.draw_line(project(start + t * half, box), project(start - t * half, box), Color(0.95, 0.95, 0.95, 0.9), 1.5)
	# The camera's view.
	var view_box := PackedVector2Array([
		project(view.position, box), project(Vector2(view.end.x, view.position.y), box),
		project(view.end, box), project(Vector2(view.position.x, view.end.y), box), project(view.position, box)])
	ci.draw_polyline(view_box, Color(1, 1, 1, 0.22), 1.0, true)
	for car in cars:
		var at := project(car.global_position, box)
		if car.driver.human:
			ci.draw_circle(at, 3.0, Color(0, 0, 0, 0.6))
			ci.draw_circle(at, 2.2, car.driver.color)
		else:
			ci.draw_circle(at, 1.6, Color(0.55, 0.58, 0.66, 0.9))
