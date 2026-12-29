class_name Weathering
extends RefCounted
## Decay and overgrowth, painted with brushes. Changes how surfaces look, never
## their shape: no mesh, collider or support is touched.
##
## Levels (0-255 each) are kept per 0.5 m cell of AIR beside a surface, not per
## block. The two sides of a thin wall face different cells, so ageing a dungeon
## room leaves the room next door clean, and greedy-merged faces stay merged.
## The building shader reads the levels half a cell out from each surface.

enum Channel { DECAY, GROWTH }

const CELL := 0.5
const RADII := { "small": 0.6, "medium": 1.25, "large": 2.5 }

# One cell along x or z, as NodeKey packs keys.
const _DX := 2048 * 512
const _DZ := 512
const _LEVELS := 17 # saved levels are 0-15, times this

## key -> decay | growth << 8. Cells with neither are absent.
var levels: Dictionary[int, int] = {}
## Goes up with every change; a viewer compares it to know when to redraw.
var version := 0
## Keys changed since the viewer last took them.
var dirty: Dictionary[int, bool] = {}

var _stroke: Dictionary[int, int] = {} # key -> level before the open stroke
var _stroking := false
var _reach_sig: Array = []
var _reach_keys := PackedInt64Array()
var _reach_falloff := PackedFloat32Array()


