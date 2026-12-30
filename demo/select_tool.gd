## Select: click a thing, drag a rectangle, then delete, move or copy it all at once. Each
## of those is one undo step.
class_name SelectTool
extends Node3D

const Kind := BuildTools.Kind
const GOLD := Color(1, 0.78, 0.2, 0.42)
const STEPS := {
	KEY_LEFT: Vector3i(-1, 0, 0), KEY_RIGHT: Vector3i(1, 0, 0), KEY_UP: Vector3i(0, 0, -1),
	KEY_DOWN: Vector3i(0, 0, 1), KEY_PAGEUP: Vector3i(0, 1, 0), KEY_PAGEDOWN: Vector3i(0, -1, 0),
}

var m: Main
var keys: Dictionary[int, bool] = {}
var ids: Dictionary[int, bool] = {}  ## of decor and machine parts
var roofs: Array = []  ## entries of world.roofs

var _marks := MultiMeshInstance3D.new()
var _from: Variant = null  # Vector3 where the button went down
var _from_mouse := Vector2.ZERO
var _on: Picker.Hit  # what was there; null over nothing
var _carries := false  # the drag moves the selection
var _released := 0  # frames since the button came up outside the view


func _init(main: Main) -> void:
	m = main
	var look := ShaderMaterial.new()
	look.shader = preload("shaders/ghost.gdshader")
	look.set_shader_parameter("tint", GOLD)
	_marks.multimesh = MultiMesh.new()
	_marks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_marks.multimesh.mesh = BoxMesh.new()
	_marks.material_override = look
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marks)


func count() -> int:
	return keys.size() + ids.size() + roofs.size()


func dragging() -> bool:
	return _from != null


func clear() -> void:
	_from = null
	if count() > 0:
		keys.clear()
		ids.clear()
		roofs.clear()
		_redraw()


## After any edit: what is gone is no longer selected.
func prune() -> void:
	if count() == 0:
		return
	for k: int in keys.keys():
		if not m.world.has(k):
			keys.erase(k)
	for id: int in ids.keys():
		if m.world.decor_index(id) < 0:
			ids.erase(id)
	roofs = m.world.roofs.filter(func(r: Variant) -> bool: return BuildWorld._holds_same(roofs, r))
	_redraw()


func _redraw() -> void:
	var boxes := _boxes()
	_marks.multimesh.instance_count = boxes.size()
	for i in boxes.size():
		_marks.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(boxes[i].size), boxes[i].get_center()))
	m.ui.refresh_selection()


func _boxes() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for k in keys:
		boxes.append(m.world.box_of(k).grow(0.012))
	for id in ids:
		boxes.append(m.picker.box_of_decor(id).grow(0.02))
	for r: Variant in roofs:
		boxes.append(_roof_box(RoofDef.from_json(r)))
	return boxes


static func _roof_box(r: RoofDef) -> AABB:
	return AABB(Vector3(r.a, r.y, r.c), Vector3(r.b - r.a, r.rise, r.d - r.c)).grow(0.02)


# ---------- clicks ----------
func click(hit: Picker.Hit, pressed: bool, twice := false) -> bool:
	if m.tools.kind != Kind.SELECT:
		return false
	if pressed:
		if hit == null:
			return true
		_from = hit.point
		_from_mouse = m.tools.mouse
		_on = hit
		if twice:
			_from = null
			keys.merge(m.world.face_at(hit.key, hit.normal) if hit.key != Picker.NOTHING else {})
			_told()
			return true
		_carries = _has(hit) and not Input.is_key_pressed(KEY_SHIFT)
	elif _from != null:
		var by := _shift()
		var from: Vector3 = _from
		_from = null
		if by == Vector3i.ZERO:
			_pick(_on, Input.is_key_pressed(KEY_SHIFT))
		elif _carries:
			move(by)
		else:
			_pick_rect(BuildTools.grid_point(from), BuildTools.grid_point(from + Vector3(by) * Catalog.CELL),
					Input.is_key_pressed(KEY_SHIFT))
	return true


