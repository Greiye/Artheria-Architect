## The building: one mesh per 32 m chunk, all in one material. An edit rebuilds only
## the chunks it touched, which the world lists in dirty_chunks.
class_name ChunkRenderer
extends Node3D

static var material: ShaderMaterial = preload("building_material.tres")
static var glass := _glass()

var trims := true:
	set(on):
		trims = on
		_cut = NAN  # draw every chunk again
## Draw door leaves. Off in Play, where PlayDoors has them.
var leaves := true:
	set(on):
		leaves = on
		for p: SupportGraph.PieceNode in _world.pieces.values():
			if PlayDoors.is_door(p):
				_world.dirty_chunks[SupportGraph.chunk_at(p.pos)] = true
var triangles := 0
var rebuild_ms := 0.0

var _world: BuildWorld
var _cut := INF
var _nodes: Dictionary[int, MeshInstance3D] = {}
var _no_collider: Dictionary[int, bool] = {}  # chunks whose collider is missing or old
var _solid_faces: Dictionary[int, PackedVector3Array] = {}  # of chunks with stairs, which are walked as ramps


func chunk_count() -> int:
	return _nodes.size()


static func _glass() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("shaders/glass.gdshader")
	return m


## Give a node with a mesh of MeshData.to_mesh its materials: the building's, and glass
## where there is any. A chunk without glass stays one draw call.
static func dress(node: MeshInstance3D) -> void:
	node.material_override = null
	for i in node.mesh.get_surface_count():
		node.mesh.surface_set_material(i, glass if node.mesh.surface_get_name(i) == "glass" else material)


static func set_textures(on: bool) -> void:
	material.set_shader_parameter("textured", 1.0 if on else 0.0)


## Bring the meshes in line with the world. Nodes wholly above the cut are left out.
func sync(world: BuildWorld, cut: float) -> void:
	if world != _world or cut != _cut:
		for chunk: int in _nodes.keys() + world.chunks.keys():
			world.dirty_chunks[chunk] = true
		_world = world
		_cut = cut
	if world.dirty_chunks.is_empty():
		return
	var start := Time.get_ticks_usec()
	for chunk in world.dirty_chunks:
		_show(chunk, MeshBuilder.build_chunk(world, chunk, cut, trims, leaves))
	world.dirty_chunks.clear()
	rebuild_ms = (Time.get_ticks_usec() - start) / 1000.0


func _show(chunk: int, data: MeshData) -> void:
	var node: MeshInstance3D = _nodes.get(chunk)
	if node != null:
		triangles -= node.get_meta("triangles")
	_solid_faces.erase(chunk)
	if data.is_empty():
		if node != null:
			node.queue_free()
			_nodes.erase(chunk)
			_no_collider.erase(chunk)
		return
	if node == null:
		node = MeshInstance3D.new()
		_nodes[chunk] = node
		add_child(node)
	node.mesh = data.to_mesh()
	dress(node)
	node.set_meta("triangles", data.triangles())
	triangles += data.triangles()
	_no_collider[chunk] = true
	if data.ramps != null:
		_solid_faces[chunk] = data.solid_faces()


func make_solid() -> void:
	for chunk in _no_collider:
		Solid.from_mesh(_nodes[chunk], _solid_faces.get(chunk, PackedVector3Array()))
	_no_collider.clear()
