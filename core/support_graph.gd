## Everything solid in a building, cells (0.5 m), edge walls and pieces, as one
## graph of what holds what up. BuildWorld adds edits, undo and saving on top.
##
## Support flows out from the ground and loses a share per step, by material. An
## edit only revisits the nodes whose support came through the ones it changed.
class_name SupportGraph
extends MachineSite

const PAD := 0.03  ## gap that still counts as touching
const STEP_RAD := PI / 12  ## piece pitch and roll go in 15-degree steps


# Nodes are never changed once placed: an edit puts a new one in, so undo can
# keep the old ones without copying.
class CellNode:
	var mat: String
	## Hex string or null.
	var paint: Variant
	var shape: Variant

	func _init(p_mat: String, p_paint: Variant = null, p_shape: Variant = null) -> void:
		mat = p_mat
		paint = p_paint
		shape = p_shape


class WallNode:
	var mat: String
	## The -x/-z face, then the +x/+z face. Hex string or null.
	var paint0: Variant
	var paint1: Variant

	func _init(p_mat: String, p_paint0: Variant = null, p_paint1: Variant = null) -> void:
		mat = p_mat
		paint0 = p_paint0
		paint1 = p_paint1


class PieceNode:
	var def_id: String
	var mat: String
	var pos: Vector3
	var yaw: float
	## Extra pitch and roll in 15-degree steps.
	var pitch_steps: int
	var roll_steps: int
	## In piece space, metres. The catalog's, unless it was stretched (see Stretch).
	var size: Vector3
	## Piece space to world: roll, then pitch, then yaw.
	var at: Transform3D
	var box: AABB
	## Stretched or part of a round wall, and at an angle: too little of its box is solid to go by that.
	var slanted := false
	var brace := Braces.NONE
	var paint: Variant  # hex or null

	func _init(p_def_id: String, p_mat: String, p_pos: Vector3, p_yaw := 0.0, p_pitch := 0, p_roll := 0,
			p_size := Vector3.ZERO, p_paint: Variant = null) -> void:
		paint = p_paint
		def_id = p_def_id
		mat = p_mat
		pos = p_pos
		yaw = p_yaw
		pitch_steps = p_pitch
		roll_steps = p_roll
		var d := Catalog.pieces[def_id]
		size = p_size if p_size != Vector3.ZERO else d.size
		var turn := Vector3(d.pitch + pitch_steps * STEP_RAD, yaw, roll_steps * STEP_RAD)
		at = Transform3D(Basis.from_euler(turn, EULER_ORDER_YXZ), pos)
		box = at * AABB(-size / 2, size)
		brace = Braces.kind_of(d)
		slanted = (stretched() or brace != Braces.NONE or "round" in d.tags) and box.get_volume() > size.x * size.y * size.z * 1.05

	func moved(by: Vector3) -> PieceNode:
		return PieceNode.new(def_id, mat, pos + by, yaw, pitch_steps, roll_steps, size, paint)

	func corners() -> Array:
		var h := size / 2
		return range(8).map(func(i: int) -> Vector3:
			return at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))

	## Does it come within a gap of a box, or of another piece?
	func meets(other_at: Transform3D, other_size: Vector3, gap: float) -> bool:
		return SupportGraph.boxes_meet(at, size, other_at, other_size, gap)

	func stretched() -> bool:
		return size != Catalog.pieces[def_id].size


static func boxes_meet(at: Transform3D, size: Vector3, other_at: Transform3D, other_size: Vector3, gap: float) -> bool:
	var a := size / 2 + Vector3.ONE * gap
	var b := other_size / 2
	var between := other_at.origin - at.origin
	var tries: Array[Vector3] = []
	for i in 3:
		tries.append(at.basis[i])
		tries.append(other_at.basis[i])
		for j in 3:
			tries.append(at.basis[i].cross(other_at.basis[j]))
	for n in tries:  # boxes are apart when they are along one of these
		var reach := 0.0
		for i in 3:
			reach += a[i] * absf(n.dot(at.basis[i])) + b[i] * absf(n.dot(other_at.basis[i]))
		if n.length_squared() > 1e-6 and absf(n.dot(between)) >= reach:
			return false
	return true


