## The machines of the building in the editor: MachineWorks plus the place, link, adjust
## and use tools, and the count of what traps did to the player in Play. All links are
## one draw call.
class_name Machines
extends MachineWorks

const Kind := BuildTools.Kind
const TOOLS := [Kind.PART, Kind.LINK, Kind.ADJUST, Kind.USE]
const TABS := ["Machines", "Power"]
const LINK_WIDTH := 0.045
## What Adjust steps through on clockwork, see PartSettings. Shift+click turns the part round or inverts its signal.
const CLOCK_STEPS := {RotationParts.Kind.WEIGHT: "rise", RotationParts.Kind.HOURGLASS: "time", RotationParts.Kind.WATER_CLOCK: "time",
		RotationParts.Kind.CAM: "lobes", RotationParts.Kind.ROD: "rise", RotationParts.Kind.ESCAPEMENT: "time", RotationParts.Kind.GOVERNOR: "rpm"}
const HARM_NAMES := {"pierce": "piercing", "fire": "fire", "slash": "slashing", "crush": "crushing", "shock": "shock"}

enum Who { PAWN, PLAYER }

var m: Main
var demo := PartDemo.new()  # shown by the UI while H is held
var hits := 0
var lost := 0.0  ## health lost in this round of Play

var _link_points: Dictionary[int, Vector3] = {}  # every part and light: its middle
var _anchors: Dictionary[int, Vector3] = {}  # of the same: Cutaway.anchor
var _links := MultiMeshInstance3D.new()
var _preview := MeshInstance3D.new()
var _link_from := 0
var _why_not := ""  # a trapdoor doesn't fit
var _playing := false
var _crates_seen := -1


func _init(main: Main) -> void:
	super()
	m = main
	lifting.make_load = func(id: int, _load: MovingLoad) -> Node3D:
		return AttachTool.node_of(m.world.structure_of(id), m.world.thin)
	harmed.connect(_count)
	add_child(ClockSound.new(self))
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


func sync() -> void:
	_link_points.clear()
	_anchors.clear()
	for d: Variant in m.world.decor:
		var box := DecorShape.bounds(d)
		if DecorShape.has_bounds(box) and (MachineCatalog.def_of(d) != null or MachineCatalog.is_light(DecorShape.type_of(d))):
			_link_points[DecorShape.id_of(d)] = box.get_center()
			_anchors[DecorShape.id_of(d)] = Cutaway.anchor(d)
	if not _link_points.has(_link_from):
		_link_from = 0
	_place_links()
	set_up(m.world, m.is_night())
	m.picker.movers = movers
	apply_cut()
	_crates_seen = -1


func apply_cut() -> void:
	for id in _nodes:
		_nodes[id].visible = _nodes[id].position.y < m.cut() and not m.hidden.hides_part(id) \
				and not m.cutaway.cut.hides(_anchors[id])
	piping.set_cut(minf(m.cut(), 1e6))
	view.set_cut(minf(m.cut(), 1e6))
	traps.set_cut(m.cut())
	wiring.set_cut(m.cut())
	wire_view.set_cut(m.cut())
	lifting.set_cut(m.cut())
	hoisting.set_cut(m.cut())
	crew.set_cut(m.cut())
	clock_view.set_cut(m.cut())


# ---------- looks ----------
## The building's own material, whose texture runs on from block to block.
func like_floor(parent: Node3D, _id: int, box: AABB, around: AABB) -> void:
	var color := Color(0.42, 0.52, 0.30)  # bare ground
	var tile := BuilderCatalog.tile_for_material("plaster")
	var look := [color, Vector2(tile, BuilderCatalog.TILE_LUM[tile])]
	var on := MachineTable.surface_at(m.world, around)
	if not on.is_empty():
		look = BuilderCatalog.look(on[0], on[1])
	var data := MeshData.new()
	data.box(box, look[0], look[1])
	var node := MeshInstance3D.new()
	node.mesh = data.to_mesh()
	node.material_override = ChunkRenderer.material
	parent.add_child(node)


