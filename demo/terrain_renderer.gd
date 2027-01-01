## The ground: 16 m tiles of the editable terrain, flat ground out to the horizon
## around them, the trees and the brush ring. Level tiles cast their shadow as one mesh,
## since each mesh is a draw call in every shadow pass. They are still drawn one by
## one: the Compatibility renderer lights a mesh by its nearest 8 lamps only.
class_name TerrainRenderer
extends Node3D

const FAR_SIZE := 240.0
const SINK := -0.02  ## a touch low, so floors level with the ground stay visible
const RING_STEPS := 48

var material := ShaderMaterial.new()
var _ring := MeshInstance3D.new()
var _far: MeshInstance3D
var _trees := MultiMeshInstance3D.new()
var _tiles: Array[MeshInstance3D] = []
var _level: Dictionary[int, MeshData] = {}  # the level tiles
var _level_shadow: MeshInstance3D
var _level_stale := false
var _no_collider: Dictionary[int, bool] = {}
var _terrain: Terrain
var _trees_for := -1


func _init() -> void:
	position.y = SINK
	material.shader = preload("shaders/terrain.gdshader")
	material.set_shader_parameter("painted", preload("res://assets/textures/painted.webp"))
	_ring.mesh = ImmediateMesh.new()
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bright := StandardMaterial3D.new()
	bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bright.albedo_color = Color(1, 0.95, 0.6)
	bright.cull_mode = BaseMaterial3D.CULL_DISABLED
	bright.no_depth_test = true
	_ring.material_override = bright
	add_child(_ring)
	_trees.multimesh = Trees.make()
	add_child(_trees)


func set_textures(on: bool) -> void:
	material.set_shader_parameter("textured", float(on))


## Redraw what changed: every tile of a new terrain, else the tiles around the
## vertices it lists as dirty.
func sync(t: Terrain) -> void:
	var side := TerrainMesh.tiles_per_side(t)
	if t != _terrain:
		_terrain = t
		_lay_out(t)
		for i in _tiles.size():
			_show(i)
	elif not t.dirty.is_empty():
		var touched := {}
		var last := side - 1
		for id in t.dirty:
			var x := id % t.n
			var z := id / t.n
			# A vertex also turns the normals of its neighbours.
			for tz in range(maxi(0, (z - 2) / TerrainMesh.TILE_QUADS), mini(last, (z + 1) / TerrainMesh.TILE_QUADS) + 1):
				for tx in range(maxi(0, (x - 2) / TerrainMesh.TILE_QUADS), mini(last, (x + 1) / TerrainMesh.TILE_QUADS) + 1):
					touched[tz * side + tx] = true
		for i: int in touched:
			_show(i)
	t.dirty.clear()
	if _level_stale:
		_show_level()


## Stand the trees on the ground again. Left for the end of a brush stroke.
func settle_trees() -> void:
	if _trees_for != _terrain.version:
		_trees_for = _terrain.version
		Trees.plant(_trees.multimesh, _terrain)


func _show(i: int) -> void:
	var side := TerrainMesh.tiles_per_side(_terrain)
	var data := TerrainMesh.build_tile(_terrain, i % side, i / side)
	_level_stale = _level_stale or _level.has(i) or TerrainMesh.is_level(data)
	_level.erase(i)
	if TerrainMesh.is_level(data):
		_level[i] = data
	_tiles[i].mesh = data.to_mesh()
	_tiles[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _level.has(i) \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_no_collider[i] = true


func _show_level() -> void:
	var all := MeshData.new()
	for data: MeshData in _level.values():
		all.append(data)
	_level_shadow.mesh = null if all.is_empty() else all.to_mesh()
	_level_stale = false


func make_solid() -> void:
	for i in _no_collider:
		Solid.from_mesh(_tiles[i])
	_no_collider.clear()
	if _far.get_child_count() == 0:
		Solid.from_mesh(_far)


func _mesh_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.material_override = material
	add_child(node)
	return node


func _lay_out(t: Terrain) -> void:
	for tile in _tiles:
		tile.queue_free()
	_tiles.clear()
	_no_collider.clear()
	_level.clear()
	_level_stale = true
	if _level_shadow == null:
		_level_shadow = _mesh_node()
		_level_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for i in TerrainMesh.tiles_per_side(t) ** 2:
		_tiles.append(_mesh_node())
	if _far != null:
		_far.queue_free()
	_far = _mesh_node()
	const H := FAR_SIZE / 2
	var x1 := t.ox + t.size
	var z1 := t.oz + t.size
	var m := MeshData.new()
	var grass := Color.html(Terrain.LAYERS[0].color)
	for r: Rect2 in [Rect2(-H, -H, FAR_SIZE, t.oz + H), Rect2(-H, z1, FAR_SIZE, H - z1),
			Rect2(-H, t.oz, t.ox + H, t.size), Rect2(x1, t.oz, H - x1, t.size)]:
		if r.size.x > 0.01 and r.size.y > 0.01:
			var a := Vector3(r.position.x, 0, r.position.y)
			var b := Vector3(r.end.x, 0, r.end.y)
			m.face([a, Vector3(a.x, 0, b.z), b, Vector3(b.x, 0, a.z)], Vector3.UP, grass, Vector2.ZERO)
	_far.mesh = null if m.is_empty() else m.to_mesh()


func show_brush(x: float, z: float, radius: float) -> void:
	var line: ImmediateMesh = _ring.mesh
	line.clear_surfaces()
	line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in RING_STEPS + 1:
		var out := Vector2.from_angle(i * TAU / RING_STEPS)
		for r: float in [radius, radius - 0.07]:
			var px := x + out.x * r
			var pz := z + out.y * r
			line.surface_add_vertex(Vector3(px, _terrain.height_at(px, pz) + 0.08, pz))
	line.surface_end()
	_ring.visible = true


func hide_brush() -> void:
	_ring.visible = false