# By material index, the order of Catalog.MATERIAL_ORDER. Drops are the support
# lost in one step up or sideways.
static var mat_index: Dictionary[String, int] = {}
static var _max := PackedFloat64Array()
static var _min := PackedFloat64Array()
static var _drop_v := PackedFloat64Array()
static var _drop_h := PackedFloat64Array()


static func _static_init() -> void:
	for id in Catalog.MATERIAL_ORDER:
		var m := Catalog.materials[id]
		mat_index[id] = _max.size()
		_max.append(m.max_support)
		_min.append(m.min_support)
		_drop_v.append(m.v_loss * m.max_support)
		_drop_h.append(m.h_loss * m.max_support)


var thin := Catalog.DEFAULT_THIN
var terrain := Terrain.new()
var cells: Dictionary[int, CellNode] = {}
var walls: Dictionary[int, WallNode] = {}
var pieces: Dictionary[int, PieceNode] = {}  ## by piece id
## Material index of every node, by node key.
var mats: Dictionary[int, int] = {}
## Cells and walls per material index, for the price.
var mat_count := PackedInt64Array()
## Support by node key. A node that isn't here has none.
var support: Dictionary[int, float] = {}
## Node keys per render chunk, and the chunks that need a new mesh. The renderer
## clears dirty_chunks.
var chunks: Dictionary[int, Dictionary] = {}
var dirty_chunks: Dictionary[int, bool] = {}
## Goes up with every node change.
var version := 0
var next_piece_id := 1

var _changed: Dictionary[int, bool] = {}  # since support was last worked out
var _weak: Dictionary[int, bool] = {}  # nodes with less support than they need
var _buckets: Array[PackedInt64Array] = []  # queue by whole support; each step loses 3 or more

# Piece contacts, worked out when first needed.
var _unindexed: Dictionary[int, bool] = {}
var _grid_of: Dictionary[int, PackedInt64Array] = {}  # piece key: cell and wall places it touches
var _pieces_at: Dictionary[int, Array] = {}  # cell or wall place: piece keys touching it
var _pieces_by: Dictionary[int, Array] = {}  # piece key: piece keys touching it


func _init() -> void:
	mat_count.resize(_max.size())
	_buckets.resize(1501)  # iron holds the most
	_low = _buckets.size()


# ---------- nodes ----------
func has(k: int) -> bool:
	return mats.has(k)


func node_of(k: int) -> RefCounted:
	return pieces.get(k - NodeKey.PIECE) if k >= NodeKey.PIECE else walls.get(k) if k < 0 else cells.get(k)


func all_nodes() -> Array[int]:
	return mats.keys()


## Put a node in, or take it out with null: no support, no undo.
func raw_set(k: int, v: RefCounted) -> void:
	version += 1
	var before: int = mats.get(k, -1)
	var piece := k >= NodeKey.PIECE
	var chunk := 0
	if piece:
		var id := k - NodeKey.PIECE
		if before >= 0:
			_leave_chunk(chunk_at(pieces[id].pos), k)
			_unindex(k)
		if v == null:
			pieces.erase(id)
			_unindexed.erase(k)
		else:
			pieces[id] = v
			_unindexed[k] = true
			next_piece_id = maxi(next_piece_id, id + 1)
			chunk = chunk_at(v.pos)
	else:
		if k < 0:
			if v == null:
				walls.erase(k)
			else:
				walls[k] = v
		elif v == null:
			cells.erase(k)
		else:
			cells[k] = v
		chunk = _touch_chunks(k)
		if before >= 0:
			mat_count[before] -= 1
			if v == null:
				_leave_chunk(chunk, k)
	if v == null:
		if before < 0:
			return
		mats.erase(k)
	else:
		var after: int = mat_index[v.mat]
		if before < 0 or piece:
			if not chunks.has(chunk):
				chunks[chunk] = {}
			chunks[chunk][k] = true
			dirty_chunks[chunk] = true
		if not piece:
			mat_count[after] += 1
			if before == after:
				return  # only the paint changed
		mats[k] = after
	_changed[k] = true