## Whole cells the cursor has gone since the button went down, on the level where it did.
func _shift() -> Vector3i:
	if m.tools.mouse.distance_to(_from_mouse) < 6:  # a click with an unsteady hand
		return Vector3i.ZERO
	var from: Vector3 = _from
	var at: Variant = Plane(Vector3.UP, from.y).intersects_ray(m.camera.project_ray_origin(m.tools.mouse),
			m.camera.project_ray_normal(m.tools.mouse))
	if at == null:
		return Vector3i.ZERO
	var by: Vector3 = (at - from) / Catalog.CELL
	return Vector3i(roundi(by.x), 0, roundi(by.z)).clampi(-200, 200)


func _roof_of(hit: Picker.Hit) -> Variant:
	return m.world.roofs[hit.roof] if hit.roof >= 0 else null


func _has(hit: Picker.Hit) -> bool:
	return ids.has(hit.decor_id) or keys.has(hit.key) or hit.roof >= 0 and BuildWorld._holds_same(roofs, _roof_of(hit))


func _pick(hit: Picker.Hit, more: bool) -> void:
	var had := _has(hit)
	if not more:
		keys.clear()
		ids.clear()
		roofs.clear()
	if hit.decor_id > 0:
		_flip(ids, hit.decor_id, more and had)
	elif hit.roof >= 0:
		if more and had:
			roofs = roofs.filter(func(r: Variant) -> bool: return not is_same(r, _roof_of(hit)))
		else:
			roofs.append(_roof_of(hit))
	elif hit.key != Picker.NOTHING:
		_flip(keys, hit.key, more and had)
	_told()


static func _flip(of: Dictionary, key: int, off: bool) -> void:
	if off:
		of.erase(key)
	else:
		of[key] = true


