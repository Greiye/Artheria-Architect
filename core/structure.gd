## Blocks, walls, pieces and furniture that a bearing or piston carries. While they are
## attached they are out of the building: this holds them, where they stand at rest.
## Never changed once made, so undo can share it.
class_name Structure

const MOST := 2000  ## blocks, walls and pieces in one
const C := Catalog.CELL

var mover: int  ## decor id of what carries it
var nodes: Dictionary[int, RefCounted] = {}
var decor: Array = []

var _load: MovingLoad


func _init(p_mover: int, p_nodes: Dictionary[int, RefCounted], p_decor: Array) -> void:
	mover = p_mover
	nodes = p_nodes
	decor = p_decor


## The nodes on their own, to draw or to ask what touches what.
static func world_of(some: Dictionary[int, RefCounted], thin: float) -> BuildWorld:
	var w := BuildWorld.new()
	w.thin = thin
	for k in some:
		w.raw_set(k, some[k])
	return w


static func box_of(k: int, node: RefCounted, thin: float) -> AABB:
	if NodeKey.is_piece(k):
		return node.box
	if k >= 0:
		return AABB(Vector3(NodeKey.cell_of(k)) * C, Vector3(C, C, C))
	var w := NodeKey.wall_of(k)
	if w.w == 0:
		return AABB(Vector3(w.x * C, w.y * C, w.z * C - thin / 2), Vector3(C, C, thin))
	return AABB(Vector3(w.x * C - thin / 2, w.y * C, w.z * C), Vector3(thin, C, C))


## The face that holds the load, a little thick.
static func face(part: Dictionary) -> AABB:
	var s := RotationParts.shape_of(part)
	var half := Vector3.ONE * 0.2
	var out := RotationParts.push_of(s)
	half[out.abs().max_axis_index()] = 0.12
	return AABB(s.centre + out * 0.25 - half, half * 2)


## Those of the nodes that reach the face, directly or through each other.
static func joined_to(at: AABB, some: Dictionary[int, RefCounted], thin: float) -> Dictionary[int, RefCounted]:
	var w := world_of(some, thin)
	var found: Dictionary[int, RefCounted] = {}
	var todo: Array[int] = []
	for k in some:
		if w.box_of(k).intersects(at):
			found[k] = some[k]
			todo.append(k)
	while not todo.is_empty():
		for n in w.neighbors(todo.pop_back()):
			if not found.has(n):
				found[n] = some[n]
				todo.append(n)
	return found


# ---------- solid ----------
func solid(thin: float) -> MovingLoad:
	if _load == null:
		_load = MovingLoad.new()
		_add_blocks(thin)
		for k in nodes:
			if NodeKey.is_piece(k):
				_add_piece(nodes[k])
		for d: Dictionary in decor:
			var at := DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d))
			var color := BuilderCatalog.color(d.paint if d.get("paint") is String else DecorShape.def_of(d).color, Color.GRAY)
			for box: AABB in DecorShape.solid_boxes(d):
				_load.add(at.translated_local(box.get_center()), box.size, color)
	return _load


static func _color(mat: String, paint: Variant) -> Color:
	return BuilderCatalog.color(paint if paint is String else Catalog.materials[mat].color, Color.GRAY)


