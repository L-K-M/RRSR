class_name RoadWear
extends Node2D
## How the road has worn under the races run on it, laid once with the track:
## - Asphalt breaks up where the cars work it hardest, and is mended: patches of newer, darker asphalt in the
##   braking zones before the sharpest bends and through their apexes, and now and then elsewhere: a strip along a
##   wheel track, a lane's width, a trench across the road or a small square over a pothole, each sealed with tar
##   round its edges. Cracks run across it and along its middle, sealed with tar, more where the road is older, and
##   chips are broken out of it here and there. A concrete road cracks too, with stains and damaged slabs.
## - Rubber worn off the tyres (marbles) lies off the line on the outside of the bends, and oil where the cars
##   stand on the grid and where they brake hardest.
## - On a dirt or snow road, puddles (or ice and slush) lie in the wheel tracks and stones on it, pushed aside.
## - Where cars have run wide out of the sharpest bends, their ruts cross the verge into the runoff and come back,
##   and on grass, turf lies torn up where they went farthest.
## Built from a random stream seeded by the track, so a track always looks the same. Only the look: what a car
## drives on still comes from Track.surface_at.

const STEP := TyreMarks.STREAK_STEP
const SEAL := Color(0.03, 0.03, 0.04, 0.55)          ## tar sealing a repair's edges or a crack in asphalt
const CONCRETE_CRACK := Color(0.2, 0.2, 0.22, 0.6)   ## a crack in concrete
const AGE_SPAN := 1500.0          ## along the road, how quickly its age changes from stretch to stretch
const CRACKS := 1.0 / 90.0        ## cracks across the road per pixel of it, where it is oldest
const REPAIRS := 1.0 / 1100.0     ## repairs per pixel of road away from the bends
const BRAKE_REPAIR := 0.75        ## the chance of a repair in the braking zone before a sharp bend,
const APEX_REPAIR := 0.4          ## and through its apex
const SHARP := 0.6                ## a bend sharper than this ahead (radians) wears the road, and sends cars wide
const MARBLES := 0.12             ## crumbs of rubber per pixel of a bend, off the line
const GRID_OIL := Vector2i(1, 2)  ## oil stains under each grid slot, fewest and most
const PUDDLES := 1.0 / 170.0      ## puddles per pixel of a dirt or snow road
const STONES := 1.0 / 30.0        ## stones per pixel of a dirt or snow road
const WIDE := 0.7                 ## the chance that cars have run wide out of a sharp bend, once or twice
const SLAB_INTERVAL := 320.0     ## average distance between visibly worn concrete slabs
const SLAB_WEAR := Color(1.0, 1.0, 1.0, 0.55)
const RAIL_CLEAR := 10.0          ## nothing laid reaches farther than this from where it lies: kept off a railway
const RUT := Color(0.0, 0.0, 0.0, 0.17)   ## a rut through the verge and the runoff
const WHEEL_TRACK := 11.0         ## between a car's left and right wheels
const MUD := Color(0.62, 0.48, 0.36)      ## a puddle on a dirt road: muddy water
const SOAKED := Color(1.0, 1.0, 1.0, 0.6)  ## oil and coolant soak into the road, which shows through them
const OIL_CELLS := [0, 1, 2, 3]   ## cover_roadwear: oil stains and a drip trail
const COOLANT_CELL := 4
const MARBLE_CELL := 5
const CHIP_CELLS := [10, 11]      ## a small square repair and a chip
const ICE_CELLS := [6, 9]         ## cover_snowcover: ice and slush
const TURF_CELLS := [8, 9, 10, 11]  ## cover_earth: divots of turf torn up, and the mud they came from

## The shape of a repair: a strip along a wheel track, a lane's width, a trench across the road, or a small square
## over a pothole.
enum Repair { STRIP, LANE, TRENCH, SQUARE }