func _place_links() -> void:
	var many := _links.multimesh
	many.instance_count = m.world.links.size()
	for i in m.world.links.size():
		var l: MachineSite.LogicLink = m.world.links[i]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), _link_points[l.from])
				if l.port in ["belt", "cable", "rope"]  # drawn as real ones
				else between(_link_points[l.from], _link_points[l.to], LINK_WIDTH))


func _signals_shown() -> void:
	for i in m.world.links.size():
		var l: MachineSite.LogicLink = m.world.links[i]
		var reset := l.port == "reset"
		_links.multimesh.set_instance_color(i,
				(Color(1, 0.55, 0.2) if reset else Color(0.25, 1, 0.9)) if sim.signal_of(l.from)
				else (Color(0.45, 0.30, 0.18) if reset else Color(0.28, 0.36, 0.38)))
	m.flames.light_up(m.segment, sim, m.cutaway.cut)


# ---------- every frame ----------
func _process(delta: float) -> void:
	if m.player.playing != _playing:
		_playing = m.player.playing
		marks = not _playing
		hits = 0
		lost = 0
		traps.forget()
		if _playing:
			clock.start_round(movers)
		else:
			clock.end_round(movers)
		cranes.reset()  # a round starts and ends with the crates where you put them
		hoisting.refresh()
	_links.visible = m.ui.open_tab() in TABS and not _playing
	traps.show_zones(_links.visible)
	if m.tools.kind != Kind.LINK or not _links.visible:
		cancel()
	_show_demo()
	sim.set_night(m.is_night())
	if _playing:
		step(delta, [Who.PAWN, Who.PLAYER], [m.pawn.position, m.player.position], 1)
		if lifted.has(Who.PLAYER) and m.player.velocity.y <= 0.01:
			m.player.position.y = lifted[Who.PLAYER]
		if carried.has(Who.PLAYER) and m.player.velocity.y <= 0.01:
			m.player.position = carried[Who.PLAYER]
	else:
		step(delta, [Who.PAWN], [m.pawn.position], 1)
	if _crates_seen != cranes.version:
		_crates_seen = cranes.version
		for crate in cranes.crates:
			m.picker.move_decor(crate.id, crate.box())
	if carried.has(Who.PAWN):
		m.pawn.ride(carried[Who.PAWN])


## What bearings and pistons carry and where it is, for NavGrid.
func loads_now() -> Array:
	return movers.movers.filter(func(p: Movers.Mover) -> bool: return p.load != null).map(
			func(p: Movers.Mover) -> Array: return [p.load, Movers.pose(p)])


func _count(id: int, _body: int, harm: String, amount: float, first: bool) -> void:
	var d: Dictionary = m.world.decor_by_id(id)
	hits += int(first)
	lost += amount
	if d.type == Steam.BOILER:
		m.say("The boiler burst: %d %s damage. Hits: %d, health lost: %d." % [amount, HARM_NAMES[harm], hits, roundi(lost)])
		return
	m.say("%s: %s. Hits: %d, health lost: %d." % [name_of(id),
			("%d %s damage" if Traps.row_of(d.type).has("hit") else "%d %s damage a second") % [Traps.hurt_of(d), HARM_NAMES[harm]],
			hits, roundi(lost)])


## While H is held: how the part under the cursor works, or else the one in hand.
func _show_demo() -> void:
	if m.player.playing or not m.ui.open_tab() in TABS or not Input.is_physical_key_pressed(KEY_H) \
			and not Input.is_key_pressed(KEY_H):
		demo.close()
		return
	if demo.visible:
		return
	var hit := m.tools.hit_at(m.tools.mouse)
	var over := "" if hit == null else DecorShape.type_of(m.world.decor_by_id(hit.decor_id))
	if not demo.open(over) and not demo.open(m.tools.id if m.tools.kind == Kind.PART else ""):
		m.say("Hold H over a shaft, cog or other rotating part to see how it works.")


