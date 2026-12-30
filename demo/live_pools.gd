## In Play, the pools that pipes reach: they rise and drain. Each is drawn apart from the
## still liquid. Its mesh is made again only when the surface passes half a metre;
## between, the shader moves the surface. Leaving Play puts everything back.
class_name LivePools
extends Node3D


class Pool:
	var vessel: Vessel
	var layers: Array
	var wet := Liquids.new()  ## the cells with anything in them
	var skin := Liquids.NONE
	var up_to := -1  ## the highest layer drawn
	var seen := -1
	var material: ShaderMaterial
	var meshes := {}  ## chunk: MeshInstance3D


var m: Main
var pools: Array[Pool] = []


func _init(main: Main) -> void:
	m = main


func start() -> void:
	if m.machines.flow.is_empty() and m.machines.goods.rows.is_empty():
		return
	var basins := Basins.new(m.world)
	m.machines.flow.start(basins.find)
	var keys := {}
	for vessel in basins.layers:
		var pool := Pool.new()
		pool.vessel = vessel
		pool.layers = basins.layers[vessel]
		pools.append(pool)
		for layer: Array in pool.layers:
			for k: int in layer:
				keys[k] = true
	m.liquids.leave_out(m.world, keys)
	m.liquids.sync(m.world)
	refresh()


func stop() -> void:
	for pool in pools:
		for node: Node in pool.meshes.values():
			node.queue_free()
	pools.clear()
	m.world.moving.clear()
	m.machines.turning.feel(m.world)
	m.machines.flow.stop()
	m.machines.goods.clear()
	m.liquids.put_back()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	for pool in pools:
		if pool.seen != pool.vessel.version:
			pool.seen = pool.vessel.version
			_redraw(pool)


func _redraw(pool: Pool) -> void:
	var vessel := pool.vessel
	var skin := Liquids.skin_index(vessel.kind)
	var up_to := vessel.layer() if vessel.volume > 0 else -1
	if skin != pool.skin or up_to != pool.up_to:
		for i in pool.layers.size():
			var here := skin if i <= up_to else Liquids.NONE
			pool.wet.edit(pool.layers[i], here, {})
			for k: int in pool.layers[i]:
				m.world.moving[k] = here
		m.machines.turning.feel(m.world)  # water wheels
		if skin != pool.skin and skin != Liquids.NONE:
			pool.material = LiquidRenderer.material(skin).duplicate()
		pool.skin = skin
		pool.up_to = up_to
		for chunk in pool.wet.dirty:
			_mesh(pool, chunk)
		pool.wet.dirty.clear()
	if up_to >= 0:
		pool.material.set_shader_parameter("built_top", vessel._tops[up_to])
		pool.material.set_shader_parameter("level", vessel.level())


func _mesh(pool: Pool, chunk: int) -> void:
	var parts := LiquidMesh.build(pool.wet, chunk, m.world.open_to_liquid)
	if parts.is_empty():
		if pool.meshes.has(chunk):
			pool.meshes[chunk].queue_free()
			pool.meshes.erase(chunk)
		return
	if not pool.meshes.has(chunk):
		pool.meshes[chunk] = MeshInstance3D.new()
		pool.meshes[chunk].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pool.meshes[chunk])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[pool.skin].arrays())
	pool.meshes[chunk].mesh = mesh
	pool.meshes[chunk].material_override = pool.material


## As Liquids.touching, for still and moving liquid together.
func touching(feet: Vector3, height: float) -> Dictionary:
	var worst := m.liquids.still(m.world).touching(feet, height)
	for pool in pools:
		var wet := pool.wet.touching(feet, height)
		if wet.is_empty():
			continue
		wet.depth = minf(wet.depth, pool.vessel.level() - feet.y)
		if wet.depth > 0 and (worst.is_empty() or Liquids.SKINS[wet.skin].damage > Liquids.SKINS[worst.skin].damage):
			worst = wet
	return worst
