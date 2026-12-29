## Machine parts as live nodes, the sims that drive them (signals, rotation, power), and
## the place, link, adjust and use tools. A frame only steps the sims (idle circuits
## evaluate nothing) and moves doors that are part-way; lamps and link colours change
## when a signal does. All links are one draw call; RotationView draws what turns.
class_name Machines
extends Node3D

const Kind := BuildTools.Kind
const Part := MachineCatalog.Kind
const TOOLS := [Kind.PART, Kind.LINK, Kind.ADJUST, Kind.USE]
const ACCENT := Color(0.16, 0.75, 0.72)
const WOOD := Color(0.42, 0.28, 0.16)
const IRON := Color(0.23, 0.24, 0.27)
const SLATE := Color(0.36, 0.38, 0.42)
const BRASS := Color(0.74, 0.58, 0.28)
const LINK_WIDTH := 0.045
const GATE_NAMES := {
	Part.AND: ["AND", "NAND"], Part.OR: ["OR", "NOR"], Part.XOR: ["XOR", "XNOR"], Part.NOT: ["NOT", "OR"],
	Part.NIGHT_SENSOR: ["NIGHT", "DAY"],
}

static var _materials: Dictionary[Color, StandardMaterial3D] = {}

var m: Main
var sim := LogicSim.new(BuildWorld.new())
var turning := RotationSim.new([])
var mech := MechTraps.new(turning)
var power := ElectricSim.new([])
var movers := Movers.new(turning)
var view := RotationView.new()
var wiring: ElectricView
var lifting := MoverView.new()
var traps: TrapView
var _world: BuildWorld  # the one turning was made for
var demo := PartDemo.new()  # shown by the UI while H is held

var _shown := -1  # sim.version the lamps show
var _root := Node3D.new()
var _nodes: Dictionary[int, Node3D] = {}
var _lamps: Dictionary[int, MeshInstance3D] = {}
var _movers: Dictionary[int, Node3D] = {}  # doors and portcullises
var _doors: Dictionary[int, bool] = {}  # the ones that swing
var _lids: Dictionary[int, bool] = {}  # trapdoors
var _chests: Dictionary[int, bool] = {}
var _secret: Dictionary[int, bool] = {}  # no lamp in Play
var _levers: Dictionary[int, Node3D] = {}
var _plates: Dictionary[int, AABB] = {}
var _wheels: Dictionary[int, AABB] = {}  # where to walk in each treadwheel
var _link_points: Dictionary[int, Vector3] = {}  # every part and light: its middle
var _links := MultiMeshInstance3D.new()
var _preview := MeshInstance3D.new()
var _link_from := 0
var _why_not := ""  # a trapdoor doesn't fit
var _lamp_on := StandardMaterial3D.new()
var _lamp_off := StandardMaterial3D.new()


func _init(main: Main) -> void:
	m = main
	traps = TrapView.new(main)
	add_child(_root)
	add_child(view)
	add_child(traps)
	wiring = ElectricView.new(main)
	add_child(wiring)
	add_child(lifting)
	_lamp_on.albedo_color = ACCENT
	_lamp_on.emission_enabled = true
	_lamp_on.emission = ACCENT
	_lamp_on.emission_energy_multiplier = 2.5
	_lamp_off.albedo_color = Color(0.10, 0.12, 0.13)
	var taper := CylinderMesh.new()  # links narrow towards the part they feed
	taper.bottom_radius = 1
	taper.top_radius = 0.15
	taper.height = 1
	taper.radial_segments = 6
	taper.rings = 1
	_links.multimesh = MultiMesh.new()
	_links.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_links.multimesh.use_colors = true
	_links.multimesh.mesh = taper
	_links.material_override = _link_material()
	_preview.mesh = taper
	_preview.material_override = _link_material()
	_preview.material_override.albedo_color = ACCENT
	for node: GeometryInstance3D in [_links, _preview]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)


static func _link_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mat.render_priority = 10
	return mat