# ---------- tools ----------
func busy() -> bool:
	return _link_from != 0


func cancel() -> void:
	_link_from = 0
	_preview.visible = false


func _def(id: int) -> MachineCatalog.MachineDef:
	return MachineCatalog.def_of(m.world.decor_by_id(id)) if id > 0 else null


## A pump, or a cask or valve: Adjust has something to set.
func _flows(id: int) -> bool:
	return turning.kind_of(id) in [RotationParts.Kind.PUMP, RotationParts.Kind.HOSE] or _def(id) != null and _def(id).kind == Part.FLOW and DecorShape.type_of(m.world.decor_by_id(id)) != "flow_pipe"


func _sends(id: int) -> bool:
	var def := _def(id)
	return def != null and def.has_output


## "belt" for a pulley, "cable" for an electrical part, "rope" for a winch or pulley block, else "".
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
	var on: Variant = m.world.decor_by_id(hit.decor_id) if hit.decor_id > 0 and not hit.riding else null
	if m.tools.id == "mech_sail":
		return _sail_target(hit, on)
	var point := hit.point
	var normal := hit.normal
	if m.tools.overhead and normal.y > 0.5 and on == null:
		var above := BuilderOps.ceiling_above(m.world, point)
		if above < INF:
			point.y = above
			normal = Vector3.DOWN
	if m.tools.id == "mech_engine" and DecorShape.type_of(on) == Steam.BOILER and absf(normal.y) < 0.5:
		# Not into the floor that its stack stands on.
		point.y = maxf(point.y, steam.foot_of(DecorShape.id_of(on)) + 0.6)
	var part := RotationParts.place(m.tools.id, point, normal, m.tools.quarter_turns(),
			on if RotationParts.is_part(DecorShape.type_of(on)) else {})
	return [part, not part.is_empty() and _fits(part)]


## A pipe, valve or cask, on the same grid.
func _flow_target(hit: Picker.Hit) -> Array:
	var on: Variant = m.world.decor_by_id(hit.decor_id) if hit.decor_id > 0 else null
	var point := hit.point
	if RotationParts.is_part(DecorShape.type_of(on)):  # beside the cell of a thin shaft, not in it
		var space := RotationParts.hold_box(on)
		var axis := hit.normal.abs().max_axis_index()
		point[axis] = space.end[axis] if hit.normal[axis] > 0 else space.position[axis]
	if m.tools.id.begins_with("steam_") and DecorShape.type_of(on) in [Steam.BOILER, Steam.FIREBOX] and absf(hit.normal.y) > 0.5:
		var under := DecorShape.bounds(on).get_center()  # square on top of it or below it
		point.x = under.x
		point.z = under.z
	var part := FlowParts.place(m.tools.id, point, hit.normal)
	return [part, _fits(part)]


func _fits(part: Dictionary) -> bool:
	var fits := m.world.mounted(part)
	if m.tools.id in ["mech_water_wheel", "mech_large_water_wheel"]:
		fits = fits and _room_to_turn(RotationParts.shape_of(part))
	if m.tools.id == "mech_windmill":  # the sails need room above the ground
		var box := DecorShape.bounds(part)
		fits = fits and box.position.y > m.world.terrain.highest_under(box)
	var box := DecorShape.bounds(part).grow(-0.01)
	if fits and part.get("type") == "mech_worker":
		fits = not m.world.touches_anything(DecorShape.bounds(part).grow(-0.06))
	for d: Variant in m.world.decor:
		if fits and MachineCatalog.def_of(d) != null and not Wires.is_wire(d) and (RotationParts.clash(part, d)
				if RotationParts.is_part(part.type) or RotationParts.is_part(d.type)
				else DecorShape.bounds(d).grow(-0.01).intersects(box)):
			fits = false
	return fits