func clear_nodes() -> void:
	for all: Dictionary in [cells, walls, pieces, mats, support, _changed, _weak, _unindexed, _grid_of,
			_pieces_at, _pieces_by]:
		all.clear()
	mat_count.fill(0)
	for c in chunks:
		dirty_chunks[c] = true
	chunks.clear()
	next_piece_id = 1
	version += 1


# ---------- render chunks: 32 m squares ----------
const CHUNK_CELLS := 64


static func chunk_of(k: int) -> int:
	var b := (-k - 1) >> 1 if k < 0 else k
	return (b >> 26) << 5 | (b >> 15) & 31


static func chunk_at(p: Vector3) -> int:
	return chunk_of(NodeKey.cell(floori(p.x / Catalog.CELL), 0, floori(p.z / Catalog.CELL)))


## A block on a chunk's edge also hides or shows faces of the next chunk.
func _touch_chunks(k: int) -> int:
	var b := (-k - 1) >> 1 if k < 0 else k
	var c := (b >> 26) << 5 | (b >> 15) & 31
	dirty_chunks[c] = true
	var x := (b >> 20) & 63
	var z := (b >> 9) & 63
	if x == 0:
		dirty_chunks[c - 32] = true
	elif x == 63:
		dirty_chunks[c + 32] = true
	if z == 0:
		dirty_chunks[c - 1] = true
	elif z == 63:
		dirty_chunks[c + 1] = true
	return c


func _leave_chunk(chunk: int, k: int) -> void:
	dirty_chunks[chunk] = true
	chunks[chunk].erase(k)
	if chunks[chunk].is_empty():
		chunks.erase(chunk)


# ---------- geometry ----------
func box_of(k: int) -> AABB:
	const C := Catalog.CELL
	if k >= NodeKey.PIECE:
		return pieces[k - NodeKey.PIECE].box
	if k >= 0:
		return AABB(Vector3(NodeKey.cell_of(k)) * C, Vector3(C, C, C))
	var w := NodeKey.wall_of(k)
	if w.w == 0:
		return AABB(Vector3(w.x * C, w.y * C, w.z * C - thin / 2), Vector3(C, C, thin))
	return AABB(Vector3(w.x * C - thin / 2, w.y * C, w.z * C), Vector3(thin, C, C))


func piece_aabb(p: PieceNode) -> AABB:
	return p.box


func centre(k: int) -> Vector3:
	return pieces[k - NodeKey.PIECE].pos if k >= NodeKey.PIECE else box_of(k).get_center()


## Does this cell, wall or piece stand on the ground?
func grounded(k: int) -> bool:
	if k >= NodeKey.PIECE:
		return piece_grounded(pieces[k - NodeKey.PIECE])
	if terrain.is_level():
		return ((-k - 1) >> 1 if k < 0 else k) & 511 <= 128
	var box := box_of(k)
	return box.position.y <= terrain.highest_under(box) + 0.05


func piece_grounded(p: PieceNode) -> bool:
	if terrain.is_level():
		return p.box.position.y <= 0.05
	return p.corners().any(func(c: Vector3) -> bool: return c.y <= terrain.height_at(c.x, c.z) + 0.05)


## Cell and wall places a box touches, built or not.
func places_touching(box: AABB) -> PackedInt64Array:
	const C := Catalog.CELL
	var near := box.grow(PAD)
	var lo := Vector3i(((box.position - Vector3(0.1, 0.1, 0.1)) / C).floor())
	var hi := Vector3i(((box.end + Vector3(0.1, 0.1, 0.1)) / C).floor())
	var found := PackedInt64Array()
	var h := thin / 2
	for x in range(lo.x, hi.x + 1):
		var in_x := near.position.x < (x + 1) * C and near.end.x > x * C
		var on_x := near.position.x < x * C + h and near.end.x > x * C - h
		for z in range(lo.z, hi.z + 1):
			var in_z := near.position.z < (z + 1) * C and near.end.z > z * C
			var on_z := near.position.z < z * C + h and near.end.z > z * C - h
			for y in range(lo.y, hi.y + 1):
				if near.position.y >= (y + 1) * C or near.end.y <= y * C:
					continue
				var k := NodeKey.cell(x, y, z)
				if in_x and in_z:
					found.append(k)
				if in_x and on_z:
					found.append(-2 * k - 1)
				if on_x and in_z:
					found.append(-2 * k - 2)
	return found