# ---------- building the parts ----------
## After the decor or the links changed. Running timers and half-open doors carry on.
func sync() -> void:
	sim = LogicSim.new(m.world, m.is_night(), sim)
	turning = RotationSim.new(m.world.decor, m.world.links, turning if _world == m.world else null)
	mech = MechTraps.new(turning, m.world, mech if _world == m.world else null)
	power = ElectricSim.new(m.world.decor, m.world.links, power if _world == m.world else null)
	movers = Movers.new(turning, m.world.decor, m.world.links, m.world, movers if _world == m.world else null)
	_world = m.world
	view.rebuild(turning, m.world.decor, m.world.links)
	_shown = -1
	_root.queue_free()
	_root = Node3D.new()
	add_child(_root)
	for known: Dictionary in [_nodes, _lamps, _movers, _doors, _lids, _chests, _secret, _levers, _plates, _wheels, _link_points]:
		known.clear()
	traps.clear()
	wiring.clear()
	for d: Variant in m.world.decor:
		var def := MachineCatalog.def_of(d)
		var box := DecorShape.bounds(d)
		if not DecorShape.has_bounds(box) or (def == null and not MachineCatalog.is_light(DecorShape.type_of(d))):
			continue
		var id := DecorShape.id_of(d)
		_link_points[id] = box.get_center()
		if def == null:
			continue
		if d.type == "mech_treadwheel":
			_wheels[id] = RotationParts.worker_zone(d)
		var node := Node3D.new()
		node.position = Vector3(box.get_center().x, box.position.y, box.get_center().z)
		if def.kind != Part.ROTATING:
			node.rotation.y = DecorShape.yaw_of(d)
		_root.add_child(node)
		_nodes[id] = node
		_build(node, id, def, d, box)
	traps.finish()
	wiring.finish()
	lifting.rebuild(movers, m.world.decor, true)
	_place_links()
	if not _link_points.has(_link_from):
		_link_from = 0
	apply_cut()
	_show_signals()


func apply_cut() -> void:
	for id in _nodes:
		_nodes[id].visible = _nodes[id].position.y < m.cut() and not m.hidden.hides_part(id)
	view.set_cut(minf(m.cut(), 1e6))
	traps.set_cut(m.cut())
	wiring.set_cut(m.cut())
	lifting.set_cut(m.cut())