## The hub under the cursor with one sail more, or with Shift one less. [hub, fits]
func _sail_target(hit: Picker.Hit, on: Variant) -> Array:
	_why_not = "Sails go on a windmill hub."
	if DecorShape.type_of(on) != "mech_hub":
		return [{}, false]
	if Input.is_key_pressed(KEY_SHIFT):
		_why_not = "This hub has no sails."
		var less := RotationParts.without_sail(on)
		return [less, not less.is_empty()]
	var shape := RotationParts.shape_of(on)
	var out := hit.point - shape.centre
	out[shape.axis] = 0
	var longer := out.length() > 0.4 and not shape.sails.is_empty()
	var part := RotationParts.with_sail(on, longer)
	if part.is_empty():
		_why_not = "The arms can't get longer. Click the hub for another arm." if longer \
				else "This hub has all its arms. Click a sail to make them longer."
		return [part, false]
	_why_not = "The sails need more room to turn."
	var fits := _room_to_turn(RotationParts.shape_of(part))
	for d: Variant in m.world.decor:
		if fits and not is_same(d, on) and MachineCatalog.def_of(d) != null and RotationParts.clash(part, d):
			fits = false
	return [part, fits]


## Nothing built and no ground in the way of a wheel or sails.
func _room_to_turn(shape: RotationParts.Shape) -> bool:
	return RotationParts.sweep(shape).all(func(box: AABB) -> bool:
		return box.position.y > m.world.terrain.highest_under(box) - 0.01 and not m.world.touches_anything(box.grow(-0.05)))


## A trapdoor replaces 1 x 1 m of floor.
func _trapdoor_target(hit: Picker.Hit) -> Array:
	var pos := hit.point.snapped(Vector3(0.5, 0, 0.5)) - Vector3(0, 0.1, 0)
	var part := MachineCatalog.part_json(m.tools.id, pos, m.tools.quarter_turns() % 4 * PI / 2)
	_why_not = "A trapdoor goes in a floor." if hit.normal.y < 0.5 else Trapdoors.problem(m.world, part)
	var box := DecorShape.bounds(part).grow(-0.005)
	if _why_not == "" and m.world.decor.any(func(d: Variant) -> bool:
			return MachineCatalog.def_of(d) != null and not Wires.is_wire(d) and DecorShape.bounds(d).intersects(box)):
		_why_not = "Something is in the way."
	return [part, _why_not == ""]


