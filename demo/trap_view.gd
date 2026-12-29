## How traps and hidden triggers look and move, their danger zones, and who got hit
## in Play. Nothing here runs for a trap that is ready.
class_name TrapView
extends Node3D

const Part := MachineCatalog.Kind
const Phase := LogicSim.Phase
const STEEL := Color(0.62, 0.64, 0.68)
const HOLE := Color(0.05, 0.05, 0.06)
const QUIET := Color(1, 0.25, 0.15, 0.16)
const FAINT := Color(1, 0.25, 0.15, 0.05)  # a turret's reach
const ACTIVE := Color(1, 0.12, 0.05, 0.35)
const NAMES := {"pierce": "piercing", "fire": "fire", "slash": "slashing", "crush": "crushing", "shock": "shock"}

var m: Main
var hits := 0
var lost := 0.0  ## health lost in this round of Play

var _ids: Array[int] = []
var _zones: Dictionary[int, AABB] = {}
var _wires: Dictionary[int, AABB] = {}
var _phases: Dictionary[int, int] = {}  # as last shown
var _movers: Dictionary[int, Node3D] = {}  # spikes, dart or fire
var _struck: Dictionary[int, int] = {}  # the last strike that hit the player
var _heads := TrapHeads.new()
var _boxes := MultiMeshInstance3D.new()
var _playing := false

static var _spikes := _grid_mesh(0.055, 0.7, false)
static var _holes := _grid_mesh(0.075, 0.004, true)
static var _fire := _fire_material()


func _init(main: Main) -> void:
	m = main
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_boxes.multimesh = MultiMesh.new()
	_boxes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_boxes.multimesh.use_colors = true
	_boxes.multimesh.mesh = BoxMesh.new()
	_boxes.material_override = mat
	_boxes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_boxes)
	add_child(_heads)


# ---------- building ----------
func clear() -> void:
	for known: Dictionary in [_zones, _wires, _phases, _movers]:
		known.clear()
	_ids.clear()


static func _grid_mesh(radius: float, height: float, flat: bool) -> ArrayMesh:
	var cone := CylinderMesh.new()
	cone.top_radius = radius if flat else 0.0
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = 6
	cone.rings = 1
	var tool := SurfaceTool.new()
	for x in 4:
		for z in 4:
			tool.append_from(cone, 0, Transform3D(Basis.IDENTITY, Vector3(x * 0.24 - 0.36, height / 2, z * 0.24 - 0.36)))
	return tool.commit()


static func _fire_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	return mat


