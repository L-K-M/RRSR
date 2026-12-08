class_name GroundCover
extends Node2D
## What lies on a world's ground, each thing where it would come to lie (COVER), from the world's sheets of small art:
## wild flowers in clumps over the meadows, molehills and worn patches on the dry rises, puddles and longer grass in
## the damp hollows, long grass and weeds along the walls where no mower reaches, stones round the rocks, leaves,
## needles and mushrooms under the trees, shells and weed along a beach's strand line, ropes and chains along a quay,
## glowing cracks and embers round hell's lava, crumbs round the bread board, oil round a boiler, and craters of
## every size pitting the moon, its rocks, and boot prints and wheel tracks round its base.
## Built once with the track from a random stream seeded by the track, so a track always looks the same, and drawn
## flat on the ground under everything else: the road, the water and the scenery lie over it. Each entry draws as
## one mesh.

const SHEET_GRID := Vector2i(4, 3)   ## things in a sheet: columns, rows (tools/process_art.py "sheet")
const REACH := 500.0                 ## past the track's bounds, about as far as a camera at its farthest sees
const AREA_UNIT := 100000.0          ## square world pixels a "meadow" amount is given per
const PROP_UNIT := 40.0              ## world pixels of a tree, rock or landmark that a round amount is given per
const LINE_UNIT := 100.0             ## world pixels of wall or shore that an "along" amount is given per
const CLEAR := 2.0                   ## between the road's verge and the nearest thing lying beside it
const FAVOURITE := 0.7               ## the share of a group that is of its favourite kind