## Equal blocks as few large boxes: stacked, then side by side.
func _add_blocks(thin: float) -> void:
	var colors := {}
	var plans := {}  # [colour, wall axis or -1]: squares of GridMerge, column above, level as u
	for k in nodes:
		if NodeKey.is_piece(k):
			continue
		var b := (-k - 1) >> 1 if k < 0 else k
		var color := _color(nodes[k].mat, nodes[k].paint0 if k < 0 else nodes[k].paint)
		var plan := [colors.get_or_add(color, color), (-k - 1) & 1 if k < 0 else -1]
		if not plans.has(plan):
			plans[plan] = PackedInt64Array()
		plans[plan].append(b >> 9 << 24 | b & 511)
	for plan: Array in plans:
		var flat := PackedInt64Array()
		var r := GridMerge.rects(plans[plan])
		for i in range(0, r.size(), 3):
			var x := r[i] >> 35
			var z := r[i] >> 24 & 2047
			var group := ((r[i] & 511) << 10 | r[i + 1]) << 24
			flat.append(group | (x << 12 | z if plan[1] == 1 else z << 12 | x))  # u: the way walls run
		r = GridMerge.rects(flat)
		for i in range(0, r.size(), 3):
			var u := ((r[i] & 4095) - 1024) * C
			var v := ((r[i] >> 12 & 4095) - 1024) * C
			var low := ((r[i] >> 34) - 128) * C
			var high := (r[i] >> 24 & 1023) * C
			var long := r[i + 1] * C
			if plan[1] < 0:
				_add_box(AABB(Vector3(u, low, v), Vector3(long, high, r[i + 2] * C)), plan[0])
				continue
			for line in r[i + 2]:
				var across := v + line * C - thin / 2
				_add_box(AABB(Vector3(u, low, across), Vector3(long, high, thin)) if plan[1] == 0
						else AABB(Vector3(across, low, u), Vector3(thin, high, long)), plan[0])


func _add_box(box: AABB, color: Color) -> void:
	_load.add(Transform3D(Basis.IDENTITY, box.get_center()), box.size, color)


func _add_piece(p: BuildWorld.PieceNode) -> void:
	var def := Catalog.pieces[p.def_id]
	var color := _color(p.mat, p.paint)
	var boxes: Array[AABB] = [AABB(-p.size / 2, p.size)]
	if def.shape in ["door", "doorOpen"]:
		boxes = MeshBuilder.frame_boxes(p.def_id)
	elif def.shape in ["grate", "buttress", "chimney"]:
		boxes = PieceShape.built(p.def_id, p.size)
	elif def.passable:
		return
	for box in boxes:
		_load.add(p.at.translated_local(box.get_center()), box.size, color)


# ---------- copies and files ----------
## Turned by quarters, then shifted in cells. ids: new decor ids, added to for the
## furniture. Pieces are numbered from first_piece on.
func moved(r: int, by: Vector3i, ids: Dictionary, first_piece: int) -> Structure:
	var there: Dictionary[int, RefCounted] = {}
	for k in nodes:
		var n := nodes[k]
		if NodeKey.is_piece(k):
			var at := QuarterTurn.point(n.pos.x, n.pos.z, r)
			there[NodeKey.piece(first_piece)] = BuildWorld.PieceNode.new(n.def_id, n.mat,
					Vector3(at.x, n.pos.y, at.y) + Vector3(by) * C, QuarterTurn.yaw(n.yaw, r), n.pitch_steps, n.roll_steps, n.size, n.paint)
			first_piece += 1
			continue
		if k < 0:
			var w := NodeKey.wall_of(k)
			if QuarterTurn.wall(w.x, w.z, w.w, r).w == 1:
				n = BuildWorld.WallNode.new(n.mat, n.paint1, n.paint0)
		there[QuarterTurn.key(k, r, by)] = n
	var rows := Blueprint.move_decor(decor, r, by)
	for d: Dictionary in rows:
		d["id"] = ids.get(DecorShape.id_of(d), d["id"])
	return Structure.new(ids.get(mover, mover), there, rows)


func pieces() -> Array[int]:
	var ids: Array[int] = []
	for k in nodes:
		if NodeKey.is_piece(k):
			ids.append(NodeKey.piece_id(k))
	return ids


## Only which nodes and furniture: a save lists them with the others, so a reader that
## can't move them still shows them in place.
func to_json() -> Dictionary:
	var cells := []
	var walls := []
	for k in nodes:
		if k < 0:
			var w := NodeKey.wall_of(k)
			walls.append([w.x, w.y, w.z, w.w])
		elif NodeKey.is_cell(k):
			var c := NodeKey.cell_of(k)
			cells.append([c.x, c.y, c.z])
	return {"mover": mover, "cells": cells, "walls": walls, "pieces": pieces(), "decor": decor.map(DecorShape.id_of)}
