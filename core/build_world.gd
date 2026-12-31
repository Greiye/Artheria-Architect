## A building: the support graph plus decor, markers, roofs and signal links, with
## collapse, undo and the web version's build-world v3 save format. Every edit is
## exactly one undo step: nothing merges with the edit before it.
class_name BuildWorld
extends SupportGraph

## Cell shape that marks an exported roof shell (see BuildingExport).
const BAKED_ROOF_SHAPE := "roof"
const MIN_CELLAR := 4  ## cells: 2 m, or there is no room inside
const UNDO_LIMIT := 200
## Lists an undo step puts back when the edit changed them.
const TRACKED: Array[StringName] = [&"decor", &"markers", &"roofs", &"links", &"reactions",
	&"room_settings", &"structures"]
const SAVE_FIELDS: Array[String] = ["format", "version", "cell", "thin", "mats", "cells", "walls", "pieces",
	"decor", "markers", "roofs", "stations", "links", "reactions", "roomSettings", "weather", "liquids",
	"structures"]


class EditRecord:
	var before: Dictionary[int, RefCounted] = {}
	var after: Dictionary[int, RefCounted] = {}
	var collapsed: Array[int] = []
	var lists_before: Dictionary[StringName, Array] = {}
	var lists_after: Dictionary[StringName, Array] = {}
	var ground := {}
	var liquids := {}  ## cell: Vector2i(skin before, after)
	var weather := {}
	## Machine parts that had something to hold on to before the ground moved.
	var mounted: Array[int] = []
	## A stamp or a dig: nothing opens or closes by itself.
	var quiet := false
	## Its openings are already dealt with.
	var reacted := false


var markers: Array = []
## Smooth roofs as saved. Records this version can't read stay in here.
var roofs: Array = []:
	set(value):
		roofs = value
		_roof_versions += 1
		roof_version = _roof_versions
		_roof_defs.clear()
		for i in roofs.size():
			var r := RoofDef.from_json(roofs[i])
			if r != null:
				_roof_defs[i] = r
		for id in pieces:  # what stands on them
			if Rooftops.is_one(pieces[id].def_id):
				_changed[NodeKey.piece(id)] = true
## Still liquid. It bears nothing, so it is not part of the support graph.
var liquids := Liquids.new()
## In Play, the skin in each cell of the pools that pipes reach, NONE where it is dry now.
## LivePools fills it; it is not saved.
var moving: Dictionary[int, int] = {}
## Decay and overgrowth on the surfaces.
var weathering := Weathering.new()
## Doorways the building made by itself, see Reactions.
var reactions: Array = []
## Windows drawn as one with their neighbours: piece id to the sides left open, see
## FrameFitter. Worked out from the reactions, never saved.
var joined: Dictionary[int, int] = {}
## Off: paths open and close nothing. What has already opened stays.
var react := true
## Why the last edit left a wall alone where a path calls for a doorway.
var react_notes: Array[String] = []
## What the builder chose for single rooms, see RoomSettings.
var room_settings: Array = []
## What bearings and pistons carry, a Structure each. Their blocks and furniture are not
## in the lists above while they are attached.
var structures: Array = []
## Save fields this version doesn't know, kept as they are.
var extra_fields := {}
## Changes whenever the roof list does; unique across worlds.
var roof_version := 0

static var _roof_versions := 0
var _roof_defs: Dictionary[int, RoofDef] = {}
var _undo: Array[EditRecord] = []
var _redo: Array[EditRecord] = []
var _rec: EditRecord = null


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


# ---------- one edit ----------
func _begin() -> void:
	end_terrain_stroke()  # an open brush stroke is its own undo step
	end_weather_stroke()
	_rec = EditRecord.new()
	for list in TRACKED:
		_rec.lists_before[list] = get(list).duplicate()


func _set_node(k: int, v: RefCounted) -> void:
	if not _rec.before.has(k):
		_rec.before[k] = node_of(k)
	_rec.after[k] = v
	raw_set(k, v)


## Close the edit. Returns the nodes that collapsed.
func _commit() -> Array[int]:
	var r := _rec
	_react(r)
	while _drop_fallen_machines(r):  # what one carried is back in the building
		_settle()
	if not liquids.is_empty():  # blocks push it out
		liquids.edit(r.after.keys().filter(func(k: int) -> bool: return cells.has(k)), Liquids.NONE, r.liquids)
	_rec = null
	_join_windows()
	for list in TRACKED:
		if get(list) == r.lists_before[list]:
			r.lists_before.erase(list)
		else:
			r.lists_after[list] = get(list).duplicate()
	if not (r.before.is_empty() and r.lists_after.is_empty() and r.ground.is_empty() and r.weather.is_empty()
			and r.liquids.is_empty()):
		_keep(r)
	return r.collapsed


func _keep(r: EditRecord) -> void:
	_undo.append(r)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()


## Throw the open edit away and put everything back.
func _rollback() -> void:
	var r := _rec
	_rec = null
	_restore(r, false)


func _restore(r: EditRecord, forward: bool) -> void:
	var nodes := r.after if forward else r.before
	for k in nodes:
		raw_set(k, nodes[k])
	var lists := r.lists_after if forward else r.lists_before
	for list in lists:
		if list == &"decor":
			_restore_decor(lists[list])
		else:
			set(list, lists[list].duplicate())
	if not r.liquids.is_empty():
		liquids.apply(r.liquids, forward)
	weathering.apply(r.weather, forward)
	_join_windows()
	if r.ground.is_empty():
		update_support()
	else:
		terrain.apply(r.ground, forward)
		ground_moved(terrain.area_of(r.ground))
		update_support()


## Swap in a decor list, but leave levers and latches as they stand now: pulling a
## lever is not an edit, so undo must not undo it.
func _restore_decor(list: Array) -> void:
	var live := {}
	for d: Variant in decor:
		if MachineCatalog.def_of(d) != null:
			live[DecorShape.id_of(d)] = d
	decor = list.duplicate()
	for i in decor.size():
		var now: Variant = live.get(DecorShape.id_of(decor[i]))
		if now == null or is_same(now, decor[i]) or now.type != DecorShape.type_of(decor[i]):
			continue
		if now.get("on") != decor[i].get("on"):
			decor[i] = _with_field(decor[i], "on", now.get("on"))


func undo() -> bool:
	end_terrain_stroke()
	end_weather_stroke()
	if _undo.is_empty():
		return false
	var r: EditRecord = _undo.pop_back()
	_restore(r, false)
	_redo.append(r)
	return true


func redo() -> bool:
	end_terrain_stroke()
	end_weather_stroke()
	if _redo.is_empty():
		return false
	var r: EditRecord = _redo.pop_back()
	_restore(r, true)
	_undo.append(r)
	return true


## Let everything fall that isn't held up well enough, and what stood on that.
func _settle() -> void:
	for guard in 64:
		update_support()
		if _weak.is_empty():
			return
		var weak: Array = _weak.keys()
		weak.sort_custom(func(a: int, b: int) -> bool: return support.get(a, -1.0) > support.get(b, -1.0))
		for k: int in weak:
			_rec.collapsed.append(k)
			_set_node(k, null)


# ---------- blocks, walls and pieces ----------
static func _new_node(k: int, mat: String) -> RefCounted:
	return WallNode.new(mat) if k < 0 else CellNode.new(mat)


## Fill the empty cells and walls among these keys. What nothing holds up falls at
## once. Returns what collapsed.
func place(keys: Array, mat: String) -> Array[int]:
	_begin()
	for k: int in keys:
		if k < NodeKey.PIECE and not has(k) and not _is_attached(k):
			_set_node(k, _new_node(k, mat))
	_settle()
	return _commit()


## Make a part longer or shorter, as Stretch.Target.to gives it. Returns why it can't be;
## then nothing has changed.
func stretch(to: Stretch.Target) -> String:
	var problem := stretch_problem(to)
	if problem != "":
		return problem
	_begin()
	if to.decor_id > 0:
		decor[decor_index(to.decor_id)] = Stretch.part(self, to)
	else:
		_set_node(to.key, Stretch.piece(self, to))
		_settle()
		if not has(to.key):
			_rollback()
			return "It would fall at that length: hold it up nearer its middle, or use a stronger material."
	_commit()
	return ""


## Why a part can't have this length, as far as that shows without trying.
func stretch_problem(to: Stretch.Target) -> String:
	if to.decor_id == 0:
		var deep := 0.01 if terrain.is_level() else 0.5
		return "" if Stretch.piece(self, to).corners().all(func(c: Vector3) -> bool:
			return c.y >= terrain.height_at(c.x, c.z) - deep) else "That is under the ground."
	var part := Stretch.part(self, to)
	var held := _anchored(part)
	for d: Variant in decor:
		if DecorShape.id_of(d) == to.decor_id or MachineCatalog.def_of(d) == null:
			continue
		if RotationParts.clash(part, d):
			return "Another part is in the way."
		held = held or _holds(d, part)
	return "" if held else "Nothing would hold it there."


func carve(keys: Array) -> Array[int]:
	_begin()
	for k: int in keys:
		if has(k):
			_set_node(k, null)
	_settle()
	return _commit()


## Returns the piece id, or -1 when nothing held it up.
func place_piece(def_id: String, mat: String, pos: Vector3, yaw := 0.0, pitch_steps := 0, roll_steps := 0,
		size := Vector3.ZERO) -> int:
	var id := next_piece_id
	_begin()
	_set_node(NodeKey.piece(id), PieceNode.new(Catalog.resolve_piece_id(def_id), mat, pos, yaw, pitch_steps, roll_steps, size))
	next_piece_id = id + 1
	_settle()
	_commit()
	return id if pieces.has(id) else -1