## Per world (by theme, or else by the surface its ground is drawn from), the things that lie on it, drawn in this
## order, so the flat ones go first:
## - sheet: the art, assets/sprites/<sheet>.png, a grid of SHEET_GRID things (cells: only these of them).
## - how: "meadow": groups over the open land, `amount` per AREA_UNIT of it, on the grounds listed in `on`
##   (Terrain.ground_at; "" is the plain ground), `group` things to a group spread over `spread` pixels.
##   "shade", "rocks", "near": round each tree, rock or landmark of the kinds in `near`, `amount` per PROP_UNIT of
##   its size, out to `spread` times its size. "walls", "shore": along the walls on their far side, or along the
##   sea's strand line, `amount` per LINE_UNIT, `spread` pixels out from it, nearest and farthest.
## - tint: drawn in the world's tint, as its ground is. turn: flat with no light drawn into it, so it may lie at any
##   angle; flip: may lie mirrored, its light too soft to show it. Stones, mushrooms and craters do neither.
const COVER := {
	"grass": [
		{"sheet": "cover_earth", "how": "meadow", "on": ["dry", ""], "amount": 0.35, "group": [1, 5], "spread": 40.0,
			"tint": true, "flip": true},
		{"sheet": "cover_puddles", "how": "meadow", "on": ["damp"], "amount": 0.5, "group": [1, 3], "spread": 36.0,
			"tint": true, "turn": true},
		{"sheet": "cover_flowers", "how": "meadow", "on": ["", "damp"], "amount": 2.5, "group": [3, 10],
			"spread": 22.0, "tint": true, "flip": true},
		{"sheet": "cover_weeds", "how": "meadow", "on": ["damp"], "amount": 0.8, "group": [2, 6], "spread": 26.0,
			"tint": true, "flip": true},
		{"sheet": "cover_weeds", "how": "walls", "amount": 30.0, "spread": [5.0, 16.0], "tint": true, "flip": true},
		{"sheet": "cover_stones", "how": "rocks", "amount": 5.0, "spread": 1.0, "tint": true},
		{"sheet": "cover_stones", "how": "meadow", "on": ["dry"], "amount": 0.4, "group": [1, 4], "spread": 20.0,
			"tint": true},
		{"sheet": "cover_litter", "how": "shade", "amount": 6.0, "spread": 0.8, "tint": true, "turn": true},
		{"sheet": "cover_mushrooms", "how": "shade", "amount": 0.5, "spread": 0.9, "tint": true},
	],
	"giant": [
		{"sheet": "cover_garden", "how": "meadow", "amount": 2.5, "group": [1, 3], "spread": 60.0, "flip": true},
	],
	"sand": [
		{"sheet": "cover_desert", "how": "meadow", "amount": 1.2, "group": [1, 5], "spread": 30.0, "tint": true,
			"flip": true},
		{"sheet": "cover_desert", "how": "walls", "amount": 15.0, "spread": [5.0, 14.0], "tint": true, "flip": true},
		{"sheet": "cover_desert", "how": "rocks", "amount": 4.0, "spread": 1.0, "tint": true, "flip": true},
	],
	"beach": [
		{"sheet": "cover_beach", "how": "shore", "amount": 25.0, "spread": [14.0, 40.0], "flip": true},
		{"sheet": "cover_beach", "how": "meadow", "on": [""], "amount": 0.4, "group": [1, 3], "spread": 30.0,
			"flip": true},
	],
	"harbor": [
		{"sheet": "cover_harbor", "how": "shore", "amount": 6.0, "spread": [10.0, 40.0], "flip": true},
		{"sheet": "cover_harbor", "how": "meadow", "amount": 0.5, "group": [1, 2], "spread": 30.0, "flip": true},
	],
	"snow": [
		{"sheet": "cover_snowcover", "how": "meadow", "amount": 0.9, "group": [1, 4], "spread": 30.0, "tint": true,
			"flip": true},
		{"sheet": "cover_snowcover", "how": "walls", "amount": 8.0, "spread": [5.0, 12.0], "tint": true, "flip": true},
		{"sheet": "cover_snowcover", "how": "shade", "amount": 2.0, "spread": 0.8, "tint": true, "flip": true},
	],
	"hell": [
		{"sheet": "cover_hellcover", "how": "near", "near": ["lavapool", "vent", "spires"], "amount": 3.0,
			"spread": 1.4, "flip": true},
		{"sheet": "cover_hellcover", "how": "meadow", "amount": 0.6, "group": [1, 3], "spread": 40.0, "flip": true},
	],
	"moon": [
		{"sheet": "cover_craters", "how": "meadow", "amount": 0.6, "group": [1, 2], "spread": 70.0},
		{"sheet": "cover_moonbits", "cells": [0, 1, 2, 3, 4, 5], "how": "meadow", "amount": 5.0, "group": [1, 4],
			"spread": 40.0},
		{"sheet": "cover_moonbits", "cells": [6, 7, 8, 9], "how": "meadow", "amount": 1.5, "group": [1, 3],
			"spread": 30.0},
		{"sheet": "cover_moonbits", "cells": [10, 11], "how": "near", "near": ["habitat", "solar"], "amount": 1.5,
			"spread": 2.0, "turn": true},
	],
	"tiny": [
		{"sheet": "cover_kitchen", "how": "near", "near": ["board", "plate", "toaster", "fruitbowl"], "amount": 0.8,
			"spread": 1.0, "flip": true},
		{"sheet": "cover_kitchen", "how": "meadow", "amount": 0.8, "group": [1, 4], "spread": 50.0, "flip": true},
	],
	"toys": [
		{"sheet": "cover_toybox", "how": "near", "near": ["blockcastle", "ball", "ringtower", "top"], "amount": 0.5,
			"spread": 1.0, "flip": true},
		{"sheet": "cover_toybox", "how": "meadow", "amount": 0.8, "group": [1, 3], "spread": 50.0, "flip": true},
	],
	"clockwork": [
		{"sheet": "cover_workshop", "how": "near", "near": ["geartrain", "boiler", "clockface"], "amount": 1.5,
			"spread": 1.0, "flip": true},
		{"sheet": "cover_workshop", "how": "meadow", "amount": 1.5, "group": [1, 4], "spread": 40.0, "flip": true},
	],
}

var spots := PackedVector2Array()     ## where each thing lies (tests)
var reaches := PackedFloat32Array()   ## and how far it must keep from the road: 0 for a flat thing (tests)
var sheets := {}                      ## sheet name -> things laid from it (tests)

var _track: Track
var _rng := RandomNumberGenerator.new()
var _tint := Color.WHITE
static var _sheets := {}   ## sheet name -> the used part of each of its cells (Rect2, empty if nothing is drawn)


