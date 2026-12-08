class_name GroundMesh
## Textured triangles laid on the ground in world coordinates, so that a texture runs on seamlessly from one
## mesh to the next: a creek's water and its pools, the sea and its shallows, wet ground and the dry beside it.


## The strip between two lines of points, as triangles.
static func strip(track: Track, left: PackedVector2Array, right: PackedVector2Array, tex: Texture2D,
		tint: Color) -> MeshInstance2D:
	var tris := PackedVector2Array()
	for i in left.size() - 1:
		tris.append_array([left[i], right[i], left[i + 1], left[i + 1], right[i], right[i + 1]])
	return triangles(track, tris, tex, tint)


## Triangles textured in world coordinates and tinted. The ground's own texture is drawn at the ground's scale
## and tint and by the lie of the land (Track._build_ground, Terrain), so a damp bank or wet sand in it matches
## the dry ground beside it.
static func triangles(track: Track, verts: PackedVector2Array, tex: Texture2D, tint: Color) -> MeshInstance2D:
	var ground: bool = tex == track.ground_look.texture
	var uv := Vector2.ONE * (float(track.ground_look.scale) if ground else 1.0) / tex.get_size()
	var uvs := PackedVector2Array()
	for v in verts:
		uvs.append(v * uv)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.texture = tex
	mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mi.modulate = tint * (track.ground_look.tint as Color if ground else Color.WHITE)
	if ground:
		mi.material = track.ground_look.material
	return mi
