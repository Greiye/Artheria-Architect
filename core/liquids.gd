class_name Liquids
extends RefCounted
## Still liquid blocks: a sparse grid of 0.5 m cells, each holding one skin.
## Liquids are not nodes: they carry nothing, need no support and never flow.
## Cell keys are packed the same way as solid cells (x, z, then y).
##
## What a liquid may not enter is asked through a Callable
## `passes(key: int, dir: int) -> bool`, true when nothing solid stands between
## the cell and its neighbour on that side (and the neighbour itself is free).

const CELL := 0.5
## An open surface sits this high in its cell, so a full basin still has a rim.
const SURFACE := 0.42
const CHUNK_BITS := 6 # 64 cells = 32 m, as the building's chunks
const NONE := -1

## Largest pool one fill makes (1,024 cubic metres). More counts as a leak.
const FILL_LIMIT := 8192
## Deeper water than this (in cells) stops walkers.
const WADE_CELLS := 2

const OFF := 1024
const SPAN := 2048
const YS := 512
const YOFF := 128
const STEP_X := SPAN * YS
const STEP_Z := YS
const STEP_Y := 1

## Directions, in this order everywhere: +x -x +z -z +y -y.
const STEPS: Array[int] = [STEP_X, -STEP_X, STEP_Z, -STEP_Z, STEP_Y, -STEP_Y]
const UP := 4
const DOWN := 5

## Adding a skin is one row here. `harm` and `damage` (health a second) go into
## exports for the games to use; `slow` is the walking speed inside it.
const SKINS: Array[Dictionary] = [
	{id = "water", name = "Water", harm = "", damage = 0.0, slow = 0.55, light = 0.0,
		color = Color("2f86b8"), deep = Color("123f66"), alpha = 0.72},
	{id = "lava", name = "Lava", harm = "fire", damage = 40.0, slow = 0.3, light = 1.0,
		color = Color("ff7a1c"), deep = Color("3a1510"), alpha = 1.0},
	{id = "acid", name = "Acid", harm = "acid", damage = 15.0, slow = 0.5, light = 0.25,
		color = Color("7fbf2a"), deep = Color("1f4a12"), alpha = 0.85},
]

## key -> skin index. Read freely; change only through the methods below.
var cells: Dictionary[int, int] = {}
## Chunks whose mesh is out of date. The renderer empties it.
var dirty: Dictionary[Vector2i, bool] = {}
var version := 0

var _chunks: Dictionary[Vector2i, Dictionary] = {} # chunk -> { key: true }
var _foreign: Array = [] # saved rows with a skin this version doesn't know


static func key(x: int, y: int, z: int) -> int:
	return ((x + OFF) * SPAN + (z + OFF)) * YS + (y + YOFF)


static func cell_of(k: int) -> Vector3i:
	@warning_ignore("integer_division")
	return Vector3i(k / STEP_X - OFF, k % YS - YOFF, (k / YS) % SPAN - OFF)


static func in_range(c: Vector3i) -> bool:
	# One cell clear of the edge, so a neighbour's key never wraps round.
	return c.x > -OFF and c.x < OFF - 1 and c.z > -OFF and c.z < OFF - 1 \
		and c.y > -YOFF and c.y < YS - YOFF - 1


static func chunk_of(k: int) -> Vector2i:
	var c := cell_of(k)
	return Vector2i(c.x >> CHUNK_BITS, c.z >> CHUNK_BITS)


static func skin_index(id: String) -> int:
	for i in SKINS.size():
		if SKINS[i].id == id:
			return i
	return NONE


func is_empty() -> bool:
	return cells.is_empty()


func chunk_keys(chunk: Vector2i) -> Array:
	return _chunks[chunk].keys() if _chunks.has(chunk) else []


func chunks() -> Array[Vector2i]:
	return _chunks.keys()


# ---------- edits ----------
## Set cells to a skin (NONE removes) and record each change in `edits` as
## key -> Vector2i(before, after). Several calls may share one record.
func edit(keys: Array, skin: int, edits: Dictionary) -> bool:
	var changed := false
	for k: int in keys:
		var before: int = cells.get(k, NONE)
		if before == skin or (skin != NONE and not in_range(cell_of(k))):
			continue
		edits[k] = Vector2i(edits[k].x if edits.has(k) else before, skin)
		_put(k, skin)
		changed = true
	if changed:
		version += 1
	return changed


## Replay a record: forward for redo, backward for undo.
func apply(edits: Dictionary, forward: bool) -> void:
	for k: int in edits:
		_put(k, edits[k].y if forward else edits[k].x)
	version += 1