static func _mesh(parent: Node3D, mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := Machines._block(parent, Vector3.ONE, Vector3.ZERO, color)
	node.mesh = mesh
	return node


## A slab that looks like the floor it lies in: the building's own material, whose
## texture runs on from block to block.
func _like_floor(parent: Node3D, box: AABB, around: AABB) -> void:
	var color := Color(0.42, 0.52, 0.30)  # bare ground
	var tile := BuilderCatalog.tile_for_material("plaster")
	var y := floori(around.end.y * 2 - 0.1)
	var c := around.get_center()
	for at: Vector2 in [Vector2(c.x, c.z), Vector2(around.position.x - 0.25, c.z), Vector2(around.end.x + 0.25, c.z),
			Vector2(c.x, around.position.z - 0.25), Vector2(c.x, around.end.z + 0.25)]:
		var cell: SupportGraph.CellNode = m.world.cells.get(NodeKey.cell(floori(at.x * 2), y, floori(at.y * 2)))
		if cell != null:
			var css: String = cell.paint if cell.paint is String else Catalog.materials[cell.mat].color
			tile = BuilderCatalog.tile_for_color(css) if cell.paint is String else BuilderCatalog.tile_for_material(cell.mat)
			color = BuilderCatalog.color(css, Color.WHITE)
			break
	var data := MeshData.new()
	data.box(box, color, Vector2(tile, BuilderCatalog.TILE_LUM[tile]))
	var node := MeshInstance3D.new()
	node.mesh = data.to_mesh()
	node.material_override = ChunkRenderer.material
	parent.add_child(node)


## Draw a trap or a hidden trigger. Returns where its lamp goes; the lamp only shows
## while building.
func build(root: Node3D, id: int, def: MachineCatalog.MachineDef, d: Dictionary, box: AABB) -> Vector3:
	var s := def.size
	var under := AABB(box.position - Vector3(0, 0.06, 0), Vector3(box.size.x, 0.06, box.size.z))
	match d.type:
		"logic_hidden_plate":
			_like_floor(root, AABB(Vector3(-s.x / 2, 0, -s.z / 2), s), under)
			return Vector3(0, s.y, s.z * 0.4)
		"trap_trapdoor":  # hinged on the left, drops down
			var lid := Machines._leaf(s, Vector3(s.x / 2, s.y / 2, 0))
			lid.position.x = -s.x / 2
			_like_floor(lid, AABB(Vector3(0, 0, -s.z / 2), s), box)
			for z: float in [-0.3, 0.3]:
				Machines._block(lid, Vector3(s.x * 0.9, 0.04, 0.08), Vector3(s.x / 2, -0.02, z), Machines.IRON)
			root.add_child(lid)
			_movers[id] = lid
			return Vector3(0, s.y, 0)
		"logic_chest":
			Machines._block(root, Vector3(s.x, s.y * 0.65, s.z), Vector3(0, s.y * 0.325, 0), Machines.WOOD)
			for x: float in [-0.36, 0.36]:
				Machines._block(root, Vector3(0.06, s.y * 0.66, s.z + 0.02), Vector3(x, s.y * 0.33, 0), Machines.IRON)
			var lid := Node3D.new()
			lid.position = Vector3(0, s.y * 0.65, -s.z / 2)
			Machines._block(lid, Vector3(s.x, s.y * 0.35, s.z), Vector3(0, s.y * 0.175, s.z / 2), Machines.WOOD)
			Machines._block(lid, Vector3(0.1, 0.12, 0.04), Vector3(0, 0.02, s.z + 0.01), Machines.BRASS)
			root.add_child(lid)
			_movers[id] = lid
			return Vector3(0.25, s.y * 0.4, s.z / 2 + 0.01)
		"logic_tripwire":
			var wire := Traps.zone(m.world, d)
			_wires[id] = wire
			var length := maxf(wire.size.x, wire.size.z)
			Machines._block(root, s, Vector3(0, s.y / 2, 0), Machines.WOOD)
			Machines._block(root, Vector3(0.012, 0.012, length), Vector3(0, s.y / 2, s.z / 2 + length / 2), STEEL)
			return Vector3(0, s.y + 0.03, 0)
	_ids.append(id)
	_zones[id] = Traps.zone(m.world, d)
	var reach: float = maxf(_zones[id].size.x, _zones[id].size.z)
	var lamp := Vector3(0, s.y + 0.03, 0)
	match d.type:
		"trap_spikes":
			_like_floor(root, AABB(Vector3(-s.x / 2, 0, -s.z / 2), s), under)
			_mesh(root, _holes, HOLE).position.y = s.y
			_movers[id] = _mesh(root, _spikes, STEEL)
			_movers[id].visible = false
			lamp = Vector3(0, s.y, s.z * 0.44)
		"trap_darts":
			Machines._block(root, s, Vector3(0, s.y / 2, 0), Machines.SLATE)
			Machines._block(root, Vector3(0.1, 0.1, 0.02), Vector3(0, s.y / 2, s.z / 2), HOLE)
			var dart := Node3D.new()
			Machines._block(dart, Vector3(0.025, 0.025, 0.45), Vector3.ZERO, Machines.WOOD)
			Machines._block(dart, Vector3(0.05, 0.05, 0.12), Vector3(0, 0, 0.25), STEEL)
			dart.position = Vector3(0, s.y / 2, 0)
			dart.visible = false
			dart.set_meta("reach", reach)
			root.add_child(dart)
			_movers[id] = dart
		"trap_flame":
			Machines._block(root, s, Vector3(0, s.y / 2, 0), Machines.SLATE)
			Machines._block(root, Vector3(0.18, 0.18, 0.06), Vector3(0, s.y / 2, s.z / 2), Machines.BRASS)
			Machines._block(root, Vector3(0.1, 0.1, 0.07), Vector3(0, s.y / 2, s.z / 2), HOLE)
			var fire := _jet(reach)
			fire.position = Vector3(0, s.y / 2, s.z / 2)
			root.add_child(fire)
			_movers[id] = fire
	return lamp


static func _jet(reach: float) -> CPUParticles3D:
	var fire := CPUParticles3D.new()
	fire.amount = 48
	fire.lifetime = 0.5
	fire.emitting = false
	fire.direction = Vector3(0, 0, 1)
	fire.spread = 7
	fire.gravity = Vector3(0, 1, 0)
	fire.initial_velocity_min = reach / 0.5 * 0.7
	fire.initial_velocity_max = reach / 0.5
	var puff := SphereMesh.new()
	puff.radius = 0.16
	puff.height = 0.32
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = _fire
	fire.mesh = puff
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1))
	fire.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.75, 0.3, 0.7))
	ramp.set_color(1, Color(0.9, 0.15, 0.02, 0))
	fire.color_ramp = ramp
	return fire


