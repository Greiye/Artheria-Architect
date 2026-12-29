## Shows the building answer: an outline where a path is about to open a wall, a short
## opening and closing move, and X to turn an automatic doorway plain and back.
class_name ReactionView
extends Node3D

const SECONDS := 0.35
const LOOK_EVERY := 6  ## frames between looks while a path is being painted

var m: Main

var _outline := MeshInstance3D.new()
var _lines := ImmediateMesh.new()
var _shown: Array[AABB] = []
var _seen: Array = []  # reactions as last drawn
var _world: BuildWorld
var _pointed: Reactions.Reaction = null
var _frame := 0


func _init(main: Main) -> void:
	m = main


func _ready() -> void:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.35, 1, 0.75)
	look.no_depth_test = true
	_outline.material_override = look
	_outline.mesh = _lines
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)


func set_reacting(on: bool) -> void:
	m.world.react = on
	m.say("Paths open doorways where they meet a wall." if on
			else "Paths only paint the ground. Doorways that are already open stay.")


# ---------- after an edit ----------
func sync() -> void:
	outline([])
	_pointed = null
	if m.world != _world:
		_world = m.world  # another building: nothing moves
	else:
		for made: Reactions.Reaction in _seen:
			if not made.plain and not m.world.reactions.has(made):
				_move(made, false)
		for made: Reactions.Reaction in m.world.reactions:
			if not made.plain and not _seen.has(made):
				_move(made, true)
	_seen = m.world.reactions.duplicate()


## The two halves of the old wall slide into its sides, or out of them.
func _move(made: Reactions.Reaction, opening: bool) -> void:
	var site := made.site
	var halves: Array[BuildWorld] = [BuildWorld.new(), BuildWorld.new()]
	for k in made.before:
		var c := NodeKey.cell_of(k if k >= 0 else (-k - 1) >> 1)
		var lane := (c.x if site.axis == 0 else c.z) - site.start
		if not opening and not m.world.has(k):
			continue
		halves[0 if lane * 2 < site.width else 1].raw_set(k, made.before[k])
	for side in 2:
		var jamb := (site.start + side * site.width) * Catalog.CELL
		var pivot := Vector3(jamb, 0, 0) if site.axis == 0 else Vector3(0, 0, jamb)
		var mover := Node3D.new()
		mover.position = pivot
		add_child(mover)
		for chunk in halves[side].chunks:
			var part := MeshInstance3D.new()
			part.mesh = MeshBuilder.build_chunk(halves[side], chunk).to_mesh()
			part.material_override = ChunkRenderer.material
			part.position = -pivot
			mover.add_child(part)
		var thin := Vector3(0.02, 1, 1) if site.axis == 0 else Vector3(1, 1, 0.02)
		mover.scale = Vector3.ONE if opening else thin
		var move := mover.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		move.tween_property(mover, "scale", thin if opening else Vector3.ONE, SECONDS)
		move.tween_callback(mover.queue_free)


# ---------- while painting ----------
func _process(_delta: float) -> void:
	_frame += 1
	if m.world.in_terrain_stroke():
		if _frame % LOOK_EVERY == 0:
			var boxes: Array[AABB] = []
			for site in m.world.coming():
				boxes.append(site.box())
			outline(boxes)
	elif _pointed == null and not _shown.is_empty():
		outline([])


func outline(boxes: Array[AABB]) -> void:
	if boxes == _shown:
		return
	_shown = boxes
	_lines.clear_surfaces()
	if boxes.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for box in boxes:
		var b := box.grow(0.02)
		for i in 8:
			for bit: int in [1, 2, 4]:
				if i & bit == 0:
					_lines.surface_add_vertex(b.get_endpoint(i))
					_lines.surface_add_vertex(b.get_endpoint(i | bit))
	_lines.surface_end()


# ---------- pointing ----------
## The nearest automatic doorway or plain spot under the cursor, unless something
## stands in front of it.
func under(screen: Vector2) -> Reactions.Reaction:
	var from := m.camera.project_ray_origin(screen)
	var along := m.camera.project_ray_normal(screen)
	var hit := m.tools.hit_at(screen)
	var best := from.distance_to(hit.point) + 0.3 if hit != null else Picker.REACH
	var found: Reactions.Reaction = null
	for made: Reactions.Reaction in m.world.reactions:
		var at: Variant = made.site.box().grow(0.02).intersects_ray(from, along)
		if at != null and at.y < m.cut() and from.distance_to(at) < best:
			best = from.distance_to(at)
			found = made
	return found


func point(screen: Vector2) -> void:
	if m.world.reactions.is_empty() or m.world.in_terrain_stroke():
		return
	var made := under(screen)
	if made == _pointed:
		return
	_pointed = made
	if made == null:
		outline([])
		return
	outline([made.site.box()])
	m.say("This spot stays plain. X lets it react to the path again." if made.plain
			else "This doorway opened by itself. X makes it plain wall again.")


func toggle_plain(screen: Vector2) -> void:
	var made := under(screen)
	if made == null:
		m.say("Point at an automatic doorway to make it plain.")
		return
	m.world.toggle_plain(made)
	m.changed()
	if not made.plain:
		m.say("Plain wall again. The path leaves it alone; X here undoes that.")
	elif m.world.react_notes.is_empty():
		m.say("This spot reacts to paths again.")
	else:
		m.say(m.world.react_notes[0] + ".")