var repairs := 0                       ## repairs laid (tests)
var cracks := 0                        ## cracks laid (tests)
var spots := PackedVector2Array()      ## where each small thing lies on or beside the road (tests)
var sheets := {}                       ## sheet name -> things laid from it (tests)

var _track: Track
var _road: TyreMarks.Survey
var _rng := RandomNumberGenerator.new()
var _age := FastNoiseLite.new()
var _patch_tris := PackedVector2Array()
var _lines := PackedVector2Array()     ## pairs of points: seals and cracks
var _line_colors := PackedColorArray()
var _quads := {}                       ## sheet name and tint -> SheetQuads
var _ruts := PackedVector2Array()
var _rut_colors := PackedColorArray()


func build(track: Track, survey: TyreMarks.Survey) -> void:
	_track = track
	_rng.seed = hash(track.id + "/wear")
	_age.seed = _rng.randi()
	_age.frequency = 1.0 / AGE_SPAN
	_road = survey
	var surface := track.road_surface
	if surface in TyreMarks.PAVED:
		if track.environment.is_empty():
			if surface == "asphalt":
				_lay_repairs()
			_lay_cracks(surface == "asphalt")
		_lay_marbles()
		_lay_oil()
	else:
		_lay_puddles_and_stones(surface)
	if track.runoff > 0.0:
		_lay_run_wide()
	if surface == "concrete" and track.environment.is_empty():
		_lay_slab_wear()
	if not _patch_tris.is_empty():
		add_child(GroundMesh.triangles(track, _patch_tris, Art.tex("asphalt_patch"), track.road_tint()))
	if not _lines.is_empty():
		add_child(_Lines.new(_lines, _line_colors))
	for key: String in _quads:
		if not key.begins_with("cover_earth"):
			add_child((_quads[key] as SheetQuads).mesh())
	if not _ruts.is_empty():
		var ruts := _Lines.new(_ruts, _rut_colors)
		ruts.width = 2.0
		add_child(ruts)
	# Torn turf lies over the ruts that tore it up.
	for key: String in _quads:
		if key.begins_with("cover_earth"):
			add_child((_quads[key] as SheetQuads).mesh())


## Patches of newer asphalt where the road broke up: in the braking zone before each sharp bend, through its apex,
## and now and then along the rest of the road.
func _lay_repairs() -> void:
	for b in _road.bends():
		var sharp := _sharpest(b)
		if sharp < SHARP:
			continue
		if _rng.randf() < BRAKE_REPAIR:
			var end := b.x - _rng.randi_range(1, 6)
			_repair(end - _rng.randi_range(5, 14), end, _rng.randi_range(Repair.STRIP, Repair.TRENCH) as Repair)
		if _rng.randf() < APEX_REPAIR:
			var mid := (b.x + b.y) / 2
			_repair(mid - _rng.randi_range(2, 6), mid + _rng.randi_range(2, 6), Repair.LANE)
	for k in roundi(_track.length * REPAIRS):
		var at := _rng.randi_range(0, _road.count - 1)
		var shape := _rng.randi_range(Repair.STRIP, Repair.SQUARE) as Repair
		_repair(at, at + (_rng.randi_range(1, 3) if shape == Repair.SQUARE else _rng.randi_range(3, 12)), shape)