## The part in hand where the cursor is, turned to suit the floor, wall or ceiling there.
## [entry, whether it fits]
func _target(hit: Picker.Hit) -> Array:
	var def := MachineCatalog.parts[m.tools.id]
	if def.kind == Part.ROTATING:
		return _rotating_target(hit)
	if def.kind == Part.FLOW:
		return _flow_target(hit)
	if def.kind == Part.TRAPDOOR:
		return _trapdoor_target(hit)
	var face := "wall" if absf(hit.normal.y) < 0.5 else "ceiling" if hit.normal.y < 0 else "floor"
	var tiles := m.tools.id in ["trap_spikes", "trap_shock"]
	var snap := 0.5 if def.moves or tiles or m.tools.id == "mech_crate" else 0.25
	var pos := hit.point.snapped(Vector3(snap, 0, snap))
	var yaw := m.tools.quarter_turns() * PI / 2 if def.kind in [Part.TRAP, Part.TRIPWIRE, Part.ELECTRIC] else m.tools.yaw()
	_why_not = ""
	if face == "wall":
		yaw = atan2(hit.normal.x, hit.normal.z)
		if absf(hit.normal.z) > 0.5:
			pos.z = hit.point.z
		else:
			pos.x = hit.point.x
		var before := hit.point + hit.normal * 0.1
		var half := (def.size.z if tiles else def.size.y) / 2
		pos.y = maxf(m.world.terrain.height_at(before.x, before.z) + half, snappedf(hit.point.y, snap))
	elif face == "floor":
		if hit.ground:
			pos.y = m.world.terrain.height_at(pos.x, pos.z)
		if m.tools.overhead and not def.floor_only:
			var above := BuilderOps.ceiling_above(m.world, pos)
			if above < INF:
				face = "ceiling"
				pos.y = above
			else:
				_why_not = BuildTools.NO_CEILING
		pos += m.tools.nudge
	if def.floor_only and face != "floor":
		_why_not = "This part only works on a floor."
	var part := MachineCatalog.part_json(m.tools.id, pos, yaw) if def.floor_only \
			else MachineCatalog.face_json(m.tools.id, pos, face, yaw)
	var fits := _why_not == "" and m.world.mounted(part)
	var box := DecorShape.bounds(part).grow(-0.005)
	for d: Variant in m.world.decor:
		if not fits or MachineCatalog.def_of(d) == null or Wires.is_wire(d):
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
			var state := state_of(id)
			if state != "":
				m.say(state)
		elif tool == Kind.LINK and _link_from != 0:
			ok = id == _link_from or m.world.link_problem(_link_from, id) == ""
		elif tool == Kind.LINK:
			ok = _sends(id) or _tie(id) != ""
		else:
			ok = _sends(id) or RotationParts.is_source(turning.kind_of(id)) or Movers.is_mover(turning.kind_of(id)) or CLOCK_STEPS.has(turning.kind_of(id)) or turning.kind_of(id) in [RotationParts.Kind.CRANE, RotationParts.Kind.RATCHET, RotationParts.Kind.SLUICE] or _def(id) != null and (_def(id).moves
					or _def(id).kind == Part.TRAP or _flows(id) or _def(id).kind == Part.ELECTRIC and _def(id).has_input)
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
			elif m.tools.id == "mech_sail":
				m.world.replace_decor(id, target[0])
				var sails := RotationParts.sail_count(target[0])
				m.say("Windmill: %d sail%s, up to %d power in a normal wind." % [sails, "" if sails == 1 else "s", sails * 12])
			else:
				m.world.place_decor(target[0])
			m.tools.nudge = Vector3.ZERO
			m.changed()
		else:
			m.say(_why_not if m.tools.id == "mech_sail" else _misfit(target[0]) if RotationParts.is_part(m.tools.id) or FlowParts.is_part(m.tools.id) else _why_not if _why_not != "" else "This part stands on the floor and needs free space." if MachineCatalog.parts[m.tools.id].floor_only
					else "This part needs a floor, wall or ceiling to hold on to and free space.")
	elif tool == Kind.USE:
		use(id)
	elif id > 0:
		_adjust(id, Input.is_key_pressed(KEY_SHIFT))
	return true


## What a part is doing now, "" for one that does nothing.
func state_of(id: int) -> String:
	if wires.run_of.has(id):
		return _describe_wire(id)
	var said := " ".join([turning.describe(id), power.describe(id), movers.describe(id), clock.describe(id), cranes.describe(id),
			workshop.describe(id), steam.describe(id), flow.describe(id)].filter(func(s: String) -> bool: return s != ""))
	if said == "" and _def(id) != null and (_def(id).has_input or _def(id).has_output):
		if _def(id).moves:
			return "Open." if sim.openness(id) == 1 else "Shut." if sim.openness(id) == 0 else "%d%% open." % roundi(sim.openness(id) * 100)
		return "Signal on." if sim.signal_of(id) else "Signal off."
	return said


func _describe_wire(id: int) -> String:
	var run := wires.run_of[id]
	var text := "%s, %.1f m." % [_def(id).name, run.tiles.size() * Wires.TILE]
	var net := power.net_of(id)
	if net.supply > 0 or net.room > 0 or net.demand > 0:
		text += " Power: makes %d, uses %d%s." % [roundi(net.supply), roundi(net.demand),
				", not enough" if net.state == ElectricSim.State.SHORT else ""]
	if not run.senders.is_empty():
		text += " Signal: %s, to %d parts." % ["on" if wires.signal_on(id, sim) else "off", run.takers.size()]
	return text if text.contains(":") else text + " Nothing on it makes power or sends a signal yet."


