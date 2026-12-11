class_name TyreMarks
extends Node2D
## The marks tyres leave on the ground, under the cars. Only the look: nothing here feeds back into the race.
## - Laid once with the track, from earlier races: streaks along the computer drivers' line through each bend,
##   where the tyres work hardest, darker where the bend is sharper; braking streaks into the sharpest bends; and
##   black launch marks behind the grid slots. Rubber on a paved road, ruts on an unpaved one.
## - Laid during the race by the rear wheels, as the car is drawn: black rubber where a car drifts, slides, brakes
##   hard or spins its wheels pulling away on a paved road, and a rut wherever it rolls over loose ground. They
##   stay for the race; once there are too many, the oldest fade out.
## One for the ground and one for the bridge decks, each laid on its own level. Built from a random stream seeded
## by the track, so a track always looks the same.

const PAVED := ["asphalt", "concrete"]
const LOOSE := ["dirt", "sand", "grass", "snow", "packed_snow"]
const RUBBER := Color(0.05, 0.05, 0.06)   ## black rubber
const RUT := Color(0.0, 0.0, 0.0)         ## loose ground pressed down, in shadow
const RUBBER_ALPHA := Vector2(0.22, 0.55) ## from a light mark to the darkest
const RUT_ALPHA := Vector2(0.1, 0.24)    ## from a shallow rut to the deepest
const ALPHA_STEPS := 16.0                 ## marks are as dark as one of these steps, like the dust
const CHUNK := 256                        ## pieces of mark per canvas item: only the newest one redraws
const MAX_CHUNKS := 24                    ## of each kind of mark laid during the race
const MARK_WIDTH := 2.0                   ## a tyre's width
const MARK_STEP := 3.0                    ## a wheel lays a piece of mark each time it has moved this far,
const RUT_STEP := 5.0                     ## or this far in loose ground
const MARK_BREAK := 24.0                  ## a wheel that moved farther in one step (a respawn) starts a new mark
const SLIDE_MARK := 45.0                  ## sideways speed at which a sliding car marks a paved road
const BRAKE_MARK := 0.8                   ## braking this hard at speed locks the wheels
const LINE_SPEED := 230.0                 ## a computer car's pace, for working out its line through the bends
const BEND_LOW := 0.0025                  ## a bend this sharp (radians per pixel) starts to take rubber,
const BEND_HIGH := 0.009                  ## and this sharp takes the most
const BRAKE_BEND := 0.7                   ## a bend sharper than this ahead (radians) gets braking streaks
const STREAK_STEP := 6.0                  ## length of a piece of the streaks laid with the track
const LAUNCH_SLOTS := 8                   ## grid slots with launch marks: a full field
const WHEEL_SPAN := 0.4                   ## rear wheels: their distance from the middle, as a share of the width,
const WHEEL_BACK := 0.32                  ## and behind it, as a share of the length

var active := true   ## off when the race shows no effects (headless tests)

var _track: Track
var _level := 0
var _rng := RandomNumberGenerator.new()
var _rubber: _Stream
var _ruts: _Stream
var _last := {}   ## car instance id -> where its two rear wheels last laid a mark (INF: not marking)


## A batch of pieces of mark drawn as one canvas item, with a single command: a line of some width is a command
## per piece, and the rubber laid with a track has thousands.
class _Chunk extends Node2D:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var width := MARK_WIDTH   ## 1 draws hairlines, which stay a pixel wide whatever the zoom

	func add(a: Vector2, b: Vector2, col: Color) -> void:
		points.append(a)
		points.append(b)
		colors.append(col)

	func _draw() -> void:
		if colors.is_empty():
			return
		if width <= 1.0:
			draw_multiline_colors(points, colors, -1.0)
			return
		var n := colors.size()
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var tris := PackedInt32Array()
		verts.resize(n * 4)
		cols.resize(n * 4)
		tris.resize(n * 6)
		for i in n:
			var a := points[i * 2]
			var b := points[i * 2 + 1]
			var side := (b - a).orthogonal().normalized() * width * 0.5
			var v := i * 4
			verts[v] = a - side
			verts[v + 1] = a + side
			verts[v + 2] = b + side
			verts[v + 3] = b - side
			for k in 4:
				cols[v + k] = colors[i]
			var t := i * 6
			tris[t] = v
			tris[t + 1] = v + 1
			tris[t + 2] = v + 2
			tris[t + 3] = v
			tris[t + 4] = v + 2
			tris[t + 5] = v + 3
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), tris, verts, cols)