## Is any block, wall or piece against this box?
func touches_anything(box: AABB) -> bool:
	for k in places_touching(box):
		if mats.has(k):
			return true
	var near := box.grow(PAD)
	for id in pieces:
		var p := pieces[id]
		if near.intersects(p.box) and (not p.slanted or p.meets(Transform3D(Basis.IDENTITY, box.get_center()), box.size, PAD)):
			return true
	return false


## Straight down from a point to the top of what is under it.
func fall(from: Vector3, reach: float) -> float:
	var floor_y := ground_at(from.x, from.z)
	var column := AABB(from - Vector3(0, reach, 0), Vector3(0, reach, 0))
	for k in places_touching(column):
		if mats.has(k):
			floor_y = _top_under(box_of(k), from, floor_y)
	for id in pieces:
		floor_y = _top_under(pieces[id].box, from, floor_y)
	return clampf(from.y - floor_y, 0, reach)


static func _top_under(box: AABB, from: Vector3, floor_y: float) -> float:
	var over := from.x >= box.position.x and from.x <= box.end.x and from.z >= box.position.z and from.z <= box.end.z
	return maxf(floor_y, box.end.y) if over and box.end.y <= from.y + 0.001 else floor_y


func _index_pieces() -> void:
	for k in _unindexed:
		var p := pieces[k - NodeKey.PIECE]
		var box := p.box
		var places := places_touching(box)
		if p.slanted:
			places = PackedInt64Array(Array(places).filter(func(g: int) -> bool:
				var of := box_of(g)
				return p.meets(Transform3D(Basis.IDENTITY, of.get_center()), of.size, PAD)))
		if p.brace == Braces.ARCH:
			places = PackedInt64Array(Array(places).filter(func(g: int) -> bool: return Braces.arch_meets(p, box_of(g), PAD)))
		_grid_of[k] = places
		for g in places:
			if _pieces_at.has(g):
				_pieces_at[g].append(k)
			else:
				_pieces_at[g] = [k]
		var near := box.grow(PAD)
		var touching := []
		for other in _pieces_by:
			var q := pieces[other - NodeKey.PIECE]
			if near.intersects(q.box) and (not (p.slanted or q.slanted) or p.meets(q.at, q.size, PAD)):
				touching.append(other)
				_pieces_by[other].append(k)
		_pieces_by[k] = touching
	_unindexed.clear()


## Before a piece goes: whatever leaned on it has to be worked out again.
func _unindex(k: int) -> void:
	if not _pieces_by.has(k):
		return
	for n in _contacts(k):
		_changed[n] = true
	for g in _grid_of[k]:
		_pieces_at[g].erase(k)
		if _pieces_at[g].is_empty():
			_pieces_at.erase(g)
	for other: int in _pieces_by[k]:
		_pieces_by[other].erase(k)
	_grid_of.erase(k)
	_pieces_by.erase(k)


## Nodes in touch where a piece is on either side.
func _contacts(k: int) -> Array:
	if k < NodeKey.PIECE:
		return _pieces_at.get(k, [])
	var found: Array = _pieces_by[k].duplicate()
	for g in _grid_of[k]:
		if mats.has(g):
			found.append(g)
	return found


## Places next to a cell or wall: the first eight sideways, the rest up or down.
static func beside(k: int) -> PackedInt64Array:
	const X := NodeKey.DX
	const Z := NodeKey.DZ
	if k >= 0:
		var w := -2 * k - 1  # the wall along x on its low side; -1 more is the one along z
		return [k + X, k - X, k + Z, k - Z, w, w - 2 * Z, w - 1, w - 1 - 2 * X,
				k + 1, k - 1, w - 2, w - 2 * Z - 2, w - 3, w - 3 - 2 * X,
				w + 2, w - 2 * Z + 2, w + 1, w + 1 - 2 * X]
	var b := (-k - 1) >> 1
	if k & 1:  # along x
		return [k + 2 * X, k - 2 * X, k - 1 + 2 * Z, k - 1, k - 1 - 2 * X + 2 * Z, k - 1 - 2 * X, b - Z, b,
				k + 2, k - 2, b - Z - 1, b - 1, b - Z + 1, b + 1]
	return [k + 2 * Z, k - 2 * Z, k + 1 + 2 * X, k + 1, k + 1 + 2 * X - 2 * Z, k + 1 - 2 * Z, b - X, b,
			k + 2, k - 2, b - X - 1, b - 1, b - X + 1, b + 1]