## One repair of `shape` from survey index `from` to `to` (a trench runs across the road, so it is only one or two
## steps long), not where anything lies across the road.
func _repair(from: int, to: int, shape: Repair) -> void:
	if shape == Repair.TRENCH:
		to = from + _rng.randi_range(1, 2)
	for i in range(from, to + 1):
		if not _plain(i):
			return
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var lanes := Vector2(-0.98, 0.98)
	match shape:
		Repair.STRIP:
			var wheel := side * _rng.randf_range(0.3, 0.6)
			lanes = Vector2(wheel - 0.17, wheel + 0.17)
		Repair.LANE:
			lanes = Vector2(0.02, 0.96) if side > 0.0 else Vector2(-0.96, -0.02)
		Repair.SQUARE:
			var at := side * _rng.randf_range(0.1, 0.7)
			lanes = Vector2(at - 0.1, at + 0.1)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(from, to + 1):
		var k := posmod(i, _road.count)
		left.append(_at(k, lanes.x))
		right.append(_at(k, lanes.y))
	for i in left.size() - 1:
		_patch_tris.append_array([left[i], right[i], left[i + 1], left[i + 1], right[i], right[i + 1]])
		_line(left[i], left[i + 1], SEAL)
		_line(right[i], right[i + 1], SEAL)
	_line(left[0], right[0], SEAL)
	_line(left[-1], right[-1], SEAL)
	repairs += 1


## Cracks where the road is old: across it from an edge, sometimes right across, and along its middle; sealed
## with tar in asphalt, dark in concrete. Chips broken out of asphalt here and there.
func _lay_cracks(asphalt: bool) -> void:
	var col := SEAL if asphalt else CONCRETE_CRACK
	var o := 0.0
	while o < _track.length:
		o += _rng.randf_range(0.5, 1.5) / CRACKS
		var i := int(o / STEP) % _road.count
		var age := 0.5 + 0.5 * _age.get_noise_1d(o)
		if not _plain(i) or _rng.randf() > (age - 0.35) * 1.6:
			continue
		if _rng.randf() < 0.75:
			# Across the road, from one edge, often to the middle or beyond.
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			_crack(i, Vector2(side * 0.97, side * _rng.randf_range(-0.97, 0.4)), true, col)
		else:
			_crack(i, Vector2(_rng.randf_range(-0.1, 0.1), _rng.randi_range(8, 26)), false, col)
		if asphalt and _rng.randf() < 0.3:
			_put("cover_roadwear", CHIP_CELLS[_rng.randi() % CHIP_CELLS.size()],
				_at(i, _rng.randf_range(-0.8, 0.8)), true)


## Worn slabs follow the road's direction. Leave clearance for the whole fragment at edges and features.
func _lay_slab_wear() -> void:
	var tint := _track.road_tint() * SLAB_WEAR
	var quads := SheetQuads.new("cover_slabwear", tint)
	var cells := SheetQuads.cells("cover_slabwear")
	var o := _rng.randf_range(0.0, SLAB_INTERVAL)
	while o < _track.length:
		var i := int(o / STEP) % _road.count
		o += _rng.randf_range(0.6, 1.4) * SLAB_INTERVAL
		var rect := cells[_rng.randi_range(0, cells.size() - 1)]
		var reach := rect.size.length() * 0.5 + 1.0
		var span := ceili(reach / STEP)
		var clear := true
		for j in range(i - span, i + span + 1):
			if not _plain(j):
				clear = false
				break
		if not clear or not rect.has_area() or _road.half[i] < reach:
			continue
		var lane := _rng.randf_range(-1.0, 1.0) * (1.0 - reach / _road.half[i])
		var centre := _at(i, lane)
		if _track.on_water(centre, reach) or _track.on_railway(centre, reach):
			continue
		quads.add(rect, centre, _road.right[i].orthogonal().angle(), false)
		spots.append(centre)
	if quads.count > 0:
		_quads["cover_slabwear"] = quads
		sheets["cover_slabwear"] = quads.count


## A crack at survey index `i`: `across` (from lateral share x to y), or along the road at lateral share x for y
## steps, wandering a pixel or two either way.
func _crack(i: int, span: Vector2, across: bool, col: Color) -> void:
	var points := PackedVector2Array()
	if across:
		var n := maxi(2, ceili(absf(span.y - span.x) * _road.half[i] / 3.0))
		var drift := 0.0
		var t := _road.right[i].orthogonal()
		for k in n + 1:
			drift = clampf(drift + _rng.randf_range(-1.2, 1.2), -4.0, 4.0)
			points.append(_at(i, lerpf(span.x, span.y, float(k) / n)) + t * drift)
	else:
		var lat := span.x
		for k in int(span.y):
			var j := posmod(i + k, _road.count)
			if not _plain(j):
				break
			lat = clampf(lat + _rng.randf_range(-0.03, 0.03), -0.3, 0.3)
			points.append(_at(j, lat))
	for k in points.size() - 1:
		_line(points[k], points[k + 1], col)
	if points.size() > 1:
		cracks += 1