func _put(k: int, skin: int) -> void:
	var chunk := chunk_of(k)
	if skin == NONE:
		cells.erase(k)
		if _chunks.has(chunk):
			_chunks[chunk].erase(k)
			if _chunks[chunk].is_empty():
				_chunks.erase(chunk)
	else:
		cells[k] = skin
		if not _chunks.has(chunk):
			_chunks[chunk] = {}
		_chunks[chunk][k] = true
	mark_dirty(k)


## A solid block next to a liquid changes which faces show, so call this for
## solid edits too.
func mark_dirty(k: int) -> void:
	var c := cell_of(k)
	dirty[Vector2i(c.x >> CHUNK_BITS, c.z >> CHUNK_BITS)] = true
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		dirty[Vector2i((c.x + d.x) >> CHUNK_BITS, (c.z + d.y) >> CHUNK_BITS)] = true


# ---------- filling and picking ----------
## Every cell a liquid poured into `start` would settle in: sideways and down,
## and up again only as far as the starting level. Empty when it would run out.
func fill_keys(start: Vector3i, passes: Callable) -> Array[int]:
	var out: Array[int] = []
	if not in_range(start):
		return out
	var level := start.y + YOFF
	var first := key(start.x, start.y, start.z)
	var seen: Dictionary[int, bool] = {first: true}
	out.append(first)
	var at := 0
	while at < out.size():
		var k := out[at]
		at += 1
		var y := k % YS
		for dir in 6:
			if dir == UP and y >= level:
				continue
			var n := k + STEPS[dir]
			if seen.has(n) or not passes.call(k, dir):
				continue
			if out.size() >= FILL_LIMIT or y <= 1:
				return [] as Array[int]
			seen[n] = true
			out.append(n)
	return out


## All cells of one skin joined to this one, for reskinning or draining a pool.
func pool(from: int) -> Array[int]:
	var out: Array[int] = []
	var skin: int = cells.get(from, NONE)
	if skin == NONE:
		return out
	var seen: Dictionary[int, bool] = {from: true}
	out.append(from)
	var at := 0
	while at < out.size():
		var k := out[at]
		at += 1
		for step in STEPS:
			var n := k + step
			if not seen.has(n) and cells.get(n, NONE) == skin:
				seen[n] = true
				out.append(n)
	return out