static func _block(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		_materials[color] = mat
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.position = pos
	node.material_override = _materials[color]
	parent.add_child(node)
	return node


## A moving part the player can't walk through.
static func _leaf(size: Vector3, centre: Vector3) -> AnimatableBody3D:
	var leaf := AnimatableBody3D.new()
	leaf.sync_to_physics = false
	leaf.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = centre
	leaf.add_child(shape)
	return leaf


func _build(root: Node3D, id: int, def: MachineCatalog.MachineDef, d: Dictionary, box: AABB) -> void:
	var w := def.size.x
	var h := def.size.y
	var dp := def.size.z
	var lamp_at := Vector3(0, h - 0.05, dp / 2 + 0.01)
	if def.kind in [Part.TRAP, Part.TRAPDOOR, Part.TRIPWIRE, Part.CHEST] or d.type == "logic_hidden_plate":
		_secret[id] = true
		if def.kind == Part.TRAPDOOR:
			_movers[id] = null  # TrapView has it
			_lids[id] = true
		elif def.kind == Part.CHEST:
			_chests[id] = true
		elif def.kind == Part.PLATE:
			_plates[id] = box
		_lamps[id] = _block(root, Vector3(0.07, 0.05, 0.03), traps.build(root, id, def, d, box), IRON)
		return
	match def.kind:
		Part.ELECTRIC:
			wiring.build(root, id, def, d)
			return
		Part.ROTATING:  # RotationView draws it; here only the lamp of those with a signal
			if d.type == "mech_dynamo":
				wiring.build(root, id, def, d)
			if def.has_input or def.has_output:
				_lamps[id] = _block(root, Vector3(0.09, 0.05, 0.09), Vector3(0, box.size.y - 0.04, 0), IRON)
			return
		Part.DOOR:  # hinged on the left edge, swings towards the front
			var leaf := _leaf(Vector3(w - 0.04, h - 0.02, 0.08), Vector3(w / 2 - 0.02, h / 2, 0))
			leaf.position.x = -w / 2 + 0.02
			for i in 4:
				_block(leaf, Vector3(0.23, h - 0.02, 0.06), Vector3(0.12 + i * 0.24, h / 2, 0), WOOD)
			for y: float in [0.35, h - 0.35]:
				_block(leaf, Vector3(w - 0.08, 0.08, 0.09), Vector3(w / 2 - 0.02, y, 0), IRON)
			_block(leaf, Vector3(0.05, 0.14, 0.16), Vector3(w - 0.14, 1, 0), BRASS)
			root.add_child(leaf)
			_movers[id] = leaf
			_doors[id] = true
			return
		Part.PORTCULLIS:
			var grid := MoverView.grid(def.size)
			root.add_child(grid)
			_movers[id] = grid
			return
		Part.PLATE:
			_plates[id] = box
			_block(root, Vector3(w, h * 0.6, dp), Vector3(0, h * 0.3, 0), SLATE)
			_block(root, Vector3(w * 0.8, h * 0.4, dp * 0.8), Vector3(0, h * 0.8, 0), IRON)
			lamp_at = Vector3(0, h, dp * 0.46)
		Part.LEVER:
			_block(root, Vector3(w * 0.6, h, dp * 0.4), Vector3(0, h / 2, -dp * 0.3), IRON)
			var arm := Node3D.new()
			arm.position = Vector3(0, h / 2, -dp * 0.1)
			_block(arm, Vector3(0.05, 0.05, 0.3), Vector3(0, 0, 0.15), WOOD)
			_block(arm, Vector3(0.08, 0.08, 0.08), Vector3(0, 0, 0.3), BRASS)
			root.add_child(arm)
			_levers[id] = arm
		Part.BUTTON:
			_block(root, Vector3(w, h, dp * 0.5), Vector3(0, h / 2, -dp * 0.25), SLATE)
			_block(root, Vector3(w * 0.5, h * 0.5, dp * 0.5), Vector3(0, h / 2, dp * 0.2), BRASS)
		_:
			_block(root, Vector3(w, h, dp), Vector3(0, h / 2, 0), SLATE if def.kind == Part.NIGHT_SENSOR else WOOD)
			_block(root, Vector3(w - 0.06, h - 0.06, dp + 0.01), Vector3(0, h / 2, 0), IRON)
			var label := Label3D.new()
			label.text = _label(def, d, sim.time_of(id))
			label.font_size = 48
			label.pixel_size = 0.0019
			label.outline_size = 0
			label.position = Vector3(0, h * 0.42, dp / 2 + 0.012)
			root.add_child(label)
	_lamps[id] = _block(root, Vector3(0.07, 0.05, 0.03), lamp_at, IRON)


static func _label(def: MachineCatalog.MachineDef, d: Dictionary, time: float) -> String:
	var inverted := LogicSim._flag(d, "inv")
	var name: String = GATE_NAMES[def.kind][int(inverted)] if GATE_NAMES.has(def.kind) \
			else def.name.to_upper() + (" INV" if inverted else "")
	return "%s\n%s s" % [name, String.num(time, 2)] if def.timed else name


# ---------- links ----------
static func between(a: Vector3, b: Vector3, radius: float) -> Transform3D:
	var y := b - a
	if y.length_squared() < 1e-6:
		y = Vector3.UP * 0.01
	var dir := y.normalized()
	var x := dir.cross(Vector3.RIGHT if absf(dir.y) > 0.9 else Vector3.UP).normalized()
	return Transform3D(Basis(x * radius, y, x.cross(dir) * radius), (a + b) / 2)


func _place_links() -> void:
	var many := _links.multimesh
	many.instance_count = m.world.links.size()
	for i in m.world.links.size():
		var l: BuildWorld.LogicLink = m.world.links[i]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), _link_points[l.from])
				if l.port in ["belt", "cable", "rope"]  # drawn as real ones
				else between(_link_points[l.from], _link_points[l.to], LINK_WIDTH))