## Everything built that touches a node, or a place where one could go.
func neighbors(k: int) -> Array[int]:
	_index_pieces()
	var found: Array[int] = []
	if k < NodeKey.PIECE:
		for n in beside(k):
			if mats.has(n):
				found.append(n)
	for n: int in _contacts(k):
		found.append(n)
	return found


## Is this place on the ground or next to something built?
func has_footing(k: int) -> bool:
	return grounded(k) or not neighbors(k).is_empty()


# ---------- support ----------
## 0 = about to fall, 1 = on the ground.
func ratio(k: int) -> float:
	if not mats.has(k):
		return 0.0
	if grounded(k):
		return 1.0
	var m := mats[k]
	return clampf((support.get(k, 0.0) - _min[m]) / (_max[m] - _min[m]), 0, 1)


## Support left after a contact with a piece: lost by the direction and distance of the
## centres.
func _across(from: int, to: int, m: int, s: float) -> float:
	var giving: PieceNode = pieces[from - NodeKey.PIECE] if from >= NodeKey.PIECE else null
	var taking: PieceNode = pieces[to - NodeKey.PIECE] if to >= NodeKey.PIECE else null
	if giving != null and giving.brace != Braces.NONE or taking != null and taking.brace != Braces.NONE:
		if giving != null:
			s -= Braces.loss_out(giving, _drop_h[mats[from]])
		var lost := Braces.loss_in(taking, box_of(from), _drop_v[m], _drop_h[m]) if taking != null and taking.brace != Braces.NONE else _drop_v[m]
		return minf(s, _max[m]) - lost
	var d := centre(to) - centre(from)
	var l := d.length()
	if l == 0:
		return minf(s, _max[m]) - _drop_h[m]
	var steep := absf(d.y) / l
	var steps := maxf(1, l / Catalog.CELL)
	if from >= NodeKey.PIECE and pieces[from - NodeKey.PIECE].stretched():
		# The way through a stretched piece costs its own loss, or a long post would hold
		# less than two short ones.
		var of := mats[from]
		var box := box_of(from)
		var inside := steps * centre(from).distance_to(centre(to).clamp(box.position, box.end)) / l
		s -= (_drop_h[of] + (_drop_v[of] - _drop_h[of]) * steep) * inside
		steps -= inside
	return minf(s, _max[m]) - (_drop_h[m] + (_drop_v[m] - _drop_h[m]) * steep) * steps


## Work out all support from scratch: after a load, or when the ground moved.
func recompute() -> void:
	_index_pieces()
	support.clear()
	_changed.clear()
	_weak.clear()
	for k in mats:
		if grounded(k):
			_raise(k, _max[mats[k]])
	_spread([])
	for k in mats:
		if support.get(k, -1.0) < _min[mats[k]]:
			_weak[k] = true


## The ground moved inside an area: the nodes in it that reach down that far may have
## gained or lost their footing.
func ground_moved(area: AABB) -> void:
	for k in mats:
		if box_of(k).intersects(area):
			_changed[k] = true