## The marks laid during the race, in chunks. Past MAX_CHUNKS the oldest goes, and the older half fades out
## towards it, so marks do not vanish all at once. The dropped chunk is queue_free()d, not free()d mid-frame;
## until the frame ends it is still in the tree, so the live count skips queued-for-deletion children.
class _Stream extends Node2D:

	func add(a: Vector2, b: Vector2, col: Color) -> void:
		var n := get_child_count()
		var last: _Chunk = get_child(n - 1) as _Chunk if n > 0 else null
		if last == null or last.colors.size() >= CHUNK:
			last = _Chunk.new()
			add_child(last)
			if _live_count() > MAX_CHUNKS:
				_live()[0].queue_free()
			_fade()
		last.add(a, b, col)
		last.queue_redraw()

	func points() -> PackedVector2Array:
		var out := PackedVector2Array()
		for c in _live():
			out.append_array((c as _Chunk).points)
		return out

	## The chunks still in the tree: the ones queue_free()d last rollover are excluded until they are gone.
	func _live() -> Array:
		var out: Array = []
		for c in get_children():
			if not c.is_queued_for_deletion():
				out.append(c)
		return out

	func _live_count() -> int:
		var n := 0
		for c in get_children():
			if not c.is_queued_for_deletion():
				n += 1
		return n

	func _fade() -> void:
		var live := _live()
		var n := live.size()
		for i in n:
			var age := float(n - 1 - i) / MAX_CHUNKS
			(live[i] as CanvasItem).modulate.a = TyreMarks.alpha_step(clampf((1.0 - age) * 2.0, 0.0, 1.0))


func build(track: Track, level: int, survey: Survey = null) -> void:
	_track = track
	_level = level
	_rng.seed = hash(track.id) + level
	var surface := track.road_surface
	if surface in PAVED or surface in LOOSE:
		var streaks := _Chunk.new()
		streaks.width = 1.0
		var launches := _Chunk.new()
		_lay_bends(streaks, survey if survey != null else Survey.new(track, level))
		if level == 0 and surface in PAVED:
			_lay_launches(launches)
		for c in [streaks, launches]:
			if c.colors.is_empty():
				c.free()
			else:
				add_child(c)
	_ruts = _Stream.new()
	add_child(_ruts)
	_rubber = _Stream.new()
	add_child(_rubber)


## How dark a mark a tyre leaves on `surface`, from 0 (none) to 1, for a car facing `forward` and moving at
## `velocity`. A paved road takes rubber only from a car that drifts, slides sideways, brakes hard at speed or
## spins its wheels pulling away; loose ground takes a rut from any rolling wheel, deeper in a slide.
static func strength(surface: String, forward: Vector2, velocity: Vector2, drifting: bool, brake: float,
		throttle: float) -> float:
	var ahead := velocity.dot(forward)
	var slide := absf(velocity.dot(forward.orthogonal()))
	if surface in LOOSE:
		if velocity.length() < 20.0:
			return 0.0
		return clampf(0.3 + slide / 200.0 + (0.3 if drifting else 0.0), 0.0, 1.0)
	if not surface in PAVED:
		return 0.0
	var s := 0.0
	if drifting and ahead > 60.0:
		s = 0.7
	if slide > SLIDE_MARK:
		s = maxf(s, clampf(0.4 + (slide - SLIDE_MARK) / 150.0, 0.0, 1.0))
	if brake >= BRAKE_MARK and ahead > 140.0:
		s = maxf(s, 0.5)
	if throttle > 0.9 and brake < 0.05 and ahead >= 0.0 and ahead < 45.0:
		s = maxf(s, 0.45)
	return s


## `a` rounded to the nearest of the ALPHA_STEPS steps.
static func alpha_step(a: float) -> float:
	return floorf(a * ALPHA_STEPS + 0.5) / ALPHA_STEPS


