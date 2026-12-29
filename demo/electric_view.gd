## How electrical parts look and move: cables, battery gauges, lamps that burn while
## there is power, sparks on shock floors, and turrets that aim and shoot in Play.
class_name ElectricView
extends Node3D

const COPPER := Color(0.62, 0.36, 0.20)
const GLASS := Color(0.55, 0.75, 0.72)
const RUBBER := Color(0.07, 0.07, 0.08)
const CABLE_BITS := 8

var m: Main
var _parts: Dictionary[int, String] = {}
var _lamps: Dictionary[int, MeshInstance3D] = {}
var _gauges: Dictionary[int, MeshInstance3D] = {}
var _sparks: Dictionary[int, MeshInstance3D] = {}
var _zones: Dictionary[int, AABB] = {}
var _turrets: Dictionary[int, Turret] = {}
var _heads: Dictionary[int, Node3D] = {}
var _cables := MultiMeshInstance3D.new()
var _shown := -1
var _flicker := 0.0

static var _spark_meshes: Array[ArrayMesh] = []


func _init(main: Main) -> void:
	m = main
	var tube := CylinderMesh.new()
	tube.top_radius = 1
	tube.bottom_radius = 1
	tube.height = 1
	tube.radial_segments = 5
	tube.rings = 0
	_cables.multimesh = MultiMesh.new()
	_cables.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_cables.multimesh.mesh = tube
	var black := StandardMaterial3D.new()
	black.albedo_color = RUBBER
	_cables.material_override = black
	add_child(_cables)


func clear() -> void:
	for known: Dictionary in [_parts, _lamps, _gauges, _sparks, _zones, _turrets, _heads]:
		known.clear()
	_shown = -1


static func _block(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	return Machines._block(parent, size, at, color)


func build(root: Node3D, id: int, def: MachineCatalog.MachineDef, d: Dictionary) -> void:
	var s := def.size
	_parts[id] = d.type
	var lamp := Vector3(0, s.y - 0.05, s.z / 2 + 0.01)
	match d.type:
		"mech_dynamo":  # RotationView draws the rest
			lamp = Vector3(0, 0.5, 0)
		"elec_battery":
			_block(root, Vector3(s.x, s.y * 0.85, s.z), Vector3(0, s.y * 0.425, 0), Machines.WOOD)
			for x: float in [-0.14, 0.14]:
				_block(root, Vector3(0.07, 0.09, 0.07), Vector3(x, s.y * 0.92, 0), COPPER)
			_block(root, Vector3(0.12, 0.4, 0.02), Vector3(0, 0.25, s.z / 2), RUBBER)
			_gauges[id] = _block(root, Vector3(0.08, 0.36, 0.02), Vector3(0, 0.25, s.z / 2 + 0.01), Machines.ACCENT)
		"elec_relay":
			_block(root, s, Vector3(0, s.y / 2, 0), Machines.SLATE)
			_block(root, Vector3(0.2, 0.14, 0.05), Vector3(0, s.y * 0.4, s.z / 2), COPPER)
		"elec_insulator":
			_block(root, Vector3(0.05, s.y, 0.05), Vector3(0, s.y / 2, 0), Machines.IRON)
			for y: float in [0.08, 0.15]:
				_block(root, Vector3(s.x, 0.04, s.z), Vector3(0, y, 0), GLASS)
			return
		"trap_shock":
			_block(root, Vector3(s.x, 0.02, s.z), Vector3(0, 0.01, 0), RUBBER)
			for i in 5:
				_block(root, Vector3(s.x - 0.06, s.y, 0.1), Vector3(0, s.y / 2, i * 0.2 - 0.4), COPPER)
			var spark := MeshInstance3D.new()
			spark.mesh = _spark_mesh(0)
			spark.material_override = _spark_material()
			spark.position.y = 0.05
			spark.visible = false
			root.add_child(spark)
			_sparks[id] = spark
			_zones[id] = Traps.electric_zone(d)
			lamp = Vector3(0, s.y, s.z * 0.48)
		"trap_turret":
			_block(root, Vector3(s.x, 0.12, s.z), Vector3(0, 0.06, 0), Machines.SLATE)
			_block(root, Vector3(0.16, 0.25, 0.16), Vector3(0, 0.24, 0), Machines.IRON)
			var head := Node3D.new()
			head.position.y = Turret.MUZZLE
			_block(head, Vector3(0.3, 0.24, 0.34), Vector3.ZERO, Machines.SLATE)
			_block(head, Vector3(0.09, 0.09, 0.4), Vector3(0, 0, 0.3), Machines.IRON)
			_block(head, Vector3(0.1, 0.05, 0.02), Vector3(0, 0.08, 0.175), COPPER)
			root.add_child(head)
			_heads[id] = head
			_turrets[id] = Turret.new(d)
			lamp = Vector3(0, 0.08, s.z / 2 + 0.01)
	_lamps[id] = _block(root, Vector3(0.07, 0.05, 0.03), lamp, Machines.IRON)


## Every cable as a few straight bits of a sagging line.
func finish() -> void:
	var ends := []
	for l: BuildWorld.LogicLink in m.world.links:
		if l.port == "cable":
			ends.append([ElectricSim.terminal(m.world.decor_by_id(l.from)), ElectricSim.terminal(m.world.decor_by_id(l.to))])
	_cables.multimesh.instance_count = ends.size() * CABLE_BITS
	for i in ends.size():
		var a: Vector3 = ends[i][0]
		var b: Vector3 = ends[i][1]
		var sag := minf(a.distance_to(b) * 0.05, maxf(0, minf(a.y, b.y) - 0.05))
		var last := a
		for k in CABLE_BITS:
			var u := (k + 1.0) / CABLE_BITS
			var next := a.lerp(b, u) + Vector3.DOWN * sag * 4 * u * (1 - u)
			_cables.multimesh.set_instance_transform(i * CABLE_BITS + k, Machines.between(last, next, 0.018))
			last = next


static func _spark_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.7, 0.9, 1)
	return mat


