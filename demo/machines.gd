## The machines of the building in the editor: MachineWorks plus the place, link, adjust
## and use tools, and the count of what traps did to the player in Play. All links are
## one draw call.
class_name Machines
extends MachineWorks

const Kind := BuildTools.Kind
const TOOLS := [Kind.PART, Kind.LINK, Kind.ADJUST, Kind.USE]
const LINK_WIDTH := 0.045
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


func _init(main: Main) -> void:
	super()
	m = main
	harmed.connect(_count)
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
	apply_cut()


func apply_cut() -> void:
	for id in _nodes:
		_nodes[id].visible = _nodes[id].position.y < m.cut() and not m.hidden.hides_part(id) \
				and not m.cutaway.cut.hides(_anchors[id])
	view.set_cut(minf(m.cut(), 1e6))
	traps.set_cut(m.cut())
	wiring.set_cut(m.cut())
	lifting.set_cut(m.cut())


# ---------- looks ----------
## The building's own material, whose texture runs on from block to block.
func like_floor(parent: Node3D, _id: int, box: AABB, around: AABB) -> void:
	var color := Color(0.42, 0.52, 0.30)  # bare ground
	var tile := BuilderCatalog.tile_for_material("plaster")
	var cell := MachineTable.floor_cell(m.world, around)
	if cell != null:
		var css: String = cell.paint if cell.paint is String else Catalog.materials[cell.mat].color
		tile = BuilderCatalog.tile_for_color(css) if cell.paint is String else BuilderCatalog.tile_for_material(cell.mat)
		color = BuilderCatalog.color(css, Color.WHITE)
	var data := MeshData.new()
	data.box(box, color, Vector2(tile, BuilderCatalog.TILE_LUM[tile]))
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
	_links.visible = m.ui.tab == "Machines" and not _playing
	traps.show_zones(_links.visible)
	if m.tools.kind != Kind.LINK or not _links.visible:
		cancel()
	_show_demo()
	sim.set_night(m.is_night())
	if _playing:
		step(delta, [Who.PAWN, Who.PLAYER], [m.pawn.position, m.player.position], 1)
		if lifted.has(Who.PLAYER) and m.player.velocity.y <= 0.01:
			m.player.position.y = lifted[Who.PLAYER]
	else:
		step(delta, [Who.PAWN], [m.pawn.position], 1)


func _count(id: int, _body: int, harm: String, amount: float, first: bool) -> void:
	var row := Traps.row_of(DecorShape.type_of(m.world.decor_by_id(id)))
	hits += int(first)
	lost += amount
	m.say("%s: %s. Hits: %d, health lost: %d." % [name_of(id),
			"%d %s damage" % [row.hit, HARM_NAMES[harm]] if row.has("hit") else "%d %s damage a second" % [row.damage, HARM_NAMES[harm]],
			hits, roundi(lost)])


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
	if m.tools.id == "mech_sail":
		return _sail_target(hit, on)
	var part := RotationParts.place(m.tools.id, hit.point, hit.normal, m.tools.quarter_turns(),
			on if RotationParts.is_part(DecorShape.type_of(on)) else {})
	if part.is_empty():
		return [part, false]
	var fits := m.world.mounted(part)
	var shape: RotationParts.Shape = RotationParts.shape_of(part)
	if NaturalPower.is_water(shape.kind):
		fits = fits and _room_to_turn(shape)
	if m.tools.id == "mech_windmill":  # the sails need room above the ground
		var box := DecorShape.bounds(part)
		fits = fits and box.position.y > m.world.terrain.highest_under(box)
	for d: Variant in m.world.decor:
		if fits and MachineCatalog.def_of(d) != null and RotationParts.clash(part, d):
			fits = false
	return [part, fits]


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
			elif m.tools.id == "mech_sail":
				m.world.replace_decor(id, target[0])
				var sails := RotationParts.sail_count(target[0])
				m.say("Windmill: %d sail%s, up to %d power in a normal wind." % [sails, "" if sails == 1 else "s", sails * 12])
			else:
				m.world.place_decor(target[0])
			m.tools.nudge = Vector3.ZERO
			m.changed()
		else:
			m.say(_why_not if m.tools.id == "mech_sail" else _misfit(target[0]) if RotationParts.is_part(m.tools.id) else _why_not if m.tools.id == "trap_trapdoor" else "This part stands on the floor and needs free space." if MachineCatalog.parts[m.tools.id].floor_only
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
	if m.tools.id == "mech_hub" and part.is_empty():
		return "A windmill hub goes on a wall or on the end of a shaft."
	if m.tools.id in ["mech_water_wheel", "mech_large_water_wheel"] and not part.is_empty() and m.world.mounted(part):
		return "A water wheel needs free space to turn in."
	if part.is_empty():
		return "This part can't go on that side."
	return "Something is in the way." if m.world.mounted(part) else "This part needs a wall, floor or other rotating part to hold on to."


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
	if NaturalPower.is_water(kind) and NaturalPower.falls(turning.drive_of(id)):
		m.say("%s: the liquid falling on it decides which way it turns." % def.name)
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


## What using a part does, for the button in Play.
func use_text(id: int) -> String:
	var def := _def(id)
	match def.kind:
		Part.DOOR: return "Close door" if sim.opens(id) else "Open door"
		Part.LEVER: return "Pull lever"
		Part.BUTTON: return "Press button"
		Part.CHEST: return "Close chest" if sim.signal_of(id) else "Open chest"
	return "Turn %s" % def.name.to_lower()


## Is a door that only a signal moves within reach?
func signal_door_near(from: Vector3, reach: float) -> bool:
	for id in _link_points:
		if _link_points[id].distance_to(from) < reach and _def(id) != null and _def(id).kind == Part.DOOR \
				and not sim.swings_by_hand(id):
			return true
	return false