## The marks `car`'s rear wheels leave this step, on this level.
func lay(car: Car) -> void:
	if not active:
		return
	var key := car.get_instance_id()
	if car.airborne > 0.0 or not car.active():
		_last.erase(key)
		return
	var last: PackedVector2Array = _last.get(key, PackedVector2Array([Vector2.INF, Vector2.INF]))
	var wheels := car.rear_wheels()
	var fwd := car.forward()
	var along := _track.tangent_at(car.offset)
	var right := _track.right_at(car.offset)
	for i in 2:
		var w := wheels[i]
		var d := w - car.global_position
		var o := car.offset + d.dot(along)
		# A wheel still on the ground behind a bridge, or already past its end, is not on this level.
		if _track.level_at(o) != _level:
			last[i] = Vector2.INF
			continue
		var surface := _track.surface_at(w, o, car.lateral + d.dot(right), _level)
		var s := strength(surface, fwd, car.velocity, car.drift_dir != 0, car.controls.brake, car.controls.throttle)
		if s <= 0.0 or _track.pad_at(w, _level):
			last[i] = Vector2.INF
			continue
		if not last[i].is_finite() or last[i].distance_squared_to(w) > MARK_BREAK * MARK_BREAK:
			last[i] = w
			continue
		var rut := surface in LOOSE
		var step := RUT_STEP if rut else MARK_STEP
		if last[i].distance_squared_to(w) < step * step:
			continue   # the mark goes on from where it last laid a piece
		if not _track.pad_at((last[i] + w) * 0.5, _level):   # nor across the corner of a pad
			mark(last[i], w, s, rut)
		last[i] = w
	_last[key] = last


## Lays a piece of mark from `a` to `b`, as dark as `strength`: black rubber, or a rut in loose ground.
func mark(a: Vector2, b: Vector2, strength: float, rut: bool) -> void:
	var col := RUT if rut else RUBBER
	var range_a := RUT_ALPHA if rut else RUBBER_ALPHA
	col.a = alpha_step(lerpf(range_a.x, range_a.y, clampf(strength, 0.0, 1.0)))
	(_ruts if rut else _rubber).add(a, b, col)


## Both ends of each piece of mark laid during the race, oldest first (tests).
func laid_in_race() -> PackedVector2Array:
	var out := _ruts.points()
	out.append_array(_rubber.points())
	return out


## Both ends of each piece of mark laid with the track (tests).
func laid_with_track() -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in get_children():
		if c is _Chunk:
			out.append_array(c.points)
	return out


## Streaks along the line through each bend on this level, and braking streaks into the sharpest.
func _lay_bends(chunk: _Chunk, road: Survey) -> void:
	var col := RUBBER if _track.road_surface in PAVED else RUT
	for b: Vector2i in road.bends():
		var span := b.y - b.x
		for i in int(clampf(span * STREAK_STEP / 14.0, 4.0, 22.0)):
			var from := b.x + _rng.randi_range(-7, maxi(span - 5, -6))
			var steps := int(_rng.randf_range(60.0, 220.0) / STREAK_STEP)
			_streak(road, chunk, col, from, steps, _rng.randf_range(-0.35, 0.35), _rng.randf_range(0.12, 0.3), true)
		# Braking into the sharpest bends: short, darker streaks that end where the car turns in.
		var sharpest := 0.0
		for i in range(b.x, b.y):
			sharpest = maxf(sharpest, absf(road.bend[posmod(i, road.count)]))
		if sharpest < BRAKE_BEND or col != RUBBER:
			continue
		for i in _rng.randi_range(2, 5):
			var steps := int(_rng.randf_range(20.0, 70.0) / STREAK_STEP)
			var end := b.x - int(_rng.randf_range(10.0, 60.0) / STREAK_STEP)
			_streak(road, chunk, col, end - steps, steps, _rng.randf_range(-0.35, 0.35), _rng.randf_range(0.25, 0.45),
				false)


## The track along its centre line every STREAK_STEP, as the streaks and the road's wear (RoadWear) need it:
## worked out once per build, since a track takes thousands of pieces of streak.
class Survey:
	var count := 0
	var centre := PackedVector2Array()
	var right := PackedVector2Array()
	var half := PackedFloat32Array()
	var turn := PackedFloat32Array()    ## how sharply the road turns, in radians per pixel, signed
	var bend := PackedFloat32Array()    ## the bend ahead a computer driver saw, a look-ahead before this spot
	var on := PackedByteArray()         ## 1 where the road is on the level being laid
	var plain := PackedByteArray()      ## 1 where nothing lies across the road: no stretch, patch, gap, pad or crossing
	var _track: Track

	func _init(track: Track, level: int) -> void:
		_track = track
		count = maxi(1, int(track.length / STREAK_STEP))
		var look := AIDriver.look_ahead(LINE_SPEED)
		for i in count:
			var o := i * STREAK_STEP
			centre.append(track.point_at(o))
			right.append(track.right_at(o))
			half.append(track.half_width_at(o))
			turn.append(track.tangent_at(o - 12.0).angle_to(track.tangent_at(o + 12.0)) / 24.0)
			bend.append(AIDriver.bend_ahead(track, o - look, LINE_SPEED))
			on.append(1 if track.level_at(o) == level else 0)
			plain.append(1 if _plain(o, centre[i], half[i], level) else 0)

	## The spans of the track on this level (as indices) that bend sharply enough to take rubber.
	func bends() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		var first := -1
		for i in count:
			var sharp := absf(turn[i]) >= BEND_LOW and on[i] == 1
			if sharp and first < 0:
				first = i
			elif not sharp and first >= 0:
				out.append(Vector2i(first, i))
				first = -1
		if first >= 0:
			out.append(Vector2i(first, count))
		return out

	func _plain(o: float, at: Vector2, w: float, level: int) -> bool:
		if _track.near_crossing(o):
			return false
		for section in _track.sections:
			# A stretch's ends stagger by up to 32 px across the road.
			if _within(o, section.from - 40.0, section.to + 40.0):
				return false
		for g in _track.gaps:
			if _within(o, g.from - 10.0, g.to + 10.0):
				return false
		for pad in _track.pads:
			if pad.level == level and _within(o, pad.from - 30.0, pad.to + 30.0):
				return false
		for p in _track.patches:
			if p.level == level and at.distance_to(p.pos) < p.radius * 1.2 + w + 10.0:
				return false
		return true

	func _within(o: float, a: float, b: float) -> bool:
		return fposmod(o - a, _track.length) <= b - a