## Rubber worn off the tyres, swept off the line: on the outside of each bend, thickest from its apex out past its
## exit.
func _lay_marbles() -> void:
	for b in _road.bends():
		var from := (b.x + b.y) / 2
		var to := b.y + 12
		var outside := -signf(_road.turn[posmod((b.x + b.y) / 2, _road.count)])
		for k in roundi((to - from) * STEP * MARBLES):
			var i := posmod(_rng.randi_range(from, to), _road.count)
			if _plain(i):
				_put("cover_roadwear", MARBLE_CELL, _at(i, outside * _rng.randf_range(0.6, 0.97)), true)


## Oil where the cars stand: under each grid slot, and where they brake hardest, on the line into the sharp bends.
func _lay_oil() -> void:
	for slot in TyreMarks.LAUNCH_SLOTS:
		for k in _rng.randi_range(GRID_OIL.x, GRID_OIL.y):
			var p := _track.grid_slot(slot) + Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
			var cell: int = COOLANT_CELL if _rng.randf() < 0.15 else OIL_CELLS[_rng.randi() % OIL_CELLS.size()]
			if not _track.on_railway(p, RAIL_CLEAR):
				_put("cover_roadwear", cell, p, true, SOAKED)
	for b in _road.bends():
		if _sharpest(b) < SHARP:
			continue
		for k in _rng.randi_range(0, 3):
			var i := posmod(b.x - _rng.randi_range(2, 20), _road.count)
			if _plain(i):
				_put("cover_roadwear", OIL_CELLS[_rng.randi() % OIL_CELLS.size()], _at(i, _rng.randf_range(-0.5, 0.5)),
					true, SOAKED)


## Puddles in the wheel tracks of a dirt road (ice and slush on a snow road), and stones pushed towards its edges.
func _lay_puddles_and_stones(surface: String) -> void:
	var snow := surface == "packed_snow"
	for k in roundi(_track.length * PUDDLES):
		var i := _rng.randi_range(0, _road.count - 1)
		if not _plain(i):
			continue
		var wheel := (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(0.3, 0.55)
		if snow:
			_put("cover_snowcover", ICE_CELLS[_rng.randi() % ICE_CELLS.size()], _at(i, wheel), true)
		else:
			_put("cover_puddles", -1, _at(i, wheel), true, MUD)
	for k in roundi(_track.length * STONES):
		var i := _rng.randi_range(0, _road.count - 1)
		if _plain(i):
			var lat := (1.0 if _rng.randf() < 0.5 else -1.0) * sqrt(_rng.randf())
			_put("cover_stones", -1, _at(i, lat * 0.95), false, _track.road_tint())


## Where cars have run wide out of the sharpest bends: both wheels' ruts leave the road on the outside, cross the
## verge into the runoff and come back, short of the wall, with turf torn up where the car went farthest on grass
## (as drawn: the toy box's grass is a tabletop).
func _lay_run_wide() -> void:
	var grass: bool = _track.ground_look.get("surface", "") == "grass"
	for b in _road.bends():
		if _sharpest(b) < SHARP or _rng.randf() > WIDE:
			continue
		var outside := -signf(_road.turn[posmod((b.x + b.y) / 2, _road.count)])
		for run in _rng.randi_range(1, 2):
			var from := b.y - _rng.randi_range(0, 6)
			var steps := _rng.randi_range(14, 34)
			var room := INF
			for k in steps + 1:
				var i := posmod(from + k, _road.count)
				var reach := _track.edge_reach(i * STEP, outside)
				if not _plain(i) or _track.on_railway(_road.centre[i], reach + RAIL_CLEAR):
					room = -1.0
					break
				room = minf(room, reach - _road.half[i] - WHEEL_TRACK)
			if room < _track.verge + 6.0:
				continue
			var out := _rng.randf_range(_track.verge + 4.0, room)
			var prev := PackedVector2Array([Vector2.INF, Vector2.INF])
			var farthest := Vector2.ZERO
			for k in steps + 1:
				var i := posmod(from + k, _road.count)
				var t := float(k) / steps
				var beyond := out * pow(sin(PI * t), 0.8)
				for w in 2:
					var lat := outside * (_road.half[i] + beyond + (w - 0.5) * WHEEL_TRACK)
					var p := _road.centre[i] + _road.right[i] * lat
					if prev[w].is_finite() and absf(lat) > _road.half[i]:
						_ruts.append_array([prev[w], p])
						_rut_colors.append(RUT)
					prev[w] = p
				if t > 0.35 and t < 0.65:
					farthest = _road.centre[i] + _road.right[i] * outside * (_road.half[i] + beyond)
			if grass and farthest != Vector2.ZERO:
				for k in _rng.randi_range(1, 3):
					_put("cover_earth", TURF_CELLS[_rng.randi() % TURF_CELLS.size()],
						farthest + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0)), false,
						_track.ground_look.tint)