## Build a round wall and its floor as one step. Returns what fell at once.
func place_round(plan: RoundTower.Plan) -> Array[int]:
	_begin()
	for p in plan.panels:
		_set_node(NodeKey.piece(next_piece_id), p)
	for k in plan.floor_keys:
		if not has(k) and not _is_attached(k):
			_set_node(k, CellNode.new(plan.floor_mat))
	_settle()
	return _commit()


## Change the kind of a piece, such as a round wall into one with a door. The rest of it stays.
func swap_piece(id: int, def_id: String) -> void:
	var p := pieces[id]
	_begin()
	_set_node(NodeKey.piece(id), PieceNode.new(def_id, p.mat, p.pos, p.yaw, p.pitch_steps, p.roll_steps, Vector3.ZERO, p.paint))
	_settle()
	_commit()


## Paint blocks, walls and pieces a hex colour; null clears. They keep their material.
func paint(keys: Array, hex: Variant) -> void:
	_begin()
	for k: int in keys:
		if walls.has(k):
			_set_node(k, WallNode.new(walls[k].mat, hex, hex))
		elif cells.has(k):
			_set_node(k, CellNode.new(cells[k].mat, hex, cells[k].shape))
		elif NodeKey.is_piece(k) and has(k):
			var p := pieces[NodeKey.piece_id(k)]
			_set_node(k, PieceNode.new(p.def_id, p.mat, p.pos, p.yaw, p.pitch_steps, p.roll_steps, p.size, hex))
	_commit()


func replace_material(keys: Array, mat: String) -> void:
	_begin()
	for k: int in keys:
		if not has(k):
			continue
		if NodeKey.is_piece(k):
			var p := pieces[NodeKey.piece_id(k)]
			_set_node(k, PieceNode.new(p.def_id, mat, p.pos, p.yaw, p.pitch_steps, p.roll_steps, p.size, p.paint))
		elif k < 0:
			_set_node(k, WallNode.new(mat, walls[k].paint0, walls[k].paint1))
		else:
			_set_node(k, CellNode.new(mat, cells[k].paint, cells[k].shape))
	_settle()
	_commit()


# ---------- liquids ----------
## Cells a liquid poured in here would fill, up to this level. Empty when it would
## run out, or when the cell itself is taken.
func liquid_fill(at: Vector3i) -> Array[int]:
	if not Liquids.in_range(at) or not _takes_liquid(NodeKey.cell(at.x, at.y, at.z)):
		return []
	_index_pieces()
	return liquids.fill_keys(at, func(k: int, dir: int) -> bool:
		return open_to_liquid(k, dir) and not _piece_between(k, k + Liquids.STEPS[dir]))


## For water wheels: how well the liquid here pushes, 0 when there is none.
func push_at(at: Vector3) -> float:
	var c := Vector3i((at / Catalog.CELL).floor())
	if not Liquids.in_range(c):
		return 0.0
	var k := NodeKey.cell(c.x, c.y, c.z)
	var skin: int = moving.get(k, liquids.cells.get(k, Liquids.NONE))
	return 0.0 if skin == Liquids.NONE else Liquids.SKINS[skin].push


## For boilers.
func hot_at(at: Vector3) -> bool:
	var c := Vector3i((at / Catalog.CELL).floor())
	if not Liquids.in_range(c):
		return false
	var k := NodeKey.cell(c.x, c.y, c.z)
	var skin: int = moving.get(k, liquids.cells.get(k, Liquids.NONE))
	return skin != Liquids.NONE and Liquids.SKINS[skin].id == "lava"


## Put liquid in these cells; those taken by blocks or ground are skipped. Returns
## how many changed.
func pour_liquid(keys: Array, skin: int) -> int:
	return _change_liquid(keys.filter(_takes_liquid), skin)


## Turn the whole pool this cell belongs to into another liquid.
func reskin_liquid(k: int, skin: int) -> int:
	return _change_liquid(liquids.pool(k), skin)


func drain_liquid(k: int) -> int:
	return _change_liquid(liquids.pool(k), Liquids.NONE)


func _change_liquid(keys: Array, skin: int) -> int:
	_begin()
	liquids.edit(keys, skin, _rec.liquids)
	var changed := _rec.liquids.size()
	_commit()
	return changed


func _takes_liquid(k: int) -> bool:
	return not mats.has(k) and not _buried(k)


## Is the way from a cell to its neighbour free of blocks, walls and ground? Dirs
## are those of Liquids. Pieces don't count: they rarely cover a whole face.
func open_to_liquid(k: int, dir: int) -> bool:
	var n := k + Liquids.STEPS[dir]
	if mats.has(n):
		return false
	if dir < 4:  # the edge wall sits on the low side of the higher cell
		if mats.has(-((maxi(k, n) << 1) + (1 if dir < 2 else 0) + 1)):
			return false
	return not _buried(n)


## Is the whole cell under ground? Half-buried ones count as free: that is a shore.
func _buried(k: int) -> bool:
	var c := NodeKey.cell_of(k)
	if terrain.is_level():
		return c.y < 0
	return terrain.range_over_cells(c.x, c.z, c.x + 1, c.z + 1).x >= (c.y + 1) * Catalog.CELL - 0.01


func _piece_between(k: int, n: int) -> bool:
	if pieces.is_empty():
		return false
	const HALF := Vector3(0.5, 0.5, 0.5)
	var a := (Vector3(NodeKey.cell_of(k)) + HALF) * Catalog.CELL
	var b := (Vector3(NodeKey.cell_of(n)) + HALF) * Catalog.CELL
	for place in [k, n]:
		for id: int in _pieces_at.get(place, []):
			var p := pieces[NodeKey.piece_id(id)]
			var def := Catalog.pieces[p.def_id]
			if def.passable or def.kind == "opening":
				continue
			var back := p.at.affine_inverse()
			if AABB(-p.size / 2, p.size).intersects_segment(back * a, back * b):
				return true
	return false


# ---------- decor ----------
func _next_decor_id() -> int:
	var id := 1
	for d: Variant in decor:
		id = maxi(id, DecorShape.id_of(d) + 1)
	for s: Structure in structures:
		for d: Dictionary in s.decor:
			id = maxi(id, DecorShape.id_of(d) + 1)
	return id


func decor_index(id: int) -> int:
	return decor.find_custom(func(d: Variant) -> bool: return DecorShape.id_of(d) == id)


## Null when there is no decor with this id.
func decor_by_id(id: int) -> Variant:
	var i := decor_index(id)
	return decor[i] if i >= 0 else null


static func _with_field(d: Dictionary, key: String, value: Variant) -> Dictionary:
	var changed := d.duplicate()
	if value == null:
		changed.erase(key)
	else:
		changed[key] = value
	return changed


## Add a decor entry (the save's own shape). Returns its new id.
func place_decor(entry: Dictionary) -> int:
	var id := _next_decor_id()
	entry["id"] = id
	_begin()
	decor.append(entry)
	_commit()
	return id


## Several at once, as one edit.
func place_all_decor(entries: Array) -> void:
	var id := _next_decor_id()
	_begin()
	for entry: Dictionary in entries:
		entry["id"] = id
		id += 1
		decor.append(entry)
	_commit()


## A trapdoor and the hole it covers, as one edit. Ask Trapdoors.problem first.
func place_trapdoor(entry: Dictionary) -> int:
	var id := _next_decor_id()
	entry["id"] = id
	_begin()
	for k in Trapdoors.cells(entry):
		_set_node(k, null)
	decor.append(entry)
	_settle()
	_commit()
	return id


func remove_decor(id: int) -> bool:
	var i := decor_index(id)
	if i < 0:
		return false
	_begin()
	var put_down := _drop_decor(i)
	for k in range(decor.size() - 1, -1, -1):  # whoever walked in a treadwheel goes with it
		if DecorShape.type_of(decor[k]) == "mech_walker" and RotationParts.wheel_of(decor[k], decor) == 0:
			_drop_decor(k)
	if put_down:
		_settle()
	_commit()
	return true


## True when it carried blocks, which are then back in the building.
func _drop_decor(i: int) -> bool:
	var id := DecorShape.id_of(decor[i])
	var carried := structure_of(id)
	if carried != null:
		_put_down(carried)
	decor.remove_at(i)
	links = links.filter(func(l: LogicLink) -> bool: return l.from != id and l.to != id)
	return carried != null


## Set one field of a decor entry; null removes it.
func set_decor_field(id: int, key: String, value: Variant) -> bool:
	return set_decor_fields([id], key, value)


## The same for several, as one edit. False when none of them exists.
func set_decor_fields(ids: Array, key: String, value: Variant) -> bool:
	var at := ids.map(decor_index).filter(func(i: int) -> bool: return i >= 0)
	if at.is_empty():
		return false
	_begin()
	for i: int in at:
		decor[i] = _with_field(decor[i], key, value)
	_commit()
	return true


## Another entry in the place of this one. It keeps the id.
func replace_decor(id: int, entry: Dictionary) -> void:
	var i := decor_index(id)
	if i < 0:
		return
	entry["id"] = id
	_begin()
	decor[i] = entry
	_commit()


# ---------- what bearings and pistons carry ----------
## The Structure a bearing or piston carries, or null.
func structure_of(id: int) -> Structure:
	for s: Structure in structures:
		if s.mover == id:
			return s
	return null


