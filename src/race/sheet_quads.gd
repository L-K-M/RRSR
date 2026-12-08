class_name SheetQuads
extends RefCounted
## Things from one sheet of small art laid as textured quads and drawn as one mesh. A sheet holds GRID things, each
## in its own equal cell (tools/process_art.py "sheet"); cells() finds the part of each cell that is drawn.

const GRID := Vector2i(4, 3)   ## things in a sheet: columns, rows

static var _cells := {}   ## sheet name -> the used part of each of its cells (Rect2, empty if nothing is drawn)

var texture: Texture2D
var tint := Color.WHITE
var count := 0
var _verts := PackedVector2Array()
var _uvs := PackedVector2Array()


func _init(sheet: String, col := Color.WHITE) -> void:
	texture = Art.tex(sheet)
	tint = col


## The used part of each cell of `sheet`, row by row: an empty Rect2 where nothing is drawn.
static func cells(sheet: String) -> Array[Rect2]:
	if _cells.has(sheet):
		return _cells[sheet]
	var img := Art.tex(sheet).get_image()
	if img.is_compressed():
		img.decompress()
	var cell := Vector2i(img.get_width() / GRID.x, img.get_height() / GRID.y)
	var found: Array[Rect2] = []
	for row in GRID.y:
		for col in GRID.x:
			var at := Vector2i(col, row) * cell
			var used := img.get_region(Rect2i(at, cell)).get_used_rect()
			found.append(Rect2(Vector2(at + used.position), Vector2(used.size)) if used.has_area() else Rect2())
	_cells[sheet] = found
	return found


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
	_verts.append_array([tl, tr, br, tl, br, bl])
	var size := texture.get_size()
	var u0 := rect.position.x / size.x
	var u1 := rect.end.x / size.x
	if flip:
		var u := u0
		u0 = u1
		u1 = u
	var v0 := rect.position.y / size.y
	var v1 := rect.end.y / size.y
	_uvs.append_array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v0), Vector2(u1, v1),
		Vector2(u0, v1)])
	count += 1


func mesh() -> MeshInstance2D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = m
	mi.texture = texture
	mi.modulate = tint
	return mi