## First liquid cell along a ray, as {key, t}, or an empty Dictionary.
func raycast(origin: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	if cells.is_empty():
		return {}
	var o := origin / CELL
	var d := dir / CELL
	var c := Vector3i(o.floor())
	var step := Vector3i(signi(int(signf(d.x))), signi(int(signf(d.y))), signi(int(signf(d.z))))
	var next := Vector3(INF, INF, INF)
	var delta := Vector3(INF, INF, INF)
	for i in 3:
		if step[i] != 0:
			delta[i] = absf(1.0 / d[i])
			next[i] = (c[i] + (1 if step[i] > 0 else 0) - o[i]) / d[i]
	var t := 0.0
	while t <= max_t:
		if in_range(c):
			var k := key(c.x, c.y, c.z)
			if cells.has(k):
				var hit := _enter(k, c, o, d, t, minf(next.x, minf(next.y, next.z)))
				if hit <= max_t:
					return {key = k, t = hit}
		var axis := next.min_axis_index()
		t = next[axis]
		next[axis] += delta[axis]
		c[axis] += step[axis]
	return {}


# The air gap above an open surface isn't part of the liquid.
func _enter(k: int, c: Vector3i, o: Vector3, d: Vector3, t0: float, t1: float) -> float:
	if cells.has(k + STEP_Y):
		return t0
	var top := c.y + SURFACE / CELL
	if o.y + d.y * t0 <= top:
		return t0
	var t := (top - o.y) / d.y if d.y < 0.0 else INF
	return t if t <= t1 else INF


## What a body standing at `feet` is in: {skin, depth} with depth in metres,
## or an empty Dictionary. Harmful skins win over harmless ones.
func touching(feet: Vector3, height: float) -> Dictionary:
	if cells.is_empty():
		return {}
	var x := floori(feet.x / CELL)
	var z := floori(feet.z / CELL)
	var best := NONE
	var depth := 0.0
	for y in range(floori(feet.y / CELL), floori((feet.y + height) / CELL) + 1):
		var c := Vector3i(x, y, z)
		if not in_range(c):
			continue
		var k := key(x, y, z)
		if not cells.has(k):
			continue
		var top := y * CELL + (CELL if cells.has(k + STEP_Y) else SURFACE)
		if top <= feet.y:
			continue
		depth = maxf(depth, minf(top - feet.y, height))
		if best == NONE or SKINS[cells[k]].damage > SKINS[best].damage:
			best = cells[k]
	return {} if best == NONE else {skin = best, depth = depth}


# ---------- boxes: saves, exports, pathfinding ----------
## The same cells as few boxes: Array of {skin, at: Vector3i, size: Vector3i}.
static func boxes_of(some: Dictionary) -> Array[Dictionary]:
	var left := some.duplicate()
	var keys := some.keys()
	keys.sort()
	var out: Array[Dictionary] = []
	for k: int in keys:
		if not left.has(k):
			continue
		var skin: int = left[k]
		var sy := 1
		while left.get(k + sy * STEP_Y, NONE) == skin:
			sy += 1
		var sz := 1
		while _slab(left, k + sz * STEP_Z, skin, sy, 1):
			sz += 1
		var sx := 1
		while _slab(left, k + sx * STEP_X, skin, sy, sz):
			sx += 1
		for i in sx:
			for j in sz:
				for h in sy:
					left.erase(k + i * STEP_X + j * STEP_Z + h)
		out.append({skin = skin, at = cell_of(k), size = Vector3i(sx, sy, sz)})
	return out


static func _slab(left: Dictionary, k: int, skin: int, sy: int, sz: int) -> bool:
	for j in sz:
		for h in sy:
			if left.get(k + j * STEP_Z + h, NONE) != skin:
				return false
	return true


## Boxes no walker should enter: anything harmful, and water too deep to wade.
func no_walk_boxes() -> Array[AABB]:
	var some := {}
	for k in cells:
		if SKINS[cells[k]].harm != "" or _column(k) > WADE_CELLS:
			some[k] = 0
	var out: Array[AABB] = []
	for b in boxes_of(some):
		out.append(AABB(Vector3(b.at) * CELL, Vector3(b.size) * CELL))
	return out


func _column(k: int) -> int:
	var n := 1
	var up := k + STEP_Y
	while cells.has(up):
		n += 1
		up += STEP_Y
	var down := k - STEP_Y
	while cells.has(down):
		n += 1
		down -= STEP_Y
	return n


## Save rows: ["water", x, y, z, sx, sy, sz] in cells.
func to_json() -> Array:
	var out := []
	for b in boxes_of(cells):
		out.append([SKINS[b.skin].id, b.at.x, b.at.y, b.at.z, b.size.x, b.size.y, b.size.z])
	out.append_array(_foreign.duplicate(true))
	return out


## For building files: where the harm is, so a game needn't know the skins.
## [{kind, harm, damage, min: [x, y, z], max: [x, y, z]}] in metres.
func hazards() -> Array:
	var some := {}
	for k in cells:
		if SKINS[cells[k]].harm != "":
			some[k] = cells[k]
	var out := []
	for b in boxes_of(some):
		var s := SKINS[b.skin]
		var lo := Vector3(b.at) * CELL
		var hi := lo + Vector3(b.size) * CELL
		out.append({kind = s.id, harm = s.harm, damage = s.damage,
			min = [lo.x, lo.y, lo.z], max = [hi.x, hi.y, hi.z]})
	return out


## Reads save rows. Bad rows are skipped, unknown skins are kept for the next save.
static func from_json(rows: Variant) -> Liquids:
	var out := Liquids.new()
	if not rows is Array:
		return out
	var edits := {}
	var total := 0
	for row: Variant in rows:
		if not (row is Array and row.size() == 7 and row[0] is String):
			continue
		var n: Array[int] = []
		for i in range(1, 7):
			if row[i] is int or row[i] is float:
				n.append(int(row[i]))
		if n.size() != 6:
			continue
		var at := Vector3i(n[0], n[1], n[2])
		var size := Vector3i(n[3], n[4], n[5])
		if size.x < 1 or size.y < 1 or size.z < 1 or size.x > SPAN or size.y > YS or size.z > SPAN \
				or not in_range(at) or not in_range(at + size - Vector3i.ONE):
			continue
		total += size.x * size.y * size.z
		if total > 2_000_000: # a damaged file must not hang the editor
			break
		var skin := skin_index(row[0])
		if skin == NONE:
			out._foreign.append(row.duplicate())
			continue
		var keys: Array[int] = []
		for x in size.x:
			for z in size.z:
				for y in size.y:
					keys.append(key(at.x + x, at.y + y, at.z + z))
		out.edit(keys, skin, edits)
	return out