func load_of(id: int) -> MovingLoad:
	var s := structure_of(id)
	return s.solid(thin) if s != null else null


## Does something carried belong in this place?
func _is_attached(k: int) -> bool:
	return structures.any(func(s: Structure) -> bool: return s.nodes.has(k))


## Every node and piece of furniture inside a box: [node keys, decor ids].
func inside(box: AABB) -> Array:
	var keys: Array[int] = []
	var near := box.grow(0.01)
	for k in places_touching(box):
		if mats.has(k) and near.has_point(box_of(k).get_center()):
			keys.append(k)
	for id in pieces:
		if near.has_point(pieces[id].box.get_center()):
			keys.append(NodeKey.piece(id))
	var ids: Array[int] = []
	for d: Variant in decor:
		var own := DecorShape.bounds(d)
		if DecorShape.def_of(d) != null and DecorShape.has_bounds(own) and near.has_point(own.get_center()):
			ids.append(DecorShape.id_of(d))
	return [keys, ids]


## Hang these blocks on a bearing or piston, with what it carries already. Only those
## that reach its face through each other come along, and the furniture that nothing
## else holds. One undo step. Returns "" or why nothing changed.
func attach(id: int, keys: Array, furniture: Array = []) -> String:
	var part: Variant = decor_by_id(id)
	if not DecorShape.type_of(part) in ["mech_bearing", "mech_piston", "mech_rod"]:
		return "Pick a bearing, a piston or a connecting rod first"
	var old := structure_of(id)
	var nodes: Dictionary[int, RefCounted] = {}
	if old != null:
		nodes.merge(old.nodes)
	for k: int in keys:
		if has(k):
			nodes[k] = node_of(k)
	nodes = Structure.joined_to(Structure.face(part), nodes, thin)
	var before := old.nodes.size() if old != null else 0
	if nodes.size() <= before and (old == null or furniture.is_empty()):
		return "Those blocks don't reach its face, the brass plate"
	if nodes.size() > Structure.MOST:
		return "That is %d blocks, and %d is the most" % [nodes.size(), Structure.MOST]
	_begin()
	_rec.quiet = true
	for k in nodes:
		if has(k):
			_set_node(k, null)
	_settle()
	if not _rec.collapsed.is_empty():
		return _call_off("Part of the building would fall without them")
	var parts := decor.size()
	var spilled := _drop_fallen_machines(_rec)
	if decor_index(id) < 0:
		return _call_off("It needs something else to hold on to than what it carries")
	if spilled or decor.size() < parts:
		return _call_off("A machine part hangs on them. Move that first")
	var along := _held_by(nodes, furniture)
	if along.any(func(d: Dictionary) -> bool: return MachineCatalog.is_light(d.type)):
		return _call_off("A torch or lantern hangs on them. Move that first")
	decor = decor.filter(func(d: Variant) -> bool: return not along.any(is_same.bind(d)))
	structures.erase(old)
	structures.append(Structure.new(id, nodes, (old.decor if old != null else []) + along))
	_commit()
	return ""


func _call_off(why: String) -> String:
	_rollback()
	return why


## The furniture asked for, and what only stood on or hung from these nodes, which are
## out of the building already, or on such furniture.
func _held_by(nodes: Dictionary[int, RefCounted], furniture: Array) -> Array:
	var holding: Array[AABB] = []
	var around := AABB()
	for k in nodes:
		holding.append(Structure.box_of(k, nodes[k], thin).grow(0.06))
		around = holding[-1] if holding.size() == 1 else around.merge(holding[-1])
	var along := []
	var loose := []
	for d: Variant in decor:
		if DecorShape.def_of(d) == null:
			continue
		var box := DecorShape.bounds(d)
		if DecorShape.id_of(d) in furniture:
			along.append(d)
			holding.append(box.grow(0.06))
			around = around.merge(holding[-1])
		elif box.position.y > terrain.highest_under(box) + 0.05:
			loose.append([d, box])
	var found := true
	while found:  # a mug on a table on the blocks
		found = false
		for row: Array in loose.duplicate():
			var box: AABB = row[1]
			if box.intersects(around) and holding.any(func(b: AABB) -> bool: return b.intersects(box)) 					and not touches_anything(box):
				loose.erase(row)
				along.append(row[0])
				holding.append(box.grow(0.06))
				around = around.merge(holding[-1])
				found = true
	return along


## Let a bearing or piston go of everything: it is part of the building again, and falls
## if nothing holds it. Returns what collapsed.
func detach(id: int) -> Array[int]:
	var s := structure_of(id)
	if s == null:
		return []
	_begin()
	_rec.quiet = true
	_put_down(s)
	_settle()
	return _commit()


func _put_down(s: Structure) -> void:
	structures.erase(s)
	for k in s.nodes:
		if not has(k):
			_set_node(k, s.nodes[k])
	decor.append_array(s.decor)


## For RoomSettings.set_value. Entries that change must be new ones.
func set_room_settings(list: Array) -> void:
	_begin()
	room_settings = list
	_commit()


# ---------- machine parts and their links ----------
## Is this part on the ground, against a block, wall or piece, or a rotating part or
## pipe that joins on to another?
func mounted(part: Variant) -> bool:
	if RotationParts.stands(DecorShape.type_of(part)):
		return _anchored(part)
	return _anchored(part) or decor.any(func(d: Variant) -> bool: return _holds(d, part))


func _anchored(part: Variant) -> bool:
	var type := DecorShape.type_of(part)
	if type == "mech_walker":
		return false  # the wheel carries them
	var box := RotationParts.foot_box(part) if RotationParts.stands(type) else _hold_box(part)
	return DecorShape.has_bounds(box) and (box.position.y <= terrain.highest_under(box) + 0.05
			or touches_anything(box))


static func _hold_box(part: Variant) -> AABB:
	if Wires.is_wire(part) and DecorShape.has_bounds(DecorShape.bounds(part)):
		return Wires.hold_box(part)
	return RotationParts.hold_box(part) if RotationParts.is_part(DecorShape.type_of(part)) else DecorShape.bounds(part)


## Rotating parts and pipes hang on to each other, so they can cross a room.
static func _hangs(type: String) -> bool:
	return RotationParts.is_part(type) or FlowParts.is_part(type)


static func _holds(a: Variant, b: Variant) -> bool:
	return _hangs(DecorShape.type_of(a)) and _hangs(DecorShape.type_of(b)) \
			and not is_same(a, b) and _hold_box(a).grow(PAD).intersects(_hold_box(b))


func _mounted_parts() -> Array[int]:
	var ids: Array[int] = []
	for d: Variant in decor:
		if MachineCatalog.def_of(d) != null and _anchored(d):
			ids.append(DecorShape.id_of(d))
	return ids


## Parts whose wall, floor or ground just went go with it, links included. True when one
## of them carried blocks, which are then back in the building.
func _drop_fallen_machines(r: EditRecord) -> bool:
	var gone: Array[AABB] = []
	for k in r.before:
		if r.before[k] != null and (not has(k) or NodeKey.is_piece(k) and node_of(k).box != r.before[k].box):
			gone.append(r.before[k].box if NodeKey.is_piece(k) else box_of(k))
	if gone.is_empty() and r.mounted.is_empty():
		return false
	var carrying := structures.size()
	var around := gone[0] if not gone.is_empty() else AABB()
	for box in gone:
		around = around.merge(box)
	var loose: Array[Dictionary] = []
	for i in range(decor.size() - 1, -1, -1):
		if MachineCatalog.def_of(decor[i]) == null:
			continue
		var held := r.mounted.has(DecorShape.id_of(decor[i]))
		if not held:
			var box := _hold_box(decor[i]).grow(PAD)
			held = box.intersects(around) and gone.any(func(b: AABB) -> bool: return box.intersects(b))
		if held and not _anchored(decor[i]):
			if _hangs(decor[i].type) and not RotationParts.stands(decor[i].type):
				loose.append(decor[i])
			else:
				_drop_decor(i)
	for part in loose:
		_drop_hanging(part)
	return structures.size() < carrying


## A rotating part or pipe lost its wall: unless the parts it joins on to reach another
## one, they all fall together.
func _drop_hanging(part: Dictionary) -> void:
	var train: Array[Dictionary] = [part]
	var at := 0
	while at < train.size():
		if _anchored(train[at]):
			return
		for d: Variant in decor:
			if _holds(d, train[at]) and not train.any(func(e: Dictionary) -> bool: return is_same(d, e)):
				train.append(d)
		at += 1
	for d in train:
		var i := decor_index(DecorShape.id_of(d))
		if i >= 0:
			_drop_decor(i)


## Can one part's signal feed another, or a belt join them? "" = yes, else the reason.
func link_problem(from: int, to: int) -> String:
	return _link_problem(from, to, decor_by_id(from), decor_by_id(to))


static func _link_problem(from: int, to: int, a: Variant, b: Variant) -> String:
	if from == to:
		return "A part can't feed itself"
	if a == null or b == null:
		return "Part not found"
	match _tie(a, b):
		"belt": return RotationParts.belt_problem(a, b)
		"cable": return ElectricSim.cable_problem(a, b)
		"rope": return Movers.rope_problem(a, b)
	var sender := MachineCatalog.def_of(a)
	if not Wires.is_wire(a) and (sender == null or not sender.has_output):
		return "Start from a part that sends a signal"
	if Wires.is_wire(b):
		return ""
	var taker := MachineCatalog.def_of(b)
	if not (taker.has_input if taker != null else MachineCatalog.is_light(DecorShape.type_of(b))):
		return "That part takes no signal"
	return ""


