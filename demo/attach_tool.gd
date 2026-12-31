## Hangs blocks on a bearing or piston. Click the bearing, then drag from one block to
## another: everything in the box between them that reaches its face goes along.
## Shift+click lets it go of all of it.
class_name AttachTool
extends Node

const HINT := "Click a bearing, piston or connecting rod, then drag over the blocks it should carry. Shift+click it to let go."
## The blocks that move are drawn a hair smaller, or their faces flicker where they
## slide along others.
const SHRINK := 0.002

var m: Main
var to := 0  ## decor id of the bearing or piston being filled

var _from: Variant = null  # AABB of the block the drag began on
var _last := AABB()  # and of the one it was on last


func _init(main: Main) -> void:
	m = main


func cancel() -> void:
	_from = null


## The one clicked last, or the only one there is. 0 when it has to be picked.
func _chosen() -> int:
	if _is_carrier(to):
		return to
	var all := m.world.decor.filter(func(d: Variant) -> bool: return _is_carrier(DecorShape.id_of(d)))
	return DecorShape.id_of(all[0]) if all.size() == 1 else 0


func _is_carrier(id: int) -> bool:
	return DecorShape.type_of(m.world.decor_by_id(id)) in ["mech_bearing", "mech_piston", "mech_rod"]


func _name(id: int) -> String:
	return MachineCatalog.def_of(m.world.decor_by_id(id)).name


## The block or piece of furniture under the cursor. NONE for ground, roofs and machines.
func _box(hit: Picker.Hit) -> AABB:
	if hit == null or hit.riding:
		return DecorShape.NONE
	if hit.key != Picker.NOTHING:
		return m.world.box_of(hit.key)
	if hit.decor_id > 0 and MachineCatalog.def_of(m.world.decor_by_id(hit.decor_id)) == null:
		return m.picker.box_of_decor(hit.decor_id)
	return DecorShape.NONE


func click(hit: Picker.Hit, pressed: bool) -> bool:
	if m.tools.kind != BuildTools.Kind.ATTACH:
		return false
	if not pressed:
		_finish(hit)
		return true
	if hit == null:
		return true
	if hit.decor_id > 0 and _is_carrier(hit.decor_id):
		to = hit.decor_id
		if Input.is_key_pressed(KEY_SHIFT):
			_let_go()
		else:
			var s := m.world.structure_of(to)
			m.say("%s: %s. Drag over blocks to add them, Shift+click to let go." % [_name(to),
					"carries nothing yet" if s == null else "carries %d blocks" % s.nodes.size()])
		return true
	if _chosen() == 0:
		m.say("Click the bearing, piston or connecting rod first.")
		return true
	var box := _box(hit)
	if DecorShape.has_bounds(box):
		_from = box
		_last = box
	return true


func _let_go() -> void:
	if m.world.structure_of(to) == null:
		m.say("It carries nothing.")
		return
	var fell := m.world.detach(to)
	m.changed()
	m.say("Let go: the blocks are part of the building again." if fell.is_empty()
			else "Let go, and %d blocks fell: nothing held them up. Undo brings them back." % fell.size())


func _finish(hit: Picker.Hit) -> void:
	if _from == null:
		return
	var box := _box(hit)
	if not DecorShape.has_bounds(box):
		box = _last
	var from: AABB = _from
	_from = null
	var id := _chosen()
	var inside := m.world.inside(from.merge(box))
	var before := m.world.structure_of(id)
	var had := before.nodes.size() if before != null else 0
	var problem := m.world.attach(id, inside[0], inside[1])
	if problem != "":
		m.say(problem + ".")
		return
	m.changed()
	var s := m.world.structure_of(id)
	var left: int = inside[0].size() - (s.nodes.size() - had)
	m.say("%s: carries %d blocks%s.%s" % [_name(id), s.nodes.size(),
			"" if s.decor.is_empty() else " and %d pieces of furniture" % s.decor.size(),
			"" if left <= 0 else " %d don't join on to it and stay." % left])


func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != BuildTools.Kind.ATTACH:
		return false
	var boxes: Array[AABB] = []
	var id := _chosen()
	if hit.decor_id > 0 and _is_carrier(hit.decor_id):
		id = hit.decor_id
	elif id > 0:
		var box := _box(hit)
		if DecorShape.has_bounds(box):
			_last = box
		if _from != null:
			boxes.append(_last.merge(_from).grow(0.02))
		elif DecorShape.has_bounds(box):
			boxes.append(box.grow(0.02))
	if id > 0:
		boxes.append(m.picker.box_of_decor(id).grow(0.03))
	m.ghost.show_boxes(boxes, id > 0)
	return true


# ---------- looks ----------
## What a bearing or piston carries, as one mesh and its furniture. Solid.
static func node_of(s: Structure, thin: float) -> Node3D:
	var node := MoverView.solid_load(s.solid(thin))
	var w := Structure.world_of(s.nodes, thin)
	var mesh := ArrayMesh.new()
	for chunk in w.chunks:
		var data := MeshBuilder.build_chunk(w, chunk)
		if data.is_empty():
			continue
		for part: MeshData in [data, data.glass] if data.glass != null else [data]:
			for i in part.vertices.size():
				part.vertices[i] -= part.normals[i] * SHRINK
				part.colors[i].a = 0  # the texture moves along, see building.gdshader
		data.to_mesh(mesh)
	var drawn := MeshInstance3D.new()
	drawn.mesh = mesh
	ChunkRenderer.dress(drawn)
	node.add_child(drawn)
	for d: Dictionary in s.decor:
		var prop := Node3D.new()
		prop.transform = DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d))
		PropRenderer.fill(prop, PropRenderer.look_of(d.type, DecorShape.face_of(d)) + (d.paint if d.get("paint") is String else ""))
		node.add_child(prop)
	return node
