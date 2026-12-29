## Low-poly pines around the plot: one mesh, one draw call.
class_name Trees

const COUNT := 46
const SEED := 20261226


static func make() -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = _pine()
	return m


## Scatter them, always the same way, and stand them on the ground.
static func plant(m: MultiMesh, ground: Terrain) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var spots: Array[Transform3D] = []
	for i in COUNT:
		var x := rng.randf_range(-55, 55)
		var z := rng.randf_range(-55, 55)
		var s := rng.randf_range(0.8, 1.7)
		if absf(x) >= 13 or absf(z) >= 11:  # keep the plot clear
			spots.append(Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(x, ground.height_at(x, z), z)))
	m.instance_count = spots.size()
	for i in spots.size():
		m.set_instance_transform(i, spots[i])
		m.set_instance_color(i, Color(1, rng.randf_range(0.88, 1.13), 1))


static func _pine() -> ArrayMesh:
	var m := MeshData.new()
	const W := 0.14
	m.box(AABB(Vector3(-W, 0, -W), Vector3(2 * W, 1.1, 2 * W)), Color(0.35, 0.25, 0.16), Vector2.ZERO)
	_cone(m, 0.9, 1.5, 2.2)
	_cone(m, 2.0, 1.15, 1.9)
	_cone(m, 3.0, 0.75, 1.6)
	var mesh := m.to_mesh()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1
	mesh.surface_set_material(0, material)
	return mesh


static func _cone(m: MeshData, y: float, radius: float, height: float) -> void:
	const SIDES := 7
	var top := m.vertices.size()
	m.vertices.append(Vector3(0, y + height, 0))
	m.normals.append(Vector3.UP)
	for i in SIDES:
		var a := i * TAU / SIDES
		m.vertices.append(Vector3(cos(a) * radius, y, sin(a) * radius))
		m.normals.append(Vector3(cos(a), 0.4, sin(a)).normalized())
		m.indices.append_array([top, top + 1 + i, top + 1 + (i + 1) % SIDES])
	for i in SIDES + 1:
		m.colors.append(Color(0.16, 0.41, 0.20))
		m.uvs.append(Vector2.ZERO)