## The port of a link that starts here and carries no signal: "belt", "cable", "rope" or
## "". Wire carries both: what it goes to decides.
static func _tie(d: Variant, to: Variant = null) -> String:
	var type := DecorShape.type_of(d)
	if to != null and Wires.is_wire(d) and not ElectricSim.is_part(DecorShape.type_of(to)):
		return ""
	return "belt" if type == "mech_pulley" else "rope" if type in ["mech_winch", "mech_block"] else "cable" if ElectricSim.is_part(type) else ""


## Link two parts, or step an existing link on: on a latch or trap set, reset, none;
## anywhere else on, none. Returns the new port ("" is plain or set, "belt" between
## pulleys, "cable" between electrical parts, "rope" from a winch), or null when the link is gone. Ask link_problem first.
func cycle_link(from: int, to: int) -> Variant:
	var tie := _tie(decor_by_id(from), decor_by_id(to))
	var at := links.find_custom(func(l: LogicLink) -> bool:
		return l.from == from and l.to == to or tie != "" and l.from == to and l.to == from)
	var taker := MachineCatalog.def_of(decor_by_id(to))
	var latch := taker != null and MachineCatalog.has_reset(taker.kind)
	var port: Variant = tie if at < 0 else "reset" if tie == "" and latch and links[at].port == "" else null
	_begin()
	if at >= 0:
		links.remove_at(at)
	if port != null:
		links.append(LogicLink.new(from, to, port))
	_commit()
	return port


## Add links between parts that are both here, by their new ids if given.
func add_links(more: Array, ids: Variant = null) -> void:
	if more.is_empty():
		return
	var by_id := {}
	for d: Variant in decor:
		by_id[DecorShape.id_of(d)] = d
	var there := {}
	for l: LogicLink in links:
		there[Vector2i(l.from, l.to)] = true
	for l: LogicLink in more:
		var from: int = l.from if ids == null else ids.get(l.from, -1)
		var to: int = l.to if ids == null else ids.get(l.to, -1)
		var pair := Vector2i(from, to)
		if not there.has(pair) and _link_problem(from, to, by_id.get(from), by_id.get(to)) == "":
			there[pair] = true
			links.append(LogicLink.new(from, to, l.port if _tie(by_id[from], by_id[to]) == "" else _tie(by_id[from], by_id[to])))


# ---------- reactions ----------
## Let the building answer an edit, inside the edit's own undo step.
func _react(r: EditRecord) -> void:
	if r.reacted:
		return
	react_notes = []
	_keep_hand_edits(r)
	if r.quiet or not react:
		return
	_fit_new_frames(r)
	if absf(terrain.res - Catalog.CELL) > 1e-9:
		return
	if terrain.is_unpainted() and reactions.is_empty():
		return
	var area := _edited_area(r)
	if area.has_area():
		_react_in(area)


## Openings the stroke in progress would make if it ended now.
func coming() -> Array[DoorwayFinder.Site]:
	if _stroke == null or not react or terrain.is_unpainted() or absf(terrain.res - Catalog.CELL) > 1e-9:
		return []
	var so_far := EditRecord.new()
	so_far.ground = _stroke
	var area := _edited_area(so_far)
	return Reactions.plan(reactions, _path_view(), area).open if area.has_area() else []


func _react_in(area: Rect2i) -> void:
	var plan := Reactions.plan(reactions, _path_view(), area)
	for old in plan.forget + plan.close:
		reactions.erase(old)
	if not plan.close.is_empty():
		for old in plan.close:
			_close(old)
		_settle()
	for site in plan.open:
		if not _open(site):
			site.refused = "Part of the building would fall without that wall"
			plan.refused.append(site)
	for site in plan.refused:
		if not site.refused in react_notes:
			react_notes.append(site.refused)


## An opening whose blocks or door the player changed by hand is theirs from then on.
## A window they take out takes its hole along.
func _keep_hand_edits(r: EditRecord) -> void:
	var gone: Array[Reactions.Reaction] = []
	for i in reactions.size():
		var made: Reactions.Reaction = reactions[i]
		var filled := made.before.keys().any(func(k: int) -> bool: return r.before.has(k))
		var swapped := made.doors.any(func(id: int) -> bool: return r.before.has(NodeKey.piece(id)))
		if not (filled or swapped):
			continue
		if not made.is_frame():
			reactions[i] = made.as_plain()
		elif filled or not pieces.has(made.doors[0]):
			gone.append(made)
		else:
			reactions[i] = made.with({mat = pieces[made.doors[0]].mat})
	var closed := false
	for made in gone:
		reactions.erase(made)
		var k := NodeKey.piece(made.doors[0])
		# One that fell went with its wall.
		if react and not r.quiet and not has(k) and not k in r.collapsed \
				and not made.before.keys().any(func(b: int) -> bool: return r.before.has(b)):
			_close(made)
			closed = true
	if closed:
		_settle()


## Grid points an edit may matter to.
func _edited_area(r: EditRecord) -> Rect2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for id: int in r.ground:
		# The path may already have touched a wall, and only now be long enough.
		var p := Vector2i(id % terrain.n + roundi(terrain.ox / terrain.res), id / terrain.n + roundi(terrain.oz / terrain.res))
		lo = lo.min(p - Vector2i(8, 8))
		hi = hi.max(p + Vector2i(8, 8))
	for k in r.before:
		if NodeKey.is_piece(k):
			continue
		var at := NodeKey.cell_of(k if k >= 0 else (-k - 1) >> 1)
		lo = lo.min(Vector2i(at.x - 3, at.z - 3))
		hi = hi.max(Vector2i(at.x + 4, at.z + 4))
	return Rect2i(lo, hi - lo + Vector2i.ONE) if hi.x >= lo.x else Rect2i()


func _path_view() -> DoorwayFinder.View:
	var own := {}
	for made: Reactions.Reaction in reactions:
		if not made.is_frame():
			for id in made.doors:
				own[id] = true
	return _view(own)


## `own`: pieces that are in nobody's way.
func _view(own: Dictionary) -> DoorwayFinder.View:
	const PATH := 4  # its place in Terrain.LAYERS
	var v := DoorwayFinder.View.new()
	v.cells = cells
	v.walls = walls
	v.ground = terrain.height_at
	var i0 := roundi(terrain.ox / terrain.res)
	var j0 := roundi(terrain.oz / terrain.res)
	var n := terrain.n
	var layer := terrain.layer
	v.is_path = func(x: int, z: int) -> bool:
		var i := x - i0
		var j := z - j0
		return i >= 0 and j >= 0 and i < n and j < n and layer[j * n + i] == PATH
	v.blocked = func(box: AABB) -> bool:
		for id in pieces:
			if not own.has(id) and box.intersects(pieces[id].box):
				return true
		return decor.any(func(d: Variant) -> bool:
			var b := DecorShape.bounds(d)
			return DecorShape.has_bounds(b) and box.intersects(b))
	v.covered = func(x: float, y: float, z: float) -> bool:
		for roof in roof_defs():
			if roof.top_at(x, z) >= y:
				return true
		for id in pieces:
			var b := pieces[id].box
			if b.end.y >= y and x > b.position.x and x < b.end.x and z > b.position.z and z < b.end.z:
				return true
		return false
	return v


## Cut an opening, and hang the door if it is one. False when something would fall:
## then nothing has changed.
func _open(site: DoorwayFinder.Site) -> bool:
	var made := Reactions.Reaction.new()
	made.site = site
	if site.kind != DoorwayFinder.Kind.DOOR:
		return _cut(made)
	return _cut(made, next_piece_id, FrameFitter.piece("doorOpen" if site.width == 2 else "doorOpenWide", "wood", site))


## Take a new reaction's blocks out, put its piece in, and note it down. False when
## something would fall: then nothing has changed.
func _cut(made: Reactions.Reaction, id := -1, piece: PieceNode = null) -> bool:
	update_support()
	var weak := _weak.duplicate()
	for k in made.site.keys:
		if has(k):
			made.before[k] = node_of(k)
			_set_node(k, null)
	var was: PieceNode = pieces.get(id)
	if piece != null:
		_set_node(NodeKey.piece(id), piece)
	update_support()
	if _weak.keys().any(func(k: int) -> bool: return not weak.has(k)):
		if piece != null:
			_put_back(NodeKey.piece(id), was)
		_close(made)
		update_support()
		return false
	if piece != null:
		made.doors.append(id)
	reactions.append(made)
	return true


## Put back what stood in an opening.
func _close(made: Reactions.Reaction) -> void:
	for id in made.doors:
		if pieces.has(id):
			_put_back(NodeKey.piece(id), null)
	_refill(made)


func _refill(made: Reactions.Reaction) -> void:
	for k in made.before:
		if not has(k):
			_put_back(k, made.before[k])


## As _set_node, but a node that ends up as the edit found it is no change.
func _put_back(k: int, v: RefCounted) -> void:
	_set_node(k, v)
	if is_same(_rec.before[k], v):
		_rec.before.erase(k)
		_rec.after.erase(k)


func reaction_at(point: Vector3) -> Reactions.Reaction:
	return Reactions.at(reactions, point)