func _misfit(part: Dictionary) -> String:
	if m.tools.id == "mech_blade" and part.is_empty():
		return "A swinging blade needs a level axle. R turns it."
	if m.tools.id == "mech_windmill" and (part.is_empty() or m.world.mounted(part)):
		return "A windmill goes high on a wall or on the end of a shaft, with 2.5 m free around its hub."
	if m.tools.id == "mech_hub" and part.is_empty():
		return "A windmill hub goes on a wall or on the end of a shaft."
	if m.tools.id in ["mech_water_wheel", "mech_large_water_wheel"] and not part.is_empty() and m.world.mounted(part):
		return "A water wheel needs free space to turn in."
	if part.is_empty():
		return "This part can't go on that side."
	if RotationParts.stands(part.type) and not m.world.mounted(part):
		return "%s stands on the floor, with the axle %s m above it." % [MachineCatalog.def_of(part).name, String.num(RotationParts.AXLE, 2)]
	return "Something is in the way." if m.world.mounted(part) else "This part needs a wall, floor or other machine part to hold on to."


func use(id: int, from := Vector3.INF) -> bool:
	if not super(id, from):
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
					"cable": "electrical part at the other end of the cable", "rope": "portcullis to hang on the rope, or a pulley block for it to go over"}[_tie(id)])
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
	if CLOCK_STEPS.has(kind) and not shift:
		var field: String = CLOCK_STEPS[kind]
		for s in PartSettings.of(m.world.decor_by_id(id)):
			if s.field == field:
				var next := (s.now + 1) % s.values.size()
				m.world.set_decor_field(id, field, s.saved(next))
				m.changed()
				m.say("%s: %s %s.%s" % [def.name, s.title.to_lower(), s.texts[next].to_lower(),
						" Shift+click inverts its signal." if def.has_output else " Shift+click sets whether it starts full." if kind == RotationParts.Kind.WATER_CLOCK
						else "" if kind == RotationParts.Kind.GOVERNOR else " Shift+click turns it round."])
		return
	if kind in [RotationParts.Kind.RATCHET, RotationParts.Kind.SLUICE]:
		m.world.set_decor_field(id, "inv", null if LogicSim._flag(m.world.decor_by_id(id), "inv") else true)
		m.changed()
		m.say("%s: now %s the other way." % [def.name, "holds" if kind == RotationParts.Kind.RATCHET else "opens"])
		return
	if Movers.is_carrier(kind) and not shift:
		var part: Dictionary = m.world.decor_by_id(id)
		if kind == RotationParts.Kind.PISTON:
			var stroke := Movers.STROKES[(Movers.STROKES.find(Movers.stroke_of(part)) + 1) % Movers.STROKES.size()]
			m.world.set_decor_field(id, "rise", stroke)
			m.say("Piston: goes out %s m. Shift+click turns it round." % String.num(stroke, 1))
		else:
			var arc := Movers.ARCS[(Movers.ARCS.find(Movers.arc_of(part)) + 1) % Movers.ARCS.size()]
			m.world.set_decor_field(id, "arc", arc)
			m.say("Bearing: turns %s. Shift+click turns it round." % ("on and on" if arc == 360 else "%d degrees%s and stops" % [absi(int(arc)), " to the other side" if arc < 0 else ""]))
		m.changed()
		return
	if kind == RotationParts.Kind.LIFT and not shift:
		var steps := Movers.RISES
		var rise := steps[(steps.find(Movers.rise_of(m.world.decor_by_id(id))) + 1) % steps.size()]
		m.world.set_decor_field(id, "rise", rise)
		m.changed()
		var room := movers.find(id).reach
		m.say("Lift: rises %d m%s. Shift+click turns it round." % [int(rise),
				"" if room >= rise else ", but has room for only %s m" % String.num(room, 1)])
		return
	if NaturalPower.is_water(kind) and NaturalPower.falls(turning.drive_of(id)):
		m.say("%s: the liquid falling on it decides which way it turns." % def.name)
		return
	if def != null and FlowParts.HOLDS.has(m.world.decor_by_id(id).type):
		var fills: String = FlowParts.HOLDS[m.world.decor_by_id(id).type]
		var full := FlowSim.holds_of(m.world.decor_by_id(id)) == ""
		m.world.set_decor_field(id, "holds", fills if full else null)
		m.changed()
		m.say("%s: starts %s." % [def.name, "full of " + FlowSim.KINDS[fills].name if full else "empty"])
		return
	if def != null and _flows(id) and not shift and def.has_output:
		var kind_next := FlowSim.next_kind(FlowSim.holds_of(m.world.decor_by_id(id)))
		m.world.set_decor_field(id, "holds", kind_next if kind_next != "" else null)
		m.changed()
		m.say("Cask: %s. Shift+click inverts its signal." % ("starts empty" if kind_next == "" else "starts full of " + FlowSim.KINDS[kind_next].name))
		return
	if kind in [RotationParts.Kind.PUMP, RotationParts.Kind.HOSE] or def != null and _flows(id) and def.has_input:
		var turned := not LogicSim._flag(m.world.decor_by_id(id), "inv")
		m.world.set_decor_field(id, "inv", true if turned else null)
		m.changed()
		m.say("Hose pulley: drains and fills the other way round now." if kind == RotationParts.Kind.HOSE
				else "Bucket pump: now lifts %s." % ("down" if turned else "up") if kind == RotationParts.Kind.PUMP
				else "Valve: a signal %s it." % ("shuts" if turned else "opens"))
		return
	if kind == RotationParts.Kind.CRANE:
		var booms := Cranes.BOOMS
		var boom := booms[(booms.find(Cranes.boom_of(m.world.decor_by_id(id))) + 1) % booms.size()]
		m.world.set_decor_field(id, "boom", boom)
		m.changed()
		m.say("Crane: its boom reaches %d m." % int(boom))
		return
	if kind == RotationParts.Kind.WALKER:
		m.say("Adjust the treadwheel to turn it the other way.")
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