## One car's streak, `steps` pieces long from survey index `from`: both rear wheels on the line of a driver keeping
## to `lane`, fading in and out at its ends. A `cornering` streak is darkest where the bend is sharpest.
func _streak(road: Survey, chunk: _Chunk, col: Color, from: int, steps: int, lane: float, dark: float,
		cornering: bool) -> void:
	var phase := _rng.randf() * TAU
	var prev := PackedVector2Array([Vector2.INF, Vector2.INF])
	for k in steps + 1:
		var i := posmod(from + k, road.count)
		var load := 1.0
		if cornering:
			load = clampf((absf(road.turn[i]) - BEND_LOW) / (BEND_HIGH - BEND_LOW), 0.0, 1.0) * 0.7 + 0.3
		var a := floorf(dark * load * sin(PI * k / maxf(steps, 1.0)) * ALPHA_STEPS + 0.5) / ALPHA_STEPS
		if a <= 0.0 or road.on[i] == 0:
			prev[0] = Vector2.INF
			prev[1] = Vector2.INF
			continue
		var lat := AIDriver.line(lane, road.bend[i]) * road.half[i] + sin(k * STREAK_STEP * 0.021 + phase) * 2.5
		for w in 2:
			var wl := lat + (float(w) * 2.0 - 1.0) * 6.0
			var p := road.centre[i] + road.right[i] * wl
			var bare := road.plain[i] == 1 and absf(wl) <= road.half[i] - 0.5
			if not (bare or _bare(p, i * STREAK_STEP, wl)):
				prev[w] = Vector2.INF
				continue
			if prev[w].is_finite():
				col.a = a
				chunk.add(prev[w], p, col)
			prev[w] = p


## Whether `p` is on the plain road of this level, where tyres leave rubber: not on a patch, an unpaved stretch,
## a gap or a boost pad.
func _bare(p: Vector2, o: float, lat: float) -> bool:
	return _track.surface_at(p, o, lat, _level) == _track.road_surface and not _track.pad_at(p, _level)


## Black marks where cars spun their wheels pulling away from the grid, a few races' worth at each slot.
func _lay_launches(chunk: _Chunk) -> void:
	for slot in LAUNCH_SLOTS:
		var o := _track.grid_offset(slot)
		var at := _track.grid_slot(slot)
		var fwd := _track.tangent_at(o)
		var side := fwd.orthogonal()
		for race in _rng.randi_range(1, 3):
			var shift := side * _rng.randf_range(-1.5, 1.5) + fwd * _rng.randf_range(-3.0, 3.0)
			var length := _rng.randf_range(8.0, 22.0)
			for s in [-1.0, 1.0]:
				# Behind the car's middle by WHEEL_BACK of a mid-sized car's length (16 by 26 px).
				var start: Vector2 = at + shift + side * s * 16.0 * WHEEL_SPAN - fwd * 26.0 * WHEEL_BACK
				var prev := Vector2.INF
				var t := 0.0
				while t <= length:
					var p := start + fwd * t
					var op := _track.offset_near(p, o)
					if not _bare(p, op, _track.lateral_of(p, op)):
						prev = Vector2.INF
					elif prev.is_finite():
						var col := RUBBER
						col.a = alpha_step(lerpf(RUBBER_ALPHA.y, RUBBER_ALPHA.x * 0.5, t / length))
						chunk.add(prev, p, col)
						prev = p
					else:
						prev = p
					t += MARK_STEP