## Turn an automatic doorway back into the wall it was, and leave that spot plain; on
## a plain spot, let it react again. One undo step.
func toggle_plain(made: Reactions.Reaction) -> void:
	_begin()
	_rec.reacted = true
	react_notes = []
	if made.is_frame():
		_change_frame(made)
		_settle()
		_commit()
		return
	reactions.erase(made)
	if made.plain:
		_react_in(Reactions.footprint(made.site).grow(3))
	else:
		_close(made)
		reactions.append(made.as_plain())
		_settle()
	_commit()


# ---------- windows and doors hung in a wall ----------
## Where a frame lands when the player points at a wall, or null when that is no wall.
## `refused` says why no hole would be cut there.
func aim_frame(def_id: String, key: int, point: Vector3, normal: Vector3, turned := false) -> DoorwayFinder.Site:
	return FrameFitter.aim(_view({}), def_id, key, point, normal, turned, reactions)


## Hang a frame where it was aimed. Without room for its hole nothing changes, and
## `react_notes` says why.
func hang_frame(def_id: String, mat: String, site: DoorwayFinder.Site) -> bool:
	_begin()
	_rec.reacted = true
	react_notes = []
	var done := _hang(def_id, mat, site)
	_settle()
	_commit()
	return done


func _hang(def_id: String, mat: String, site: DoorwayFinder.Site) -> bool:
	var id := next_piece_id
	_set_node(NodeKey.piece(id), FrameFitter.piece(def_id, mat, site))
	if _fit(id):
		return true
	_put_back(NodeKey.piece(id), null)
	if react_notes.is_empty():
		react_notes.append("There is no wall here any more")
	return false


func _fit_new_frames(r: EditRecord) -> void:
	for k: int in r.before.keys():
		if NodeKey.is_piece(k) and r.before[k] == null and has(k) \
				and "opening" in Catalog.pieces[pieces[NodeKey.piece_id(k)].def_id].tags:
			_fit(NodeKey.piece_id(k))


## Cut the hole for a frame that hangs in a wall; at floor level a window becomes a door.
## False when nothing was cut.
func _fit(id: int, as_hung := false) -> bool:
	var view := _view({id: true})
	var hung := pieces[id]
	var site := FrameFitter.site_of(view, hung)
	if site == null:
		return false
	if site.refused != "":
		react_notes.append(site.refused)
		return false
	reactions = reactions.filter(func(o: Reactions.Reaction) -> bool:
		return not (o.plain and o.is_frame() and FrameFitter.overlap(o.site, site)))
	var made := Reactions.Reaction.new()
	made.def = hung.def_id
	made.mat = hung.mat
	if not as_hung:
		var door := FrameFitter.door_for(view, hung, site)
		if door != null:
			made.site = door
			made.turned = true
			if _cut(made, id, FrameFitter.piece("doorOpen", hung.mat, door)):
				return true
			made = made.with({turned = false, before = {} as Dictionary[int, RefCounted]})
	made.site = site
	made.apart = as_hung
	if _cut(made, id, hung):
		return true
	react_notes.append("Part of the building would fall without that wall")
	return false


## X on a frame. A door goes back to the window it was, a joined window to separate
## ones, any other to plain wall; once more brings it back.
func _change_frame(made: Reactions.Reaction) -> void:
	if made.plain:
		_hang(made.def, made.mat, made.site)
		return
	if made.turned or (made.apart and _would_turn(made)):
		var id := made.doors[0]
		reactions.erase(made)
		_refill(made)
		_set_node(NodeKey.piece(id), FrameFitter.piece(made.def, made.mat, FrameFitter.window_site(made)))
		_fit(id, made.turned)
		return
	var group := frame_group(made)
	if group.size() > 1:
		for one in group:
			reactions[reactions.find(one)] = one.with({apart = not made.apart})
		return
	reactions.erase(made)
	_close(made)
	reactions.append(made.with({plain = true, apart = false, doors = [] as Array[int],
			before = {} as Dictionary[int, RefCounted]}))


func _would_turn(made: Reactions.Reaction) -> bool:
	return made.def == "windowFrame" \
			and FrameFitter.door_for(_view({made.doors[0]: true}), pieces[made.doors[0]], made.site) != null


## The windows this one is joined with, or would be if they weren't kept apart.
func frame_group(made: Reactions.Reaction) -> Array:
	for group: Array in FrameFitter.groups(reactions, made.apart):
		if made in group:
			return group
	return [made]


func _join_windows() -> void:
	var now := FrameFitter.open_sides(reactions, pieces)
	for id: int in now.merged(joined):
		if now.get(id, 0) != joined.get(id, 0) and pieces.has(id):
			dirty_chunks[chunk_at(pieces[id].pos)] = true
	joined = now


# ---------- terrain ----------
var _stroke: Variant = null  # vertex edits of the open stroke
var _stroke_decor: Array[int] = []
var _stroke_mounted: Array[int] = []


func in_terrain_stroke() -> bool:
	return _stroke != null


## One brush dab. Dabs collect until end_terrain_stroke, so a whole drag is one
## undo step and support is worked out once.
func brush_terrain(op: Terrain.BrushOp, x: float, z: float, radius: float, strength: float, target := 0.0,
		layer := 0) -> bool:
	if _stroke == null:
		_stroke = {}
		_stroke_decor = _ground_decor()
		_stroke_mounted = _mounted_parts()
	return terrain.brush(op, x, z, radius, strength, target, layer, _stroke)


## Close the stroke: loose furniture follows the ground, and anything that lost its
## footing collapses. Returns what fell.
func end_terrain_stroke() -> Array[int]:
	if _stroke == null:
		return []
	var edits: Dictionary = _stroke
	_stroke = null  # first: _begin closes an open stroke
	if edits.is_empty():
		return []
	_begin()
	_rec.ground = edits
	_rec.mounted = _stroke_mounted  # the ground has already moved under them
	_drop_to_ground(_stroke_decor)
	if edits.values().any(func(e: Vector4) -> bool: return e.x != e.z):
		ground_moved(terrain.area_of(edits))
		_settle()
	return _commit()


## Indices of decor that stands straight on the ground right now.
func _ground_decor() -> Array[int]:
	var found: Array[int] = []
	for i in decor.size():
		if decor[i] is Dictionary and decor[i].get("pos") is Dictionary:
			var p := DecorShape.pos_of(decor[i])
			if absf(p.y - terrain.height_at(p.x, p.z)) < 0.03:
				found.append(i)
	return found


func _drop_to_ground(indices: Array[int]) -> void:
	for i in indices:
		var p := DecorShape.pos_of(decor[i])
		var y := JsonText.num(decor[i].pos.get("y"))
		var to := terrain.height_at(p.x, p.z)
		if absf(to - y) < 1e-6:
			continue
		var d: Dictionary = decor[i].duplicate(true)
		d.pos["y"] = JsonText.r4(to)
		if d.get("bounds") is Dictionary and JsonText.is_num(d.bounds.get("top")):
			d.bounds["top"] = JsonText.r4(d.bounds.top + to - y)
		decor[i] = d


## Solid blocks from the ground up to a level top, for a grid rectangle: the top
## clears the highest ground inside it.
func foundation_keys(xa: int, za: int, xb: int, zb: int) -> Array[int]:
	var x0 := mini(xa, xb)
	var x1 := maxi(xa, xb)
	var z0 := mini(za, zb)
	var z1 := maxi(za, zb)
	var top := floori(terrain.range_over_cells(x0, z0, x1, z1).y / Catalog.CELL + 1e-6) + 1
	var keys: Array[int] = []
	for x in range(x0, x1):
		for z in range(z0, z1):
			var low := terrain.range_over_cells(x, z, x + 1, z + 1).x
			for y in range(floori(low / Catalog.CELL + 1e-6), top):
				var k := NodeKey.cell(x, y, z)
				if not has(k):
					keys.append(k)
	return keys


## Dig a cellar under a grid rectangle and line it with block walls and a floor. The
## slope of the hole falls inside the wall blocks, so it never shows. Whatever stands
## above is left alone: if any of it would fall, nothing is dug. Returns "" when dug,
## otherwise the reason it was not.
func dig_cellar(xa: int, za: int, xb: int, zb: int, depth_cells: int, mat: String) -> String:
	const C := Catalog.CELL
	var x0 := mini(xa, xb)
	var x1 := maxi(xa, xb)
	var z0 := mini(za, zb)
	var z1 := maxi(za, zb)
	var w := x1 - x0
	var d := z1 - z0
	if w < MIN_CELLAR or d < MIN_CELLAR:
		return "A cellar needs at least 2 x 2 m."
	if absf(terrain.res - C) > 1e-9:
		return "This ground is too coarse to dig a cellar."
	var vi := roundi((x0 * C - terrain.ox) / C)
	var vj := roundi((z0 * C - terrain.oz) / C)
	if vi < 0 or vj < 0 or vi + w > terrain.n - 1 or vj + d > terrain.n - 1:
		return "That is outside the ground you can dig."
	# Level with the highest ground around it, so soil never spills in.
	var top := ceili(terrain.range_over_cells(x0, z0, x1, z1).y / C - 1e-6)
	var bottom := top - depth_cells - 1
	var dug := bottom * C + C / 2  # inside the floor slab
	if dug < Terrain.MIN_HEIGHT:
		return "That is too deep."

	_begin()
	_rec.quiet = true
	update_support()
	var weak := _weak.duplicate()  # what would fall anyway
	_rec.mounted = _mounted_parts()
	var loose := _ground_decor()
	for j in range(1, d):
		for i in range(1, w):
			var id := terrain.index(vi + i, vj + j)
			terrain.edit(id, minf(terrain.h[id], dug), terrain.layer[id], _rec.ground)
	for x in range(x0, x1):
		for z in range(z0, z1):
			var wall := x == x0 or x == x1 - 1 or z == z0 or z == z1 - 1
			for y in range(bottom, top if wall else bottom + 1):
				var k := NodeKey.cell(x, y, z)
				if not has(k):
					_set_node(k, CellNode.new(mat))
	_drop_to_ground(loose)
	ground_moved(terrain.area_of(_rec.ground))
	_settle()
	if _rec.collapsed.any(func(k: int) -> bool: return not weak.has(k)):
		_rollback()
		return "The building above would fall in. Try a smaller cellar, or a stronger floor above it."
	_commit()
	return ""