static func key_at(p: Vector3) -> int:
	return NodeKey.cell(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


func is_empty() -> bool:
	return levels.is_empty()


## Levels at a point, 0-1: x decay, y growth.
func level_at(p: Vector3) -> Vector2:
	var v: int = levels.get(key_at(p), 0)
	return Vector2(v & 255, v >> 8) / 255.0


# ---------- brush ----------

## One brush dab where the pointer meets a surface. `amount` is -1 to 1; below 0
## it cleans. `cells` and `walls` are BuildWorld's, keyed the same way. Dabs
## collect until end_stroke, so a drag is one undo step.
func dab(channel: Channel, hit: Vector3, normal: Vector3, radius: float,
		amount: float, cells: Dictionary, walls: Dictionary) -> bool:
	if not _stroking:
		_stroking = true
		_stroke = {}
		_reach_sig = []
	_find_reach(hit, normal, radius, cells, walls)
	var shift := 8 if channel == Channel.GROWTH else 0
	var changed := false
	for i in _reach_keys.size():
		var k := _reach_keys[i]
		var old: int = levels.get(k, 0)
		var was := (old >> shift) & 255
		var now := clampi(was + roundi(amount * _reach_falloff[i] * 255.0), 0, 255)
		if now == was:
			continue
		if not _stroke.has(k):
			_stroke[k] = old
		_put(k, old & ~(255 << shift) | now << shift)
		changed = true
	if changed:
		version += 1
	return changed


## Close the stroke. Returns { key: [before, after] } for the undo record,
## empty when nothing changed.
func end_stroke() -> Dictionary:
	var edits := {}
	if not _stroking:
		return edits
	_stroking = false
	for k in _stroke:
		var v: int = levels.get(k, 0)
		# Round to what the save holds, so loading gives back the same picture.
		var rounded := _round(v & 255) | _round(v >> 8) << 8
		if rounded != v:
			_put(k, rounded)
		if rounded != _stroke[k]:
			edits[k] = [_stroke[k], rounded]
	_stroke = {}
	version += 1
	return edits


func in_stroke() -> bool:
	return _stroking


func apply(edits: Dictionary, forward: bool) -> void:
	if edits.is_empty():
		return
	for k: int in edits:
		_put(k, edits[k][1 if forward else 0])
	version += 1


## Lay another set of levels over this one, its keys shifted. Returns edits as
## end_stroke does.
func stamp(from: Weathering, shift: int) -> Dictionary:
	var edits := {}
	for k in from.levels:
		var old: int = levels.get(k + shift, 0)
		if old != from.levels[k]:
			edits[k + shift] = [old, from.levels[k]]
	apply(edits, true)
	return edits


static func _round(v: int) -> int:
	return roundi(v / float(_LEVELS)) * _LEVELS


func _put(k: int, v: int) -> void:
	if v == 0:
		levels.erase(k)
	else:
		levels[k] = v
	dirty[k] = true


## Cells the brush gets to from the hit without passing through a block or a
## wall. Blocks and the far side of walls are never walked through; a block's
## own cell is written so that levels don't fade out along inside corners.
func _find_reach(hit: Vector3, normal: Vector3, radius: float,
		cells: Dictionary, walls: Dictionary) -> void:
	var start := key_at(hit + normal * (CELL * 0.5))
	# Holding the brush still must not search again every frame.
	var at := hit.snappedf(maxf(0.05, radius * 0.1))
	var sig := [start, at, radius]
	if sig == _reach_sig:
		return
	_reach_sig = sig
	_reach_keys.clear()
	_reach_falloff.clear()
	var seen := { start: true }
	var queue := PackedInt64Array([start])
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var centre := (Vector3(NodeKey.cell_of(k)) + Vector3.ONE * 0.5) * CELL
		var d := maxf(0.0, centre.distance_to(at) - CELL * 0.5)
		if d >= radius and k != start:
			continue
		_reach_keys.append(k)
		_reach_falloff.append(maxf(0.15, 1.0 - smoothstep(radius * 0.35, radius, d)))
		if k != start and cells.has(k):
			continue
		# A wall on the low x or z side of cell k has key -(k * 2 + axis + 1).
		_step(k + _DX, -((k + _DX) * 2 + 2), walls, seen, queue)
		_step(k - _DX, -(k * 2 + 2), walls, seen, queue)
		_step(k + _DZ, -((k + _DZ) * 2 + 1), walls, seen, queue)
		_step(k - _DZ, -(k * 2 + 1), walls, seen, queue)
		_step(k + 1, 0, walls, seen, queue)
		_step(k - 1, 0, walls, seen, queue)


static func _step(to: int, wall: int, walls: Dictionary, seen: Dictionary,
		queue: PackedInt64Array) -> void:
	if seen.has(to) or (wall != 0 and walls.has(wall)):
		return
	seen[to] = true
	queue.append(to)


# ---------- save ----------

## Rows of cells next to each other along x: [x, y, z, "dgdg..."], one hex digit
## of decay and one of growth per cell.
func to_json() -> Array:
	var keys := levels.keys()
	var cells: Array[Vector3i] = []
	for k: int in keys:
		cells.append(NodeKey.cell_of(k))
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.y != b.y: return a.y < b.y
		if a.z != b.z: return a.z < b.z
		return a.x < b.x)
	var rows := []
	var next := Vector3i.MAX
	for c in cells:
		if c != next:
			rows.append([c.x, c.y, c.z, ""])
		var v := levels[NodeKey.cell(c.x, c.y, c.z)]
		rows[-1][3] += "%x%x" % [roundi((v & 255) / float(_LEVELS)), roundi((v >> 8) / float(_LEVELS))]
		next = c + Vector3i(1, 0, 0)
	return rows


## Replaces everything. Rows it can't read are skipped.
func load_json(data: Variant) -> void:
	for k in levels:
		dirty[k] = true
	levels.clear()
	_stroking = false
	_stroke = {}
	version += 1
	if data is not Array:
		return
	for row: Variant in data:
		if row is not Array or row.size() < 4 or row[3] is not String:
			continue
		var text: String = row[3]
		if not text.is_valid_hex_number():
			continue
		for i in text.length() / 2:
			var d := text.substr(i * 2, 1).hex_to_int() * _LEVELS
			var g := text.substr(i * 2 + 1, 1).hex_to_int() * _LEVELS
			_put(NodeKey.cell(int(row[0]) + i, int(row[1]), int(row[2])), d | g << 8)