func _show_signals() -> void:
	if _shown == sim.version:
		return
	_shown = sim.version
	for id in _lamps:
		_lamps[id].material_override = _lamp_on if sim.signal_of(id) else _lamp_off
	for id in _chests:
		traps.open_chest(id, sim.signal_of(id))
	for id in _levers:
		_levers[id].rotation_degrees.x = 40 if sim.signal_of(id) else -40
	for i in m.world.links.size():
		var l: BuildWorld.LogicLink = m.world.links[i]
		var reset := l.port == "reset"
		_links.multimesh.set_instance_color(i,
				(Color(1, 0.55, 0.2) if reset else Color(0.25, 1, 0.9)) if sim.signal_of(l.from)
				else (Color(0.45, 0.30, 0.18) if reset else Color(0.28, 0.36, 0.38)))
	m.flames.light_up(m.segment, sim)


# ---------- every frame ----------
func _process(delta: float) -> void:
	_links.visible = m.ui.tab == "Machines" and not m.player.playing
	if m.tools.kind != Kind.LINK or not _links.visible:
		cancel()
	view.marks = not m.player.playing
	for id in _secret:
		_lamps[id].visible = not m.player.playing
	_show_demo()
	if not turning.ids.is_empty():
		for id in _wheels:
			turning.set_worked(id, _someone_in(_wheels[id]))
		turning.update(delta, sim)
		view.refresh()
		mech.update(delta)
		_lift(delta)
	if not power.ids.is_empty():
		power.update(delta, turning, sim)
		wiring.refresh(delta)
	if sim.count() == 0:
		return
	sim.set_night(m.is_night())
	for id in _plates:
		var box := _plates[id].grow(0.1)
		box.position.y -= 0.1
		box.size.y += 0.3
		sim.set_pressed(id, _someone_in(box))
	for id in _movers:
		var zone := sim.clear_zone(id)
		zone.position.y -= 0.2
		zone.size.y += 0.2
		sim.set_blocked(id, _someone_in(zone))
	sim.update(delta)
	for id in _movers:
		var open := sim.openness(id)
		var node := _movers[id]
		if _lids.has(id):
			traps.swing(id, open)
		elif _doors.has(id):
			if node.rotation.y != -open * PI / 2:
				node.rotation.y = -open * PI / 2
		elif node.position.y != open * 2.6:
			node.position.y = open * 2.6
	_show_signals()


## Drawbridges, lifts and winches. A lift takes the player along.
func _lift(delta: float) -> void:
	if movers.movers.is_empty():
		return
	var bodies: Array[Vector3] = [m.pawn.position]
	var on: Movers.Mover = null
	if m.player.playing:
		bodies.append(m.player.position)
		for mover in movers.movers:
			if Movers.carries(mover, m.player.position) and m.player.velocity.y <= 0.01:
				on = mover
	movers.update(delta, bodies, sim)
	lifting.refresh()
	if on != null:
		m.player.position.y = Movers.platform_box(on.shape, on.pos).end.y


## While H is held: how the part under the cursor works, or else the one in hand.
func _show_demo() -> void:
	if m.player.playing or m.ui.tab != "Machines" or not Input.is_physical_key_pressed(KEY_H) \
			and not Input.is_key_pressed(KEY_H):
		demo.close()
		return
	if demo.visible:
		return
	var hit := m.tools.hit_at(m.tools.mouse)
	var over := "" if hit == null else DecorShape.type_of(m.world.decor_by_id(hit.decor_id))
	if not demo.open(over) and not demo.open(m.tools.id if m.tools.kind == Kind.PART else ""):
		m.say("Hold H over a shaft, cog or other rotating part to see how it works.")


## Are the player's or the pawn's feet inside this box?
func _someone_in(box: AABB) -> bool:
	return box.has_point(m.pawn.position) or (m.player.playing and box.has_point(m.player.position))


# ---------- tools ----------
func cancel() -> void:
	_link_from = 0
	_preview.visible = false


func _def(id: int) -> MachineCatalog.MachineDef:
	return MachineCatalog.def_of(m.world.decor_by_id(id)) if id > 0 else null


func _sends(id: int) -> bool:
	var def := _def(id)
	return def != null and def.has_output


## "belt" for a pulley, "cable" for an electrical part, "rope" for a winch, else "".
func _tie(id: int) -> String:
	return BuildWorld._tie(m.world.decor_by_id(id))


func _usable(id: int) -> bool:
	var def := _def(id)
	return def != null and def.usable