# ---------- decay and overgrowth ----------
## One brush dab on a surface; an amount below 0 cleans. Dabs collect until
## end_weather_stroke, so a whole drag is one undo step. Nothing is rebuilt.
func brush_weather(channel: Weathering.Channel, hit: Vector3, normal: Vector3, radius: float, amount: float) -> bool:
	if not weathering.in_stroke():
		end_terrain_stroke()
	return weathering.dab(channel, hit, normal, radius, amount, cells, walls)


func end_weather_stroke() -> void:
	var edits := weathering.end_stroke()
	if not edits.is_empty():
		var r := EditRecord.new()
		r.weather = edits
		_keep(r)


# ---------- smooth roofs ----------
## Readable roofs. They are shared: copy one before changing it.
func roof_defs() -> Array[RoofDef]:
	return _roof_defs.values()


## The same by index in roofs.
func roofs_by_index() -> Dictionary[int, RoofDef]:
	return _roof_defs


## A smooth roof carries what is made to stand on it.
func piece_grounded(p: PieceNode) -> bool:
	return super(p) or Rooftops.is_one(p.def_id) and _roof_defs.values().any(Rooftops.rests_on.bind(p))


## Exported roof shells go when the smooth roof they stand for is here.
func drop_baked_roofs() -> void:
	if _roof_defs.is_empty():
		return
	for k: int in cells.keys():
		if cells[k].shape is String and cells[k].shape == BAKED_ROOF_SHAPE:
			raw_set(k, null)
	update_support()


## A roof for the walls and blocks among the given nodes, or null when there are
## none. Roof tiles don't count toward the footprint.
func roof_over(keys: Array, hip: bool, pitch: float, mat: String, ridge := "") -> RoofDef:
	const C := Catalog.CELL
	var lo := Vector2(INF, INF)
	var hi := -lo
	var top := -INF
	var colors := {}
	for k: int in keys:
		if NodeKey.is_piece(k) or not has(k):
			continue
		var a: Vector2
		var b: Vector2
		var own: Variant
		if k < 0:
			var w := NodeKey.wall_of(k)  # the wall's line, not its thickness
			a = Vector2(w.x, w.z) * C
			b = a + (Vector2(C, 0) if w.w == 0 else Vector2(0, C))
			top = maxf(top, (w.y + 1) * C)
			own = walls[k].paint0
		else:
			var c := NodeKey.cell_of(k)
			a = Vector2(c.x, c.z) * C
			b = a + Vector2(C, C)
			top = maxf(top, (c.y + 1) * C)
			own = cells[k].paint
		lo = lo.min(a)
		hi = hi.max(b)
		var color: String = own if own is String else Catalog.materials[Catalog.MATERIAL_ORDER[mats[k]]].color
		colors[color] = colors.get(color, 0) + (4 if k < 0 else 1)  # a floor has many cells, walls decide
	if colors.is_empty():
		return null
	var r := RoofDef.make(hip, Rect2(lo, hi - lo), top, pitch, "" if hip else ridge)
	r.color = RoofDef.color_for(mat)
	r.wall_color = colors.keys().reduce(func(a: String, b: String) -> String: return b if colors[b] > colors[a] else a)
	return r


## Put a roof on. A smooth roof already on that spot is replaced, and so are roof
## tiles, gables and trim in its way. Returns how many roof pieces it replaced.
func place_roof(roof: RoofDef) -> int:
	_begin()
	var keep := []
	for i in roofs.size():
		var o: RoofDef = _roof_defs.get(i)
		if o == null or absf(o.y - roof.y) >= 0.6 or not _overlap(o.x0, o.x1, roof.x0, roof.x1) \
				or not _overlap(o.z0, o.z1, roof.z0, roof.z1):
			keep.append(roofs[i])
	keep.append(roof.to_json())
	roofs = keep
	var replaced := 0
	for id: int in pieces.keys():
		var p := pieces[id]
		if not Catalog.pieces[p.def_id].kind in ["roof", "gable"]:
			continue
		if p.pos.x < roof.a - 0.3 or p.pos.x > roof.b + 0.3 or p.pos.z < roof.c - 0.3 or p.pos.z > roof.d + 0.3 \
				or p.pos.y < roof.y - 0.3 or p.pos.y > roof.y + roof.rise + 1:
			continue
		_set_node(NodeKey.piece(id), null)
		replaced += 1
	_settle()
	_commit()
	return replaced


static func _overlap(a0: float, a1: float, b0: float, b1: float) -> bool:
	return minf(a1, b1) - maxf(a0, b0) > 0.05


func remove_roof(index: int) -> bool:
	if index < 0 or index >= roofs.size():
		return false
	_begin()
	var keep := roofs.duplicate()
	keep.remove_at(index)
	roofs = keep
	_settle()
	_commit()
	return true


## key: "color" is the covering, "paint" a colour over it, null for none.
func paint_roof(index: int, color: Variant, key := "color") -> bool:
	if index < 0 or index >= roofs.size() or not roofs[index] is Dictionary:
		return false
	_begin()
	var next := roofs.duplicate()
	next[index] = _with_field(next[index], key, color)
	roofs = next
	_commit()
	return true


# ---------- blueprints ----------
## Why a turned blueprint can't go here, shifted by whole cells, or "" when it can.
## Walls may land on walls: two rooms share one.
func stamp_problem(part: Blueprint.Turned, by: Vector3i) -> String:
	var footing := false
	var any := false
	var shift := NodeKey.cell(by.x, by.y, by.z) - NodeKey.cell(0, 0, 0)
	for k in part.world.cells:
		var t := k + shift
		if has(t) or _is_attached(t):
			return "Something is in the way."
		any = true
		footing = footing or has_footing(t)
	for k in part.world.walls:
		var t := k - 2 * shift
		if has(t):
			footing = true
			continue
		any = true
		footing = footing or has_footing(t)
	for p: PieceNode in part.world.pieces.values():
		var at := p.moved(Vector3(by) * Catalog.CELL)
		for q: PieceNode in pieces.values():
			if q.def_id == at.def_id and q.pos.distance_to(at.pos) < 0.05:
				return "Something is in the way."
		any = true
		footing = footing or at.box.position.y <= terrain.highest_under(at.box) + 0.05 \
				or Array(places_touching(at.box)).any(has)
	for s: Structure in part.world.structures:
		for k in s.moved(0, by, {}, next_piece_id).nodes:
			if not NodeKey.is_piece(k) and (has(k) or _is_attached(k)):
				return "Something is in the way."
	if not any:
		return "It is already there."
	return "" if footing else "It has nothing to stand on here."


## Stamp a turned blueprint, shifted by whole cells, as one undo step. Returns what
## collapsed. Ask stamp_problem first.
func stamp(part: Blueprint.Turned, by: Vector3i) -> Array[int]:
	const C := Catalog.CELL
	var shift := NodeKey.cell(by.x, by.y, by.z) - NodeKey.cell(0, 0, 0)
	var move := Vector3(by) * C
	_begin()
	_rec.quiet = true
	if not part.dug.is_empty():
		_rec.mounted = _mounted_parts()
		var loose := _ground_decor()
		for v: Vector3 in part.dug:
			# Dug vertices sit on the 0.5 m lattice; skip any off this ground.
			var fi := ((v.x + by.x) * C - terrain.ox) / terrain.res
			var fj := ((v.y + by.z) * C - terrain.oz) / terrain.res
			var i := roundi(fi)
			var j := roundi(fj)
			if absf(fi - i) > 1e-6 or absf(fj - j) > 1e-6 or i < 1 or j < 1 or i > terrain.n - 2 or j > terrain.n - 2:
				continue
			var id := terrain.index(i, j)
			var h := maxf(Terrain.MIN_HEIGHT, (part.ground + by.y) * C - v.z)
			terrain.edit(id, minf(terrain.h[id], h), terrain.layer[id], _rec.ground)
		_drop_to_ground(loose)
	for k in part.world.cells:
		_set_node(k + shift, part.world.cells[k])
	for k in part.world.walls:
		if not has(k - 2 * shift):
			_set_node(k - 2 * shift, part.world.walls[k])
	for p: PieceNode in part.world.pieces.values():
		_set_node(NodeKey.piece(next_piece_id), p.moved(move))
	var ids := {}
	decor.append_array(Blueprint.move_decor(part.world.decor, 0, by, _next_decor_id(), ids))
	for s: Structure in part.world.structures:
		var first := _next_decor_id()
		for i in s.decor.size():
			ids[DecorShape.id_of(s.decor[i])] = first + i
		structures.append(s.moved(0, by, ids, next_piece_id))
		next_piece_id += s.pieces().size()
	add_links(part.world.links, ids)
	for skin in Liquids.SKINS.size():
		liquids.edit(part.world.liquids.cells.keys().filter(func(k: int) -> bool:
			return part.world.liquids.cells[k] == skin and _takes_liquid(k + shift)
		).map(func(k: int) -> int: return k + shift), skin, _rec.liquids)
	markers.append_array(Blueprint.move_markers(part.world.markers, 0, by))
	room_settings = RoomSettings.join(room_settings, RoomSettings.move(part.world.room_settings, 0, by))
	if not part.world.roof_defs().is_empty():
		roofs = roofs + part.world.roof_defs().map(
				func(r: RoofDef) -> Dictionary: return r.turned(0, move).to_json())
	_rec.weather = weathering.stamp(part.world.weathering, shift)
	if not _rec.ground.is_empty():
		ground_moved(terrain.area_of(_rec.ground))
	_settle()
	return _commit()