## Bring support up to date with the nodes that changed.
func update_support() -> void:
	if _changed.is_empty():
		return
	_index_pieces()
	# Everything whose support may have come through a changed node.
	var todo: Array = _changed.keys()
	var i := 0
	while i < todo.size():
		var k: int = todo[i]
		i += 1
		var s: float = support.get(k, -1.0)
		if s < 0 or (k >= NodeKey.PIECE and not _pieces_by.has(k)):  # a gone piece's contacts are in the list
			continue
		if k < NodeKey.PIECE:
			var near := beside(k)
			for j in near.size():
				var n := near[j]
				if not support.has(n) or _changed.has(n) or not mats.has(n):
					continue
				var m := mats[n]
				if support[n] <= minf(s, _max[m]) - (_drop_h[m] if j < 8 else _drop_v[m]) + 1e-6:
					_changed[n] = true
					todo.append(n)
			if not _pieces_at.has(k):
				continue
		for n: int in _contacts(k):
			if not support.has(n) or _changed.has(n):
				continue
			var m := mats[n]
			if support[n] <= _across(k, n, m, s) + 1e-6:
				_changed[n] = true
				todo.append(n)
	# Start those again from the ground and from what still stands around them.
	for k: int in todo:
		support.erase(k)
	for k: int in todo:
		if mats.has(k):
			var m := mats[k]
			var best := _max[m] if grounded(k) else _best_beside(k, m)
			if best >= 0:
				_raise(k, best)
	_changed.clear()
	_spread(todo)
	for k: int in todo:
		if mats.has(k) and support.get(k, -1.0) < _min[mats[k]]:
			_weak[k] = true
		else:
			_weak.erase(k)


func _best_beside(k: int, m: int) -> float:
	var best := -1.0
	var most := _max[m]
	if k < NodeKey.PIECE:
		var near := beside(k)
		for j in near.size():
			var s: float = support.get(near[j], -1.0)
			if s >= 0:
				best = maxf(best, minf(s, most) - (_drop_h[m] if j < 8 else _drop_v[m]))
		if not _pieces_at.has(k):
			return best
	for n: int in _contacts(k):
		var s: float = support.get(n, -1.0)
		if s >= 0:
			best = maxf(best, _across(n, k, m, s))
	return best


var _high := -1
var _low := 0


func _raise(k: int, s: float) -> void:
	support[k] = s
	var b := int(s)
	_buckets[b].append(k)
	_high = maxi(_high, b)
	_low = mini(_low, b)


## Let support flow out from the raised nodes, strongest first. A step loses 3 or
## more, so nodes in one bucket can't raise each other and their order is free.
## Nodes it raises are added to the list.
func _spread(raised: Array) -> void:
	while _high >= _low:
		var level := _high
		_high -= 1
		var bucket := _buckets[level]
		if bucket.is_empty():
			continue
		_buckets[level] = PackedInt64Array()
		for k in bucket:
			var s := support[k]
			if int(s) != level:
				continue  # raised again since, and handled there
			if k < NodeKey.PIECE:
				var near := beside(k)
				for j in near.size():
					var n := near[j]
					if not mats.has(n):
						continue
					var m := mats[n]
					var v := minf(s, _max[m]) - (_drop_h[m] if j < 8 else _drop_v[m])
					if v >= 0 and v > support.get(n, -1.0):
						raised.append(n)
						support[n] = v
						_buckets[int(v)].append(n)
						_high = maxi(_high, int(v))
						_low = mini(_low, int(v))
				if not _pieces_at.has(k):
					continue
			for n: int in _contacts(k):
				var m := mats[n]
				var v := _across(k, n, m, s)
				if v >= 0 and v > support.get(n, -1.0):
					raised.append(n)
					_raise(n, v)
	_high = -1
	_low = _buckets.size()


# ---------- selecting ----------
## Everything connected to a node: the building it belongs to.
func structure_at(start: int) -> Dictionary[int, bool]:
	var seen: Dictionary[int, bool] = {}
	if not mats.has(start):
		return seen
	seen[start] = true
	var todo := [start]
	while not todo.is_empty():
		for n in neighbors(todo.pop_back()):
			if not seen.has(n):
				seen[n] = true
				todo.append(n)
	return seen


## Nodes inside a grid rectangle, walls on its edge included.
func nodes_in_rect(x0: int, z0: int, x1: int, z1: int) -> Dictionary[int, bool]:
	const C := Catalog.CELL
	var rect := Rect2(Vector2(x0, z0) * C, Vector2(x1 - x0, z1 - z0) * C).abs().grow(0.01)
	var found: Dictionary[int, bool] = {}
	for k in mats:
		var p := centre(k)
		if rect.has_point(Vector2(p.x, p.z)):
			found[k] = true
	return found


func ground_at(x: float, z: float) -> float:
	return terrain.height_at(x, z)