func _name(id: int) -> String:
	var d: Variant = m.world.decor_by_id(id)
	var def := MachineCatalog.def_of(d)
	return def.name if def != null else DecorShape.def_of(d).name if DecorShape.def_of(d) != null else "part"


## A rotating part goes on the half-metre grid and snaps to the one it is clicked on.
func _rotating_target(hit: Picker.Hit) -> Array:
	var on: Variant = m.world.decor_by_id(hit.decor_id) if hit.decor_id > 0 else null
	var part := RotationParts.place(m.tools.id, hit.point, hit.normal, m.tools.quarter_turns(),
			on if RotationParts.is_part(DecorShape.type_of(on)) else {})
	if part.is_empty():
		return [part, false]
	var fits := m.world.mounted(part)
	if m.tools.id == "mech_windmill":  # the sails need room above the ground
		var box := DecorShape.bounds(part)
		fits = fits and box.position.y > m.world.terrain.highest_under(box)
	for d: Variant in m.world.decor:
		if fits and MachineCatalog.def_of(d) != null and RotationParts.clash(part, d):
			fits = false
	return [part, fits]


## A trapdoor replaces 1 x 1 m of floor.
func _trapdoor_target(hit: Picker.Hit) -> Array:
	var pos := hit.point.snapped(Vector3(0.5, 0, 0.5)) - Vector3(0, 0.1, 0)
	var part := MachineCatalog.part_json(m.tools.id, pos, m.tools.quarter_turns() % 4 * PI / 2)
	_why_not = "A trapdoor goes in a floor." if hit.normal.y < 0.5 else Traps.trapdoor_problem(m.world, part)
	var box := DecorShape.bounds(part).grow(-0.005)
	if _why_not == "" and m.world.decor.any(func(d: Variant) -> bool:
			return MachineCatalog.def_of(d) != null and DecorShape.bounds(d).intersects(box)):
		_why_not = "Something is in the way."
	return [part, _why_not == ""]


## The part in hand where the cursor is: flat on a wall's face, or standing with the
## R rotation. [entry, whether it fits]
func _target(hit: Picker.Hit) -> Array:
	var def := MachineCatalog.parts[m.tools.id]
	if def.kind == Part.ROTATING:
		return _rotating_target(hit)
	if def.kind == Part.TRAPDOOR:
		return _trapdoor_target(hit)
	var on_wall := absf(hit.normal.y) < 0.5
	var snap := 0.5 if def.moves or m.tools.id in ["trap_spikes", "trap_shock"] else 0.25
	var pos := hit.point.snapped(Vector3(snap, 0, snap))
	var part: Dictionary
	if on_wall:
		if absf(hit.normal.z) > 0.5:
			pos.z = hit.point.z
		else:
			pos.x = hit.point.x
		var before := hit.point + hit.normal * 0.1
		pos.y = maxf(m.world.terrain.height_at(before.x, before.z), snappedf(hit.point.y, 0.25) - def.size.y / 2)
		part = MachineCatalog.part_json(m.tools.id, pos, atan2(hit.normal.x, hit.normal.z), true)
	else:
		if hit.ground:
			pos.y = m.world.terrain.height_at(pos.x, pos.z)
		part = MachineCatalog.part_json(m.tools.id, pos + m.tools.nudge,
				m.tools.quarter_turns() * PI / 2 if def.kind in [Part.TRAP, Part.TRIPWIRE, Part.ELECTRIC] else m.tools.yaw())
	var fits := not (on_wall and def.floor_only) and hit.normal.y > -0.5 and m.world.mounted(part)
	var box := DecorShape.bounds(part).grow(-0.005)
	for d: Variant in m.world.decor:
		if not fits or MachineCatalog.def_of(d) == null:
			continue
		if RotationParts.clash(d, part) if RotationParts.is_part(d.type) else DecorShape.bounds(d).grow(-0.005).intersects(box):
			fits = false
	return [part, fits]