# ---------- a selection: many things in one edit ----------
## Take away nodes, decor (by id) and smooth roofs (entries of `roofs`) as one undo step.
## Returns what collapsed besides.
func remove_things(keys: Array, ids: Array, roof_entries: Array = []) -> Array[int]:
	_begin()
	for k: int in keys:
		if has(k):
			_set_node(k, null)
	for id: int in ids:
		var i := decor_index(id)
		if i >= 0:
			_drop_decor(i)
	if not roof_entries.is_empty():
		roofs = roofs.filter(func(r: Variant) -> bool: return not _holds_same(roof_entries, r))
	_settle()
	return _commit()


## Shift nodes, decor and roofs by whole cells as one undo step. Decor keeps its id, so
## machine parts stay linked. When something is in the way or would fall, nothing
## moves. Returns "" or the reason.
func move_things(keys: Array, ids: Array, roof_entries: Array, by: Vector3i) -> String:
	var shift := NodeKey.cell(by.x, by.y, by.z) - NodeKey.cell(0, 0, 0)
	var move := Vector3(by) * Catalog.CELL
	var nodes: Dictionary[int, RefCounted] = {}
	for k: int in keys:
		if has(k):
			nodes[k] = node_of(k)
	for k in nodes:
		var to := moved_key(k, shift)
		if to != k and has(to) and not nodes.has(to):
			return "Something is in the way."
	var along := structures.filter(func(s: Structure) -> bool: return s.mover in ids)  # go with what carries them
	var parked := structures.filter(func(s: Structure) -> bool: return not s.mover in ids)
	var taken := func(to: int) -> bool: return parked.any(func(s: Structure) -> bool: return s.nodes.has(to))
	for s: Structure in along:
		for k in s.nodes:
			var to := moved_key(k, shift)
			if not NodeKey.is_piece(k) and (has(to) and not nodes.has(to) or taken.call(to)):
				return "Something is in the way."
	for k in nodes:
		if not NodeKey.is_piece(k) and taken.call(moved_key(k, shift)):
			return "Something is in the way."
	var moving := {}
	for id: int in ids:
		moving[id] = true
	var was_held := {}
	for d: Variant in decor:
		if moving.has(DecorShape.id_of(d)):
			was_held[DecorShape.id_of(d)] = _stands(d)

	_begin()
	_rec.quiet = true
	_rec.reacted = true
	update_support()
	var weak := _weak.duplicate()  # what would fall anyway
	_let_go_of_openings(nodes)
	for k in nodes:
		if not NodeKey.is_piece(k):
			_set_node(k, null)
	for k in nodes:
		_set_node(moved_key(k, shift), nodes[k].moved(move) if NodeKey.is_piece(k) else nodes[k])
	for i in decor.size():
		if moving.has(DecorShape.id_of(decor[i])):
			decor[i] = Blueprint.move_decor([decor[i]], 0, by)[0]
	structures = structures.map(func(s: Structure) -> Structure:
		if not s in along:
			return s
		var there := s.moved(0, by, {}, next_piece_id)
		next_piece_id += s.pieces().size()
		return there)
	if not roof_entries.is_empty():
		roofs = roofs.map(func(r: Variant) -> Variant:
			var def := RoofDef.from_json(r) if _holds_same(roof_entries, r) else null
			return def.turned(0, move).to_json() if def != null else r)
	_settle()
	var problem := ""
	if _rec.collapsed.any(func(k: int) -> bool: return not weak.has(k)):
		problem = "Part of the building would fall."
	for d: Variant in decor:
		if problem == "" and was_held.get(DecorShape.id_of(d), false):
			if not _stands(d):
				problem = "It has nothing to hold on to there."
			elif _clashes(d, moving):
				problem = "Something is in the way."
	if problem != "":
		_rollback()
		return problem
	_commit()
	return ""


## Where a node ends up when it moves by whole cells. Pieces keep their key.
static func moved_key(k: int, shift: int) -> int:
	return k if NodeKey.is_piece(k) else k - 2 * shift if k < 0 else k + shift


## The openings of moved walls and doors turn into ordinary ones. A window that leaves
## its wall behind takes its hole along.
func _let_go_of_openings(nodes: Dictionary[int, RefCounted]) -> void:
	var walls_too := nodes.keys().any(func(k: int) -> bool: return not NodeKey.is_piece(k))
	for made: Reactions.Reaction in reactions.duplicate():
		if made.doors.any(func(id: int) -> bool: return nodes.has(NodeKey.piece(id))):
			reactions.erase(made)
			if made.is_frame() and not walls_too:
				_refill(made)


static func _holds_same(entries: Array, one: Variant) -> bool:
	return entries.any(func(e: Variant) -> bool: return is_same(e, one))


## Does this decor touch the ground, something built or other decor?
func _stands(d: Variant) -> bool:
	if MachineCatalog.def_of(d) != null:
		return mounted(d)
	if _anchored(d):
		return true
	var box := DecorShape.bounds(d)
	return DecorShape.has_bounds(box) and decor.any(func(o: Variant) -> bool:
		return not is_same(o, d) and DecorShape.has_bounds(DecorShape.bounds(o)) \
				and DecorShape.bounds(o).grow(PAD).intersects(box))


## Is a machine part inside another one that isn't moving along?
func _clashes(part: Variant, moving: Dictionary) -> bool:
	if MachineCatalog.def_of(part) == null or Wires.is_wire(part):
		return false
	var box := DecorShape.bounds(part).grow(-0.005)
	return decor.any(func(o: Variant) -> bool:
		if moving.has(DecorShape.id_of(o)) or MachineCatalog.def_of(o) == null or Wires.is_wire(o):
			return false
		if RotationParts.is_part(o.type) or RotationParts.is_part(part.type):
			return RotationParts.clash(o, part)
		return DecorShape.bounds(o).grow(-0.005).intersects(box))


## The flat stretch a wall or block belongs to: joined walls in one line, or joined
## blocks in the layer that faces along `normal`.
func face_at(start: int, normal: Vector3) -> Dictionary[int, bool]:
	var seen: Dictionary[int, bool] = {start: true}
	if not has(start) or NodeKey.is_piece(start):
		return seen
	var steps: Array[int] = []
	if start < 0:
		steps = [2 * NodeKey.DY, 2 * (NodeKey.DX if NodeKey.wall_of(start).w == 0 else NodeKey.DZ)]
	else:
		var out := normal.abs().max_axis_index()
		for axis in 3:
			if axis != out:
				steps.append([NodeKey.DX, NodeKey.DY, NodeKey.DZ][axis])
	var todo := [start]
	while not todo.is_empty():
		var k: int = todo.pop_back()
		for step in steps:
			for n: int in [k + step, k - step]:
				if not seen.has(n) and has(n):
					seen[n] = true
					todo.append(n)
	return seen