func build(track: Track, surface: String) -> void:
	_track = track
	_rng.seed = hash(track.id + "/cover")
	_tint = track.ground_look.tint
	if track.ground_look.texture == null:
		return   # a road in the sky: no ground under it
	var theme: String = track.data.get("theme", "")
	for e: Dictionary in COVER.get(theme, COVER.get(surface, [])):
		var cells := _cells(e)
		if cells.is_empty():
			continue
		var quads := _Quads.new(Art.tex(e.sheet), _tint if e.get("tint", false) else Color.WHITE)
		match e.how:
			"meadow":
				_meadow(e, cells, quads)
			"shade":
				_round(e, cells, quads, track.props.filter(func(p: Dictionary) -> bool: return p.kind in Terrain.SHADE))
			"rocks":
				_round(e, cells, quads, track.props.filter(func(p: Dictionary) -> bool: return p.kind in Track.ROCK_KINDS))
			"near":
				_round(e, cells, quads, track.props.filter(func(p: Dictionary) -> bool: return p.kind in e.near))
			"walls":
				for line in track.wall_lines:
					_along(e, cells, quads, line, Vector2.ZERO)
			"shore":
				if track.sea != null:
					_along(e, cells, quads, track.sea.waterline(_area(), Sea.STEP), -track.sea.towards)
		if quads.count > 0:
			add_child(quads.mesh())
			sheets[e.sheet] = int(sheets.get(e.sheet, 0)) + quads.count


func _area() -> Rect2:
	return _track.bounds.grow(REACH)


## Groups over the open land, on the grounds the entry keeps to.
func _meadow(e: Dictionary, cells: Array[Rect2], quads: _Quads) -> void:
	var area := _area()
	var spread: float = e.spread
	for g in roundi(area.get_area() / AREA_UNIT * float(e.amount)):
		var at := Vector2(_rng.randf_range(area.position.x, area.end.x), _rng.randf_range(area.position.y, area.end.y))
		var count := _rng.randi_range(e.group[0], e.group[1])
		var favourite := _rng.randi() % cells.size()
		if e.has("on") and not _track.terrain.ground_at(at) in e.on:
			continue
		# A group well clear of the road, the water and the railways needs no check for each thing in it (a pixel
		# more for rounding each to whole pixels).
		var clear := _clear(at, spread * 2.5 + _biggest(cells) + 1.0)
		for k in count:
			var p := at + Vector2.from_angle(_rng.randf() * TAU) * spread * minf(2.5, absf(_rng.randfn(0.0, 0.7)))
			_put(e, cells, favourite if _rng.randf() < FAVOURITE else _rng.randi() % cells.size(), p, quads, clear)


## Round each of `props`, the more the bigger it is.
func _round(e: Dictionary, cells: Array[Rect2], quads: _Quads, props: Array) -> void:
	for prop: Dictionary in props:
		var size: float = prop.size
		var reach := size * float(e.spread)
		var clear := _clear(prop.pos, reach + _biggest(cells) + 1.0)
		for k in roundi(float(e.amount) * size / PROP_UNIT * _rng.randf_range(0.5, 1.5)):
			var p: Vector2 = prop.pos + Vector2.from_angle(_rng.randf() * TAU) * reach * sqrt(_rng.randf())
			_put(e, cells, _rng.randi() % cells.size(), p, quads, clear)


## Along `line`, out to the side `out` (Vector2.ZERO: away from the road).
func _along(e: Dictionary, cells: Array[Rect2], quads: _Quads, line: PackedVector2Array, out: Vector2) -> void:
	var far: float = e.spread[1]
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var span := a.distance_to(b)
		var count := floori(span / LINE_UNIT * float(e.amount) + _rng.randf())
		if count == 0:
			continue
		var mid := (a + b) * 0.5
		var away := out
		if away == Vector2.ZERO:
			away = (mid - _track.point_at(_track.offset_of(mid))).normalized()
		var clear := _clear(mid + away * far * 0.5, span * 0.5 + far * 0.5 + _biggest(cells) + 1.0)
		for k in count:
			var p := a.lerp(b, _rng.randf()) + away * _rng.randf_range(e.spread[0], far)
			_put(e, cells, _rng.randi() % cells.size(), p, quads, clear)


