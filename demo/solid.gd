## Colliders. Only the player in Play mode bumps into things, so the renderers make
## these when Play starts and not after every edit.
class_name Solid


static func body(parent: Node3D) -> StaticBody3D:
	var b := StaticBody3D.new()
	parent.add_child(b)
	return b


static func box(b: StaticBody3D, size: Vector3, at: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.transform = at
	b.add_child(shape)


## Give a mesh node a collider of its own shape, in place of the one it had. faces: the
## triangles to use where they differ from the drawn ones.
static func from_mesh(node: MeshInstance3D, faces := PackedVector3Array()) -> void:
	for old in node.get_children():
		old.free()
	if node.mesh != null and node.mesh.get_surface_count() > 0:
		var shape := CollisionShape3D.new()
		if faces.is_empty():
			shape.shape = node.mesh.create_trimesh_shape()
		else:
			shape.shape = ConcavePolygonShape3D.new()
			shape.shape.set_faces(faces)
		body(node).add_child(shape)