## After every part is built.
func finish() -> void:
	var many := _boxes.multimesh
	var mech := m.machines.mech
	_heads.rebuild(mech, true)
	var powered := []
	for d: Variant in m.world.decor:
		if Traps.ELECTRICAL.has(DecorShape.type_of(d)):
			powered.append(Traps.electric_zone(d))
	many.instance_count = _ids.size() + mech.traps.size() + powered.size()
	for i in powered.size():
		var z: AABB = powered[i]
		many.set_instance_transform(_ids.size() + mech.traps.size() + i, Transform3D(Basis.from_scale(z.size), z.get_center()))
		many.set_instance_color(_ids.size() + mech.traps.size() + i, QUIET if z.size.x < 2 and z.size.z < 2 else FAINT)
	for i in mech.traps.size():
		var z := MechTraps.swept(mech.traps[i])
		many.set_instance_transform(_ids.size() + i, Transform3D(Basis.from_scale(z.size), z.get_center()))
		many.set_instance_color(_ids.size() + i, QUIET)
	for i in _ids.size():
		var z := _zones[_ids[i]]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(z.size), z.get_center()))
		many.set_instance_color(i, QUIET)


# ---------- every frame ----------
func _process(delta: float) -> void:
	if m.player.playing != _playing:
		_playing = m.player.playing
		hits = 0
		lost = 0
		_struck.clear()
	_boxes.visible = m.ui.tab == "Machines" and not _playing and _boxes.multimesh.instance_count > 0
	var sim := m.machines.sim
	for id in _wires:
		sim.set_pressed(id, Traps.touches(_wires[id], m.pawn.position)
				or _playing and Traps.touches(_wires[id], m.player.position))
	for i in _ids.size():
		var id := _ids[i]
		var phase := sim.phase_of(id)
		if phase != _phases.get(id, Phase.READY):
			_phases[id] = phase
			_boxes.multimesh.set_instance_color(i, ACTIVE if phase == Phase.STRIKING else QUIET)
			_strike(id, phase == Phase.STRIKING)
		if phase == Phase.STRIKING and _playing and Traps.touches(_zones[id], m.player.position):
			hurt(id, sim.strikes_of(id), delta)


	_heads.refresh()
	for t in m.machines.mech.traps:
		if _playing and Traps.touches(t.danger, m.player.position):
			hurt(t.id, t.strikes, delta)


func set_cut(y: float) -> void:
	_heads.set_cut(y)


## A trapdoor's lid, moved by Machines with the other doors.
func swing(id: int, open: float) -> void:
	var angle := -open * 1.5
	if _movers[id].rotation.z != angle:
		_movers[id].rotation.z = angle


func open_chest(id: int, open: bool) -> void:
	_movers[id].rotation_degrees.x = -75.0 if open else 0.0


func _strike(id: int, on: bool) -> void:
	var node := _movers[id]
	if node is CPUParticles3D:
		node.emitting = on
	elif node.has_meta("reach"):  # a dart flies once; the end of the strike changes nothing
		if on:
			var from := Vector3(0, node.position.y, 0.1)
			node.position = from
			node.visible = true
			var fly := node.create_tween()
			fly.tween_property(node, "position:z", from.z + node.get_meta("reach"), 0.02 * node.get_meta("reach"))
			fly.tween_interval(0.4)
			fly.tween_callback(node.hide)
	else:
		if not on and not node.visible:
			return
		var move := node.create_tween()
		if on:
			node.scale.y = 0.02
			node.visible = true
			move.tween_property(node, "scale:y", 1.0, 0.07)
		else:
			move.tween_property(node, "scale:y", 0.02, 0.35)
			move.tween_callback(node.hide)


## strike: its number, so that one strike counts once.
func hurt(id: int, strike: int, delta: float) -> void:
	var type := DecorShape.type_of(m.world.decor_by_id(id))
	var row := Traps.row_of(type)
	var fresh: bool = _struck.get(id, -1) != strike
	if fresh:
		_struck[id] = strike
		hits += 1
		lost += row.get("hit", 0.0)
	elif not row.has("damage"):
		return
	lost += row.get("damage", 0.0) * delta
	m.say("%s: %s. Hits: %d, health lost: %d." % [MachineCatalog.parts[type].name,
			"%d %s damage" % [row.hit, NAMES[row.harm]] if row.has("hit") else "%d %s damage a second" % [row.damage, NAMES[row.harm]],
			hits, roundi(lost)])