func show_ghost(hit: Picker.Hit) -> bool:
	var tool := m.tools.kind
	if not tool in TOOLS:
		return false
	if tool == Kind.PART:
		var target := _target(hit)
		if target[0].is_empty():
			m.ghost.clear()
		elif RotationParts.is_part(m.tools.id):
			m.ghost.show_mesh(RotationView.still_mesh(target[0]), Vector3.ZERO, target[1])
		else:
			m.ghost.show_box(DecorShape.bounds(target[0]), target[1])
		return true
	var id := hit.decor_id
	var over := _link_points.has(id)
	var ok := false
	if over:
		if tool == Kind.USE:
			ok = _usable(id)
			var state := " ".join([turning.describe(id), power.describe(id), movers.describe(id)]).strip_edges()
			if state != "":
				m.say(state)
		elif tool == Kind.LINK and _link_from != 0:
			ok = id == _link_from or m.world.link_problem(_link_from, id) == ""
		elif tool == Kind.LINK:
			ok = _sends(id) or _tie(id) != ""
		else:
			ok = _sends(id) or RotationParts.is_source(turning.kind_of(id)) or Movers.is_mover(turning.kind_of(id)) or _def(id) != null and (_def(id).moves
					or _def(id).kind == Part.TRAP or _def(id).kind == Part.ELECTRIC and _def(id).has_input)
	if over and (ok or _link_from != 0):
		m.ghost.show_box(m.picker.box_of_decor(id).grow(0.03), ok)
	else:
		m.ghost.clear()
	_preview.visible = _link_from != 0
	if _preview.visible:
		_preview.transform = between(_link_points[_link_from], _link_points[id] if over else hit.point, LINK_WIDTH)
	return true


func click(hit: Picker.Hit, pressed: bool) -> bool:
	var tool := m.tools.kind
	if not tool in TOOLS:
		return false
	if hit == null:
		return true
	var id := hit.decor_id
	if tool == Kind.LINK:
		_click_link(id, pressed)
	elif not pressed:
		return true
	elif tool == Kind.PART:
		var target := _target(hit)
		if target[1]:
			if m.tools.id == "trap_trapdoor":
				m.world.place_trapdoor(target[0])
			else:
				m.world.place_decor(target[0])
			m.tools.nudge = Vector3.ZERO
			m.changed()
		else:
			m.say(_misfit(target[0]) if RotationParts.is_part(m.tools.id) else _why_not if m.tools.id == "trap_trapdoor" else "This part stands on the floor and needs free space." if MachineCatalog.parts[m.tools.id].floor_only
					else "This part needs a wall or floor behind it and free space.")
	elif tool == Kind.USE:
		use(id)
	elif id > 0:
		_adjust(id, Input.is_key_pressed(KEY_SHIFT))
	return true


func _misfit(part: Dictionary) -> String:
	if m.tools.id == "mech_blade" and part.is_empty():
		return "A swinging blade needs a level axle. R turns it."
	if m.tools.id == "mech_windmill" and (part.is_empty() or m.world.mounted(part)):
		return "A windmill goes high on a wall or on the end of a shaft, with 2.5 m free around its hub."
	if part.is_empty():
		return "This part can't go on that side."
	return "Something is in the way." if m.world.mounted(part) else "This part needs a wall, floor or other rotating part to hold on to."


func use(id: int) -> bool:
	if not sim.use(id) and not turning.use(id):
		return false
	m.say("Used %s." % _name(id))
	return true


## Drag from one part to the next, or click one and then the other.
func _click_link(id: int, pressed: bool) -> void:
	var part := _link_points.has(id)
	if _link_from == 0:
		if not pressed or not part:
			return
		if _tie(id) != "":
			_link_from = id
			m.say("Now pick the %s. Esc cancels." % {"belt": "pulley at the other end of the belt",
					"cable": "electrical part at the other end of the cable", "rope": "portcullis to hang on the rope"}[_tie(id)])
		elif _sends(id):
			_link_from = id
			m.say("From %s: now pick the part it should drive. Esc cancels." % _name(id))
		else:
			m.say("%s sends no signal. Start from a lever, sensor or gate." % _name(id))
		return
	if id == _link_from:
		return  # the release of the first click
	if not part:
		if pressed:
			cancel()
			m.say("Link cancelled.")
		return
	var from := _link_from
	cancel()
	var problem := m.world.link_problem(from, id)
	if problem != "":
		m.say(problem + ".")
		return
	var def := _def(id)
	var latch := def != null and MachineCatalog.has_reset(def.kind)
	var port: Variant = m.world.cycle_link(from, id)
	var what := "Link removed" if port == null else "Linked to reset" if port == "reset" \
			else "Linked to set" if latch and def.kind == Part.LATCH else "Linked"
	m.changed()
	if _tie(from) != "":
		var what_kind := _tie(from).capitalize()
		m.say("%s taken off." % what_kind if port == null
				else "%s on. Link the same two parts again to take it off." % what_kind)
		return
	m.say("%s: %s to %s. %s" % [what, _name(from), _name(id),
			"Link again to step through %s, reset, none." % ("set" if def.kind == Part.LATCH else "fire") if latch else "Link again to remove."])