func _pick_rect(a: Vector2i, b: Vector2i, more: bool) -> void:
	if not more:
		keys.clear()
		ids.clear()
		roofs.clear()
	var cut := m.cut()
	for k in m.world.nodes_in_rect(a.x, a.y, b.x, b.y):
		if m.world.box_of(k).position.y < cut:
			keys[k] = true
	var rect := Rect2(Vector2(a) * Catalog.CELL, Vector2(b - a) * Catalog.CELL).abs().grow(0.01)
	for d: Variant in m.world.decor:
		var box := DecorShape.bounds(d)
		var at := box.get_center()
		if DecorShape.has_bounds(box) and box.position.y < cut and rect.has_point(Vector2(at.x, at.z)):
			ids[DecorShape.id_of(d)] = true
	if cut == INF:
		var by_index := m.world.roofs_by_index()
		for i in by_index:
			var r := by_index[i]
			if rect.has_point(Vector2((r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2)) \
					and not BuildWorld._holds_same(roofs, m.world.roofs[i]):
				roofs.append(m.world.roofs[i])
	_told()


## Grow the selection to the whole building, with what stands in it.
func whole_building() -> void:
	for k: int in keys.keys():
		if not NodeKey.is_piece(k):
			keys.merge(m.world.structure_at(k))
			break
	if keys.is_empty():
		m.say("Select a wall or block of the building first.")
		return
	var box := m.bounds_of(keys.keys()).grow(0.3)
	for d: Variant in m.world.decor:
		if DecorShape.has_bounds(DecorShape.bounds(d)) and box.has_point(DecorShape.pos_of(d)):
			ids[DecorShape.id_of(d)] = true
	roofs = m.world.roofs.filter(func(r: Variant) -> bool:
		var def := RoofDef.from_json(r)
		return def != null and box.has_point(Vector3((def.x0 + def.x1) / 2, def.y, (def.z0 + def.z1) / 2)))
	_told()


func _told() -> void:
	_redraw()
	if count() == 0:
		m.say("Click something to select it, or drag a rectangle. Shift adds, double-click takes the whole wall or floor.")
	else:
		m.say("%s selected. Delete removes it, drag or arrow keys move it, Shift+click adds." % _what())


func _what() -> String:
	if count() > 1:
		return "%d things" % count()
	if ids.size() == 1:
		return m.machines._name(ids.keys()[0])
	if roofs.size() == 1:
		return "Roof"
	var k: int = keys.keys()[0]
	return Catalog.pieces[m.world.pieces[NodeKey.piece_id(k)].def_id].name if NodeKey.is_piece(k) \
			else "%s %s" % [Catalog.materials[m.world.node_of(k).mat].name, "wall" if k < 0 else "block"]


# ---------- what to do with it ----------
func delete() -> void:
	if count() == 0:
		m.say("Nothing is selected.")
		return
	var what := _what()
	var fell := m.world.remove_things(keys.keys(), ids.keys(), roofs).size()
	m.changed()
	m.say("%s deleted.%s Ctrl+Z brings it back." % [what, " %d parts had no support left and fell." % fell if fell > 0 else ""])


func move(by: Vector3i) -> void:
	if count() == 0:
		return
	var old := roofs
	var at := []  # the moved roofs are new entries, in the same places of the list
	for i in m.world.roofs.size():
		if BuildWorld._holds_same(old, m.world.roofs[i]):
			at.append(i)
	var problem := m.world.move_things(keys.keys(), ids.keys(), roofs, by)
	if problem != "":
		m.say("Can't move it: %s" % problem.to_lower())
		return
	var shift := NodeKey.cell(by.x, by.y, by.z) - NodeKey.cell(0, 0, 0)
	var there: Dictionary[int, bool] = {}
	for k in keys:
		there[BuildWorld.moved_key(k, shift)] = true
	keys = there
	roofs = at.map(func(i: int) -> Variant: return m.world.roofs[i])
	m.changed()
	m.say("%s moved." % _what())


## One part or piece goes in hand, to place more of it; blocks become a blueprint.
func copy() -> void:
	if keys.is_empty() and ids.size() == 1:
		var d: Dictionary = m.world.decor_by_id(ids.keys()[0])
		var part := MachineCatalog.def_of(d) != null
		m.tools.yaw_steps = posmod(roundi(DecorShape.yaw_of(d) / BuildWorld.STEP_RAD), 24)
		m.tools.pick(Kind.PART if part else Kind.DECOR, d.type)
		m.ui.refresh_buttons()
		m.say("Click to place another. R turns it.")
	elif keys.is_empty():
		m.say("Select one part, or some walls or blocks, to copy.")
	else:
		m.sites.copy_nodes(keys.keys())


func key(e: InputEventKey) -> bool:
	if m.tools.kind != Kind.SELECT or not STEPS.has(e.keycode):
		return false
	move(STEPS[e.keycode])
	return true


# ---------- ghost ----------
func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != Kind.SELECT:
		return false
	if _from != null:
		var by := _shift()
		if by == Vector3i.ZERO:
			m.ghost.clear()
		elif _carries:
			var move := Vector3(by) * Catalog.CELL
			var boxes := _boxes()
			for i in boxes.size():
				boxes[i].position += move
			m.ghost.show_boxes(boxes, true)
		else:
			var from: Vector3 = _from
			var a := BuildTools.grid_point(from)
			var b := BuildTools.grid_point(from + Vector3(by) * Catalog.CELL)
			var rect := Rect2(Vector2(a) * Catalog.CELL, Vector2(b - a) * Catalog.CELL).abs()
			m.ghost.show_box(AABB(Vector3(rect.position.x, from.y, rect.position.y), Vector3(rect.size.x, 0.1, rect.size.y)), true)
	elif hit.decor_id > 0:
		m.ghost.show_box(m.picker.box_of_decor(hit.decor_id).grow(0.03), true)
	elif hit.roof >= 0:
		m.ghost.show_box(_roof_box(m.world.roofs_by_index()[hit.roof]), true)
	elif hit.key != Picker.NOTHING:
		m.ghost.show_box(m.world.box_of(hit.key).grow(0.015), true)
	else:
		m.ghost.clear()
	return true


func _process(_delta: float) -> void:
	_marks.visible = not m.player.playing
	# A release over the UI never gets here.
	_released = 0 if _from == null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else _released + 1
	if _released > 2:
		_from = null
		m.tools.forget_ghost()