## The sharpest bend ahead a computer driver saw through the span `b`.
func _sharpest(b: Vector2i) -> float:
	var most := 0.0
	for i in range(b.x, b.y):
		most = maxf(most, absf(_road.bend[posmod(i, _road.count)]))
	return most


## Whether nothing lies across the road at survey index `i` (a stretch, a patch, a gap, a pad, a crossing or a
## railway), on the ground level. A railway runs on across the map, over any other road in its way.
func _plain(i: int) -> bool:
	var k := posmod(i, _road.count)
	return _road.plain[k] == 1 and _road.on[k] == 1 \
		and not _track.on_railway(_road.centre[k], _road.half[k] + RAIL_CLEAR)


## The point at survey index `i`, `lane` of the way from the middle to the edge (negative: left).
func _at(i: int, lane: float) -> Vector2:
	var k := posmod(i, _road.count)
	return _road.centre[k] + _road.right[k] * lane * _road.half[k]


func _line(a: Vector2, b: Vector2, col: Color) -> void:
	_lines.append_array([a, b])
	_line_colors.append(col)


## Lays the thing in `cell` of `sheet` (-1: any) at `p`, at any angle if `turn`, in `tint`.
func _put(sheet: String, cell: int, p: Vector2, turn: bool, tint := Color.WHITE) -> void:
	var cells := SheetQuads.cells(sheet)
	if cell < 0:
		cell = _rng.randi() % cells.size()
	var rect: Rect2 = cells[cell]
	if not rect.has_area():
		return
	var key := sheet + str(tint)
	if not _quads.has(key):
		_quads[key] = SheetQuads.new(sheet, tint)
	var quads: SheetQuads = _quads[key]
	var at := p if turn else p.round()
	quads.add(rect, at, _rng.randf() * TAU if turn else 0.0, _rng.randf() < 0.5)
	spots.append(at)
	sheets[sheet] = int(sheets.get(sheet, 0)) + 1


## Lines one pixel wide, whatever the zoom, or `width` world pixels: drawn with one command.
class _Lines extends Node2D:
	var points: PackedVector2Array
	var colors: PackedColorArray
	var width := -1.0

	func _init(p: PackedVector2Array, c: PackedColorArray) -> void:
		points = p
		colors = c

	func _draw() -> void:
		draw_multiline_colors(points, colors, width)