## A few jagged arcs over a shock floor, in four versions to flick between.
static func _spark_mesh(which: int) -> ArrayMesh:
	if _spark_meshes.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for version in 4:
			var tool := SurfaceTool.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.012, 1, 0.012)
			for arc in 4:
				var at := Vector3(rng.randf_range(-0.45, 0.1), 0, rng.randf_range(-0.42, 0.42))
				for bit in 4:
					var next := at + Vector3(rng.randf_range(0.05, 0.12), 0, rng.randf_range(-0.1, 0.1))
					next.y = rng.randf_range(0.02, 0.12) if bit < 3 else 0.0
					var way := Machines.between(at, next, 1)
					tool.append_from(box, 0, way)
					at = next
			_spark_meshes.append(tool.commit())
	return _spark_meshes[which]


# ---------- every frame ----------
## After the sim.
func refresh(delta: float) -> void:
	var sim := m.machines.power
	if _parts.is_empty():
		return
	if _shown != sim.version:
		_shown = sim.version
		for id in _lamps:
			_lamps[id].material_override = m.machines._lamp_on if sim.live(id) else m.machines._lamp_off
		for id in _sparks:
			_sparks[id].visible = sim.live(id)
	for id in _gauges:
		var full := maxf(0.01, sim.fullness(id))
		if absf(_gauges[id].scale.y - full) > 0.005:
			_gauges[id].scale.y = full
			_gauges[id].position.y = 0.07 + 0.18 * full
	_flicker += delta
	var next := _flicker > 0.07
	if next:
		_flicker = 0
	var playing := m.player.playing
	for id in _sparks:
		if not _sparks[id].visible:
			continue
		if next:
			_sparks[id].mesh = _spark_mesh(randi() % 4)
		if playing and Traps.touches(_zones[id], m.player.position):
			m.machines.traps.hurt(id, 0, delta)
	for id in _turrets:
		_aim(id, delta, playing and sim.live(id))


func _aim(id: int, delta: float, awake: bool) -> void:
	if not awake:
		return
	var gun := _turrets[id]
	var way := gun.sight(m.world, m.player.position)
	var fired := gun.update(delta, way)
	_heads[id].global_rotation = Vector3(-gun.pitch, gun.yaw, 0)
	if not fired:
		return
	m.machines.traps.hurt(id, gun.shots, delta)
	var bolt := MeshInstance3D.new()
	bolt.mesh = BoxMesh.new()
	bolt.mesh.size = Vector3(0.04, 0.04, 0.5)
	bolt.material_override = _spark_material()
	add_child(bolt)
	bolt.global_transform = Transform3D(_heads[id].global_basis, gun.at + way.normalized() * 0.6)
	var fly := bolt.create_tween()
	fly.tween_property(bolt, "global_position", gun.at + way, way.length() / 40)
	fly.tween_callback(bolt.queue_free)


func set_cut(y: float) -> void:
	_cables.visible = y > 2.9  # they mostly run high