## Play mode: the nearest lever, button, chest, crank or free door within reach of a
## point: [id, metres], id 0 when there is none.
func nearest(from: Vector3, reach: float) -> Array:
	var best := 0
	for id in _link_points:
		var d := _link_points[id].distance_to(from)
		if d < reach and (_usable(id) or sim.swings_by_hand(id)):
			reach = d
			best = id
	return [best, reach]


## Play mode: work every part that has this key. False when none has.
func press_key(key: Key) -> bool:
	var any := false
	for d: Variant in m.world.decor:
		if d is Dictionary and d.has("key") and PartSettings.takes_key(d) and PartSettings.key_of(d) == key:
			any = use(DecorShape.id_of(d), m.player.position) or any
	return any


## What using a part does, for the button in Play.
func use_text(id: int) -> String:
	var def := _def(id)
	match def.kind:
		Part.DOOR: return "Close door" if sim.opens(id) else "Open door"
		Part.LEVER: return "Pull lever"
		Part.BUTTON: return "Press button"
		Part.CHEST: return "Close chest" if sim.signal_of(id) else "Open chest"
	match turning.kind_of(id):
		RotationParts.Kind.HOURGLASS: return "Turn hourglass over"
		RotationParts.Kind.WEIGHT: return "Stop weight" if clock.find(id).falling else "Let weight drop"
		RotationParts.Kind.WATER_CLOCK: return "Fill water clock"
	return "Turn %s" % def.name.to_lower()


## Is a door that only a signal moves within reach?
func signal_door_near(from: Vector3, reach: float) -> bool:
	for id in _link_points:
		if _link_points[id].distance_to(from) < reach and _def(id) != null and _def(id).kind == Part.DOOR \
				and not sim.swings_by_hand(id):
			return true
	return false