# ---------- saving: build-world v3, the web version's fields ----------
func serialize(include_extra := true) -> Dictionary:
	if not structures.is_empty():
		return _serialize_whole(include_extra)
	var cell_rows := []
	for k in cells:
		var c := cells[k]
		var at := NodeKey.cell_of(k)
		var row := [at.x, at.y, at.z, mats[k]]
		if c.paint or c.shape:
			row.append(c.paint if c.paint else 0)
		if c.shape:
			row.append(c.shape)
		cell_rows.append(row)
	var wall_rows := []
	for k in walls:
		var w := walls[k]
		var at := NodeKey.wall_of(k)
		var row := [at.x, at.y, at.z, at.w, mats[k]]
		if w.paint0 or w.paint1:
			row.append(w.paint0 if w.paint0 else 0)
			row.append(w.paint1 if w.paint1 else 0)
		wall_rows.append(row)
	var piece_rows := []
	for id in pieces:
		var p := pieces[id]
		var def := Catalog.pieces[p.def_id]
		var row := [id, p.def_id, mat_index[p.mat], JsonText.r4(p.pos.x), JsonText.r4(p.pos.y),
				JsonText.r4(p.pos.z), JsonText.r4(p.yaw)]
		# Optional: 15-degree steps, then what a reader that doesn't know the id
		# needs to rebuild it. Old readers stop at the yaw.
		var special := not def.tags.is_empty() or def.shape != "box" or p.stretched()
		if p.pitch_steps != 0 or p.roll_steps != 0 or special or p.paint:
			row.append(p.pitch_steps)
			row.append(p.roll_steps)
		var meta := {}
		if special:
			meta = {"tags": def.tags.duplicate() if not def.tags.is_empty() else [def.kind]}
			if def.grip_radius > 0:
				meta["grip"] = def.grip_radius
			if def.shape != "box":
				meta["shape"] = def.shape
			if def.shape != "box" or p.stretched():
				meta["size"] = [JsonText.r4(p.size.x), JsonText.r4(p.size.y), JsonText.r4(p.size.z)]
			if def.shape == "compound":
				meta["parts"] = def.parts.map(RuinPieces.row)
				meta["solids"] = def.solids.map(RuinPieces.row)
			elif RoundTower.is_panel(p.def_id):  # Delver draws any piece that brings its boxes
				meta["parts"] = [RuinPieces.row([Vector3.ZERO, p.size])]
				meta["solids"] = meta.parts
			elif def.shape in ["grate", "buttress"]:
				meta["parts"] = PieceShape.built(p.def_id, p.size).map(func(b: AABB) -> Array: return RuinPieces.row([b.get_center(), b.size]))
				meta["solids"] = [RuinPieces.row([Vector3.ZERO, p.size])] if def.shape == "grate" else meta.parts
			elif Rooftops.is_one(p.def_id):
				var boxes := Rooftops.rows(p)
				meta["parts"] = boxes[0].map(RuinPieces.row)
				meta["solids"] = boxes[1].map(RuinPieces.row)
		if p.paint:
			meta["paint"] = p.paint
		if not meta.is_empty():
			row.append(meta)
		piece_rows.append(row)

	# The eight materials every reader knows, and of the later ones as many as are in use:
	# a building without them is the same file as before.
	var named := Catalog.SHARED_MATERIALS
	for i in range(named, mat_count.size()):
		if mat_count[i] > 0:
			named = i + 1
	for p: PieceNode in pieces.values():  # those aren't in the count
		named = maxi(named, mat_index[p.mat] + 1)
	var save := {
		"format": "build-world", "version": 3, "cell": Catalog.CELL, "thin": thin,
		"mats": Array(Catalog.MATERIAL_ORDER.slice(0, named)), "cells": cell_rows, "walls": wall_rows, "pieces": piece_rows,
		"decor": decor.duplicate(true), "markers": markers.duplicate(true),
	}
	if not roofs.is_empty():
		save["roofs"] = roofs.duplicate(true)
	if not terrain.is_untouched():
		save["terrain"] = terrain.to_json()
	# Derived from the decor and ignored on load, so the two can't disagree.
	var stations := Stations.derive(self)
	if not stations.is_empty():
		save["stations"] = Stations.to_json(stations)
	if not links.is_empty():
		save["links"] = links.map(func(l: LogicLink) -> Array:
			return [l.from, l.to] if l.port == "" else [l.from, l.to, l.port])
	var liquid_rows := liquids.to_json()
	if not liquid_rows.is_empty():
		save["liquids"] = liquid_rows
	if not weathering.is_empty():
		save["weather"] = weathering.to_json()
	if not reactions.is_empty():
		save["reactions"] = Reactions.to_json(reactions)
	if not room_settings.is_empty():
		save["roomSettings"] = room_settings.duplicate(true)
	if include_extra:
		save.merge(extra_fields.duplicate(true), true)
	return save


## With what bearings and pistons carry in its place among the rest, so a reader that
## doesn't know "structures" shows a whole building that stands still.
func _serialize_whole(include_extra: bool) -> Dictionary:
	var own := [cells, walls, pieces, mats, decor, structures]
	cells = cells.duplicate()
	walls = walls.duplicate()
	pieces = pieces.duplicate()
	mats = mats.duplicate()
	decor = decor.duplicate()
	for s: Structure in structures:
		for k in s.nodes:
			var n := s.nodes[k]
			mats[k] = mat_index[n.mat]
			if NodeKey.is_piece(k):
				pieces[NodeKey.piece_id(k)] = n
			elif k < 0:
				walls[k] = n
			else:
				cells[k] = n
		decor.append_array(s.decor)
	structures = []
	var save := serialize(include_extra)
	cells = own[0]
	walls = own[1]
	pieces = own[2]
	mats = own[3]
	decor = own[4]
	structures = own[5]
	save["structures"] = structures.map(func(s: Structure) -> Dictionary: return s.to_json())
	return save


## Take what a save lists as carried out of the building again.
func _read_structures(rows: Variant) -> void:
	structures = []
	for row: Variant in JsonText.list(rows):
		if not row is Dictionary:
			continue
		var id := int(JsonText.num(row.get("mover")))
		if not DecorShape.type_of(decor_by_id(id)) in ["mech_bearing", "mech_piston", "mech_rod"] or structure_of(id) != null:
			continue
		var keys: Array[int] = []
		for c: Variant in JsonText.list(row.get("cells")):
			if _is_row(c, 0, 3):
				keys.append(NodeKey.cell(c[0], c[1], c[2]))
		for w: Variant in JsonText.list(row.get("walls")):
			if _is_row(w, 0, 4):
				keys.append(NodeKey.wall(w[0], w[1], w[2], w[3]))
		for p: Variant in JsonText.list(row.get("pieces")):
			if JsonText.is_num(p):
				keys.append(NodeKey.piece(int(p)))
		var nodes: Dictionary[int, RefCounted] = {}
		for k in keys:
			if has(k):
				nodes[k] = node_of(k)
				raw_set(k, null)
		if nodes.is_empty():
			continue
		var ids := JsonText.list(row.get("decor")).filter(JsonText.is_num).map(func(v: Variant) -> int: return int(v))
		var along := decor.filter(func(d: Variant) -> bool:
			return DecorShape.def_of(d) != null and DecorShape.id_of(d) in ids)
		decor = decor.filter(func(d: Variant) -> bool: return not along.any(is_same.bind(d)))
		structures.append(Structure.new(id, nodes, along))


## Read a save into this world. Files load as authored: nothing collapses. Returns
## "" or what is wrong with it; the world is then only part-filled.
func load_save(data: Dictionary) -> String:
	const DAMAGED := "This save is damaged"
	clear_nodes()
	_undo.clear()
	_redo.clear()
	_rec = null
	_stroke = null
	thin = JsonText.num(data.get("thin"), Catalog.DEFAULT_THIN)
	var names := JsonText.list(data.get("mats", Array(Catalog.MATERIAL_ORDER)))
	var mat_at := func(i: Variant) -> String:  # "" for a material this version doesn't have
		return names[i] if i >= 0 and i < names.size() and mat_index.has(names[i]) else ""

	for e: Variant in JsonText.list(data.get("cells")):
		if not _is_row(e, 0, 4):
			return DAMAGED
		var mat: String = mat_at.call(e[3])
		if mat != "":
			raw_set(NodeKey.cell(e[0], e[1], e[2]),
					CellNode.new(mat, _truthy(e, 4), _truthy(e, 5)))
	for e: Variant in JsonText.list(data.get("walls")):
		if not _is_row(e, 0, 5):
			return DAMAGED
		var mat: String = mat_at.call(e[4])
		if mat != "":
			raw_set(NodeKey.wall(e[0], e[1], e[2], e[3]),
					WallNode.new(mat, _truthy(e, 5), _truthy(e, 6)))
	for e: Variant in JsonText.list(data.get("pieces")):
		if not _is_row(e, 2, 6) or not JsonText.is_num(e[0]) or not e[1] is String:
			return DAMAGED
		var mat: String = mat_at.call(e[2])
		var def_id := Catalog.resolve_piece_id(e[1])
		if mat != "" and Catalog.pieces.has(def_id):
			raw_set(NodeKey.piece(e[0]), PieceNode.new(def_id, mat, Vector3(e[3], e[4], e[5]),
					JsonText.num(e[6]) if e.size() > 6 else 0.0,
					int(JsonText.num(e[7])) if e.size() > 7 else 0,
					int(JsonText.num(e[8])) if e.size() > 8 else 0,
					Stretch.size_from(def_id, e[9].get("size") if e.size() > 9 and e[9] is Dictionary else null),
					e[9].get("paint") if e.size() > 9 and e[9] is Dictionary else null))
	decor = JsonText.list(data.get("decor")).duplicate(true)
	for d: Variant in decor:
		if d is Dictionary and d.get("type") is String and d.type == "mech_hanging_weight":  # joined with the drop weight
			d.type = "mech_weight"
			d["rise"] = Clockwork.MOST_FALL
	markers = JsonText.list(data.get("markers")).duplicate(true)
	roofs = JsonText.list(data.get("roofs")).duplicate(true)
	var ground := Terrain.from_json(data.get("terrain"))
	terrain = ground if ground != null else Terrain.new()
	links = []
	var rows := []
	for e: Variant in JsonText.list(data.get("links")):
		if _is_row(e, 0, 2):
			rows.append(LogicLink.new(e[0], e[1], JsonText.text(e[2]) if e.size() > 2 else ""))
	add_links(rows)
	_read_structures(data.get("structures"))
	liquids = Liquids.from_json(data.get("liquids"))
	weathering.load_json(data.get("weather"))
	reactions = Reactions.from_json(data.get("reactions"))
	joined = {}
	_join_windows()
	room_settings = RoomSettings.read(data.get("roomSettings"))
	extra_fields = {}
	for key: String in data:
		if not key in SAVE_FIELDS and not (key == "terrain" and ground != null):
			extra_fields[key] = data[key].duplicate(true) if data[key] is Array or data[key] is Dictionary else data[key]
	recompute()
	return ""


## Numbers from one index up to another?
static func _is_row(e: Variant, from: int, to: int) -> bool:
	if not e is Array or e.size() < to:
		return false
	for i in range(from, to):
		if not JsonText.is_num(e[i]):
			return false
	return true


static func _truthy(e: Array, i: int) -> Variant:
	return e[i] if e.size() > i and e[i] else null
