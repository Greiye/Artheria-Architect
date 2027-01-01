## Arrays of one mesh surface, ready for ArrayMesh. uv.x is the Delta atlas tile,
## uv.y that tile's luminance. Triangles wind clockwise seen from outside, which is
## Godot's front side for culling, lighting and trimesh collision alike.
class_name MeshData

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var indices := PackedInt32Array()
## What a body bumps into where it differs from what is drawn: from index `solid_end` on
## nothing is solid, and `ramps` is. Stairs are drawn as steps but walked as a slope.
var solid_end := -1
var ramps: MeshData = null
## The see-through faces, which need a material of their own: glass. Solid like the rest.
var glass: MeshData = null


func triangles() -> int:
	return indices.size() / 3 + (glass.triangles() if glass != null else 0)


func is_empty() -> bool:
	return indices.is_empty() and (glass == null or glass.is_empty())


## One flat face. The corners run counter-clockwise seen from outside, so
## cross(b - a, c - a) is the outward normal; the triangles are turned round here
## and nowhere else. Do not hide a mistake here with cull_disabled: that flips the
## normals and leaves collision inside out.
func face(corners: PackedVector3Array, normal: Vector3, color: Color, uv: Vector2) -> void:
	var at := vertices.size()
	vertices.append_array(corners)
	for i in corners.size():
		normals.append(normal)
		colors.append(color)
		uvs.append(uv)
	for i in range(1, corners.size() - 1):
		indices.append(at)
		indices.append(at + i + 1)
		indices.append(at + i)


## Add another mesh's faces. Only what is drawn: not its ramps or glass.
func append(other: MeshData) -> void:
	var at := vertices.size()
	vertices.append_array(other.vertices)
	normals.append_array(other.normals)
	colors.append_array(other.colors)
	uvs.append_array(other.uvs)
	for i in other.indices:
		indices.append(at + i)


func box(b: AABB, color: Color, uv: Vector2) -> void:
	hexahedron(b, Transform3D.IDENTITY, color, uv)


## A box in local space, placed by a transform.
func hexahedron(b: AABB, at: Transform3D, color: Color, uv: Vector2) -> void:
	var o := at * b.position
	var x := at.basis.x * b.size.x
	var y := at.basis.y * b.size.y
	var z := at.basis.z * b.size.z
	var far := o + x + y + z
	face([o + x + z, o + x, o + x + y, far], at.basis.x, color, uv)
	face([o, o + z, o + z + y, o + y], -at.basis.x, color, uv)
	face([o + y + z, far, o + x + y, o + y], at.basis.y, color, uv)
	face([o, o + x, o + x + z, o + z], -at.basis.y, color, uv)
	face([o + z, o + x + z, far, o + y + z], at.basis.z, color, uv)
	face([o + x, o, o + y, o + x + y], -at.basis.z, color, uv)


## Solid from corners and faces. Each face is turned so it points away from an
## interior point, so no winding here can be wrong. A face with a notch has to start at
## the notch's inner corner.
func polyhedron(corners: PackedVector3Array, faces: Array, interior: Vector3, color: Color, uv: Vector2) -> void:
	for f: Array in faces:
		var loop := PackedVector3Array()
		var centre := Vector3.ZERO
		for i: int in f:
			loop.append(corners[i])
			centre += corners[i]
		var normal := (loop[1] - loop[0]).cross(loop[2] - loop[0]).normalized()
		if normal.dot(centre / loop.size() - interior) < 0:
			loop.reverse()
			loop.insert(0, loop[-1])  # the first corner stays first: the fan starts there
			loop.resize(f.size())
			normal = -normal
		face(loop, normal, color, uv)


## Triangle corners for a ConcavePolygonShape3D.
func solid_faces() -> PackedVector3Array:
	var faces := PackedVector3Array()
	var count := indices.size() if solid_end < 0 else solid_end
	faces.resize(count)
	for i in count:
		faces[i] = vertices[indices[i]]
	if ramps != null:
		faces.append_array(ramps.solid_faces())
	if glass != null:
		faces.append_array(glass.solid_faces())
	return faces


func surface() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## As a mesh, or as one more surface of a mesh. Glass is a surface of its own by that name.
func to_mesh(into: ArrayMesh = null) -> ArrayMesh:
	var mesh := ArrayMesh.new() if into == null else into
	if not indices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface())
	if glass != null and not glass.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass.surface())
		mesh.surface_set_name(mesh.get_surface_count() - 1, "glass")
	return mesh