func _adjust(id: int, shift: bool) -> void:
	var def := _def(id)
	var kind := turning.kind_of(id)
	if kind == RotationParts.Kind.LIFT and not shift:
		var steps := Movers.RISES
		var rise := steps[(steps.find(Movers.rise_of(m.world.decor_by_id(id))) + 1) % steps.size()]
		m.world.set_decor_field(id, "rise", rise)
		m.changed()
		var room := movers.find(id).reach
		m.say("Lift: rises %d m%s. Shift+click turns it round." % [int(rise),
				"" if room >= rise else ", but has room for only %s m" % String.num(room, 1)])
		return
	if RotationParts.is_source(kind) or Movers.is_mover(kind):
		m.world.set_decor_field(id, "inv", null if LogicSim._flag(m.world.decor_by_id(id), "inv") else true)
		m.changed()
		m.say("%s: now %s the other way." % [def.name, "turns" if RotationParts.is_source(kind) else "moves"])
		return
	if kind == RotationParts.Kind.SENSOR and not shift:
		var steps := RotationParts.SENSOR_STEPS
		var now := steps.find(JsonText.num(m.world.decor_by_id(id).get("rpm")))
		var least := steps[(now + 1) % steps.size()]
		m.world.set_decor_field(id, "rpm", least if least > 0 else null)
		m.changed()
		m.say("%s: on %s. Shift+click inverts it." % [def.name,
				"from %d rpm" % int(least) if least > 0 else "at any speed"])
		return
	if def != null and def.kind == Part.TRAP:
		var now := Traps.rearm_of(m.world.decor_by_id(id))
		var next := -1.0 if now >= MachineCatalog.TIME_STEPS[-1] else MachineCatalog.next_time(now)
		m.world.set_decor_field(id, "time", next)
		m.changed()
		m.say("%s: %s" % [def.name, "ready again %s s after a strike." % String.num(next, 2) if next > 0
				else "strikes once, then needs a reset link."])
		return
	if def != null and def.moves:
		var held := not LogicSim._flag(m.world.decor_by_id(id), "inv")
		m.world.set_decor_field(id, "inv", true if held else null)
		m.changed()
		m.say("%s: %s" % [def.name, "open until its signal comes on." if held else "shut until its signal comes on."])
		return
	if def != null and def.kind == Part.ELECTRIC and def.has_input:
		var off := not LogicSim._flag(m.world.decor_by_id(id), "inv")
		m.world.set_decor_field(id, "inv", true if off else null)
		m.changed()
		m.say("%s: a signal switches it %s." % [def.name, "off" if off else "on"])
		return
	if def == null or not def.has_output:
		m.say("Nothing to adjust on that part.")
		return
	if def.timed and not shift:
		var time := MachineCatalog.next_time(sim.time_of(id))
		m.world.set_decor_field(id, "time", time)
		m.say("%s: %s s. Shift+click inverts it." % [def.name, String.num(time, 2)])
	else:
		var inverted := not LogicSim._flag(m.world.decor_by_id(id), "inv")
		m.world.set_decor_field(id, "inv", true if inverted else null)
		m.say("%s: output %s." % [def.name, "inverted" if inverted else "normal"])
	m.changed()


## Play mode: work the nearest lever or button within reach of a point.
func use_nearest(from: Vector3) -> bool:
	var best := 0
	var reach := 1.8
	for id in _link_points:
		var d := _link_points[id].distance_to(from)
		if d < reach and _usable(id):
			reach = d
			best = id
	return best != 0 and use(best)