## How far the biggest of `cells` reaches from its middle.
func _biggest(cells: Array[Rect2]) -> float:
	var most := 0.0
	for c in cells:
		most = maxf(most, c.size.length() * 0.5)
	return most


## Lays the thing in `cells[cell]` at `p`, unless it would lie on the road, in the water or on a railway (`clear`:
## known to be clear of them). A flat thing may run under the edge of the road; one standing up keeps clear of it.
func _put(e: Dictionary, cells: Array[Rect2], cell: int, p: Vector2, quads: _Quads, clear: bool) -> void:
	var rect := cells[cell]
	var turn: bool = e.get("turn", false)
	var reach := 0.0 if turn else rect.size.length() * 0.5
	var at := p if turn else p.round()
	if not clear and not _clear(at, reach):
		return
	var angle := _rng.randf() * TAU if turn else 0.0
	var flip: bool = e.get("flip", false) and _rng.randf() < 0.5
	quads.add(rect, at, angle, flip)
	spots.append(at)
	reaches.append(reach)


## Whether nothing within `r` of `p` is road or verge, water or railway.
func _clear(p: Vector2, r: float) -> bool:
	var o := _track.offset_of(p)
	if absf(_track.lateral_of(p, o)) - r < _track.half_width_at(o) + _track.verge + CLEAR:
		return false
	return not _track.on_water(p, r) and not _track.on_railway(p, r)


## The used part of each cell of the entry's sheet it may take things from.
func _cells(e: Dictionary) -> Array[Rect2]:
	var all := _sheet_cells(e.sheet)
	var cells: Array[Rect2] = []
	for i in all.size():
		if all[i].has_area() and (not e.has("cells") or i in e.cells):
			cells.append(all[i])
	return cells


static func _sheet_cells(name: String) -> Array[Rect2]:
	if _sheets.has(name):
		return _sheets[name]
	var img := Art.tex(name).get_image()
	if img.is_compressed():
		img.decompress()
	var cell := Vector2i(img.get_width() / SHEET_GRID.x, img.get_height() / SHEET_GRID.y)
	var cells: Array[Rect2] = []
	for row in SHEET_GRID.y:
		for col in SHEET_GRID.x:
			var at := Vector2i(col, row) * cell
			var used := img.get_region(Rect2i(at, cell)).get_used_rect()
			cells.append(Rect2(Vector2(at + used.position), Vector2(used.size)) if used.has_area() else Rect2())
	_sheets[name] = cells
	return cells


## Things from one sheet as textured quads, drawn as one mesh.
class _Quads:
	var texture: Texture2D
	var tint := Color.WHITE
	var count := 0
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()

	func _init(tex: Texture2D, col: Color) -> void:
		texture = tex
		tint = col

	## The part `rect` of the sheet, centred at `at`, turned by `angle` and mirrored if `flip`.
	func add(rect: Rect2, at: Vector2, angle: float, flip: bool) -> void:
		var half := rect.size * 0.5
		var x := Vector2(half.x, 0.0).rotated(angle)
		var y := Vector2(0.0, half.y).rotated(angle)
		# Unturned, a thing's corners fall on whole pixels, so its pixels are the art's.
		var c := at - (half - half.floor()) if angle == 0.0 else at
		var tl := c - x - y
		var tr := c + x - y
		var br := c + x + y
		var bl := c - x + y
		verts.append_array([tl, tr, br, tl, br, bl])
		var size := texture.get_size()
		var u0 := rect.position.x / size.x
		var u1 := rect.end.x / size.x
		if flip:
			var u := u0
			u0 = u1
			u1 = u
		var v0 := rect.position.y / size.y
		var v1 := rect.end.y / size.y
		uvs.append_array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v0), Vector2(u1, v1),
			Vector2(u0, v1)])
		count += 1

	func mesh() -> MeshInstance2D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance2D.new()
		mi.mesh = m
		mi.texture = texture
		mi.modulate = tint
		return mi
