# Finds the enclosed rooms of a building. The constructor copies what it needs, so
# find() can run on a worker thread while the building is edited. No Node types.
#
# A room is flooded on the half-metre grid at chest height (1.25 m above its floor), so
# low walls and stairs don't end it and full walls do. Doorways and windows are free at
# that height; the wall above them (the header) closes them, unless the opening reaches
# the floor and is wider than 2 m. A machine door or portcullis closes the gap it stands
# in whether it is open or shut. A flood that runs off the building is outdoors.
# Floods start only on covered floor and at furniture, and stop as soon as they get
# out, so roofs and yards cost next to nothing.
# What a room is called and worth is in room_types.gd.
class_name Rooms

const MIN_AREA := 2.0
const MIN_ROOFED := 0.9
const MAX_RUN := 4  # cells: a doorway is at most 2 m wide
const MAX_LINTEL_DEPTH := 2  # cells: deeper, and it is just a lower ceiling
const MAX_HEADER := 4.0
const CHEST := 1.25
const CHEST_LAYER := 2
const BLOCKED := -INF

const C := Catalog.CELL
# A column is a cell key with the height left out; same packing as BuildWorld.k().
const DZ := NodeKey.DZ
const DX := NodeKey.DX
const OFF := 1024
const Y_OFF := 128

enum Opening { NONE, DOOR, WINDOW }


class Room:
	var type := {}  ## a RoomTypes row, empty for a plain room
	var stars := 0
	var advice := ""
	var floor_y := 0.0
	var area := 0.0
	var cells: Array[Vector2i] = []  ## floor cells, half-metre grid, by x then z
	var space: Array[Vector2i] = []  ## every column inside, also over stairs and low blocks
	var ceilings := PackedFloat32Array()  ## underside of what is above each of space, or INF
	var stations: Array[int] = []  ## decor ids
	var name: String:
		get: return type.get("name", "Room")
	var bonus: float:
		get: return RoomTypes.BONUS[stars]

	## Middle of the floor cell nearest the centre: always inside, also in an L shape.
	func middle() -> Vector3:
		var sum := Vector2.ZERO
		for c in cells:
			sum += Vector2(c)
		var centre := sum / cells.size()
		var best := cells[0]
		for c in cells:
			if centre.distance_squared_to(c) < centre.distance_squared_to(best):
				best = c
		return Vector3((best.x + 0.5) * C, floor_y, (best.y + 0.5) * C)


var list: Array[Room] = []
## Furniture that would make a room, standing somewhere that isn't one: [name, reason].
var unhoused: Array[Array] = []

var _by_station := {}
var _cells: Dictionary
var _walls: Dictionary
var _pieces: Array[Dictionary] = []
var _decor: Array[Dictionary] = []
var _doors: Array[Dictionary] = []  # {pos, yaw, w, h}, open or shut
var _roofs: Array[RoofDef] = []
var _terrain: Terrain  # null = level ground
var _spans := {}  # column -> [[lo, hi, roofing]], pieces at column centres
var _edges := {}  # column * 2 + axis -> the same, pieces between column centres
var _x0 := 0
var _x1 := 0
var _z0 := 0
var _z1 := 0
var _top := 0  # highest cell layer

# The level being flooded.
var _level := 0
var _y := 0.0
var _chest := 0.0
var _ceil := {}  # column -> underside of what is overhead, INF, or BLOCKED
var _soft := {}  # columns where that is a piece or a smooth roof, not blocks
var _seen := {}  # column -> flood number


func room_of(decor_id: int) -> Room:
	return _by_station.get(decor_id)


# ---------- copying the building (main thread) ----------
func _init(world: BuildWorld) -> void:
	_cells = world.cells.duplicate()
	_walls = world.walls.duplicate()
	var pieces := world.pieces.values()
	var decor := world.decor
	for s: Structure in world.structures:  # as if at rest: a secret wall closes its room
		for k in s.nodes:
			if NodeKey.is_piece(k):
				pieces.append(s.nodes[k])
			elif k < 0:
				_walls[k] = s.nodes[k]
			else:
				_cells[k] = s.nodes[k]
		decor = decor + s.decor
	for p: BuildWorld.PieceNode in pieces:
		var def := Catalog.pieces[p.def_id]
		if not def.passable:
			# A door or slit in a round wall is narrow and always closes its gap, like a machine door.
			_pieces.append({at = p.at, parts = PieceShape.parts("round%d" % RoundTower.width_of(p.def_id)) if def.shape == "compound" and RoundTower.is_panel(p.def_id) else PieceShape.of(p),
				roofing = def.kind == "roof" or def.kind == "stairs", box = p.box})
	for d: Variant in decor:
		var machine := MachineCatalog.def_of(d)
		if machine != null and machine.moves:
			_doors.append({pos = DecorShape.pos_of(d), yaw = DecorShape.yaw_of(d), w = machine.size.x, h = machine.size.y})
		var def := DecorShape.def_of(d)
		if def != null:
			_decor.append({id = DecorShape.id_of(d), type = DecorShape.type_of(d), def = def,
				pos = DecorShape.pos_of(d), yaw = DecorShape.yaw_of(d)})
	_roofs = world.roof_defs()
	if not world.terrain.is_level():
		_terrain = Terrain.new(world.terrain.size, world.terrain.res, world.terrain.ox, world.terrain.oz)
		_terrain.h = world.terrain.h.duplicate()
		_terrain._raised = 1


# ---------- finding ----------
func find() -> void:
	if _cells.is_empty() and _walls.is_empty() and _pieces.is_empty():
		return
	_measure()
	for p in _pieces:
		_add_piece(p)
	for d in _doors:
		_add_door(d)
	var seeds := _seeds()
	var levels := seeds.keys()
	levels.sort()
	var regions: Array[Dictionary] = []
	for level: int in levels:
		_flood_level(level, seeds[level], regions)
	_furnish(regions)


static func _cell(v: float) -> int:
	return floori(v / C)

static func _column(x: int, z: int) -> int:
	return (x + OFF) * DX + (z + OFF) * DZ

static func _col_x(c: int) -> int:
	return c / DX - OFF

static func _col_z(c: int) -> int:
	return c % DX / DZ - OFF

static func _mid_x(c: int) -> float:
	return (_col_x(c) + 0.5) * C

static func _mid_z(c: int) -> float:
	return (_col_z(c) + 0.5) * C

# Wall on the low edge of a column: axis 0 toward -z, 1 toward -x.
func _wall(edge: int, layer: int, axis: int) -> bool:
	return _walls.has(-((edge + layer + Y_OFF) * 2 + axis + 1))

func _ground(c: int) -> float:
	return 0.0 if _terrain == null else _terrain.height_at(_mid_x(c), _mid_z(c))


func _measure() -> void:
	var lo := Vector3i(1 << 20, 0, 1 << 20)
	var hi := Vector3i(-(1 << 20), -(1 << 20), -(1 << 20))
	for k: int in _cells:
		var v := Vector3i(k / DX - OFF, k % DZ - Y_OFF, k % DX / DZ - OFF)
		lo = lo.min(v)
		hi = hi.max(v)
	for w: int in _walls:
		var k := (-w - 1) / 2
		var v := Vector3i(k / DX - OFF, k % DZ - Y_OFF, k % DX / DZ - OFF)
		lo = lo.min(v)
		hi = hi.max(v)
	for p in _pieces:
		var box: AABB = p.box
		lo = lo.min(Vector3i((box.position / C).floor()))
		hi = hi.max(Vector3i((box.end / C).floor()))
	for roof in _roofs:  # an attic reaches under the overhang
		lo = lo.min(Vector3i(_cell(roof.a), lo.y, _cell(roof.c)))
		hi = hi.max(Vector3i(_cell(roof.b), hi.y, _cell(roof.d)))
	_x0 = lo.x - 1
	_x1 = hi.x + 1
	_z0 = lo.z - 1
	_z1 = hi.z + 1
	_top = hi.y


func _add_piece(p: Dictionary) -> void:
	var box: AABB = p.box
	for part: PieceShape.Part in p.parts:
		for x in range(_cell(box.position.x), _cell(box.end.x) + 2):
			for z in range(_cell(box.position.z), _cell(box.end.z) + 2):
				var c := _column(x, z)
				var cx := (x + 0.5) * C
				var cz := (z + 0.5) * C
				var s: Vector2 = PieceShape.column(p.at, part, cx, cz)
				if s != PieceShape.MISS:
					_append(_spans, c, [s.x, s.y, p.roofing])
				# Thin boards stand between column centres: look closer than a board is thick.
				for axis in 2:
					var low := INF
					var high := -INF
					for i in 4:
						var t := 0.0625 + i * 0.125
						var e: Vector2 = PieceShape.column(p.at, part, cx - t * axis, cz - t * (1 - axis))
						if e != PieceShape.MISS:
							low = minf(low, e.x)
							high = maxf(high, e.y)
					if high > low:
						_append(_edges, c * 2 + axis, [low, high, p.roofing])


# Close every step between column centres that goes through the door's plane.
func _add_door(d: Dictionary) -> void:
	var along := Vector2(cos(d.yaw), -sin(d.yaw))
	var front := Vector2(sin(d.yaw), cos(d.yaw))
	var at := Vector2(d.pos.x, d.pos.z)
	var reach: float = d.w / 2 + C
	for x in range(_cell(at.x - reach), _cell(at.x + reach) + 1):
		for z in range(_cell(at.y - reach), _cell(at.y + reach) + 1):
			var to := Vector2((x + 0.5) * C, (z + 0.5) * C)
			for axis in 2:
				var a := (to - (Vector2(C, 0) if axis == 1 else Vector2(0, C)) - at).dot(front)
				var b := (to - at).dot(front)
				if (a >= 0) == (b >= 0):
					continue
				var from := to - (Vector2(C, 0) if axis == 1 else Vector2(0, C))
				var hit := from.lerp(to, a / (a - b)) - at
				if absf(hit.dot(along)) <= d.w / 2:
					_append(_edges, _column(x, z) * 2 + axis, [d.pos.y, d.pos.y + d.h, false])


static func _append(into: Dictionary, key: int, value: Variant) -> void:
	if into.has(key):
		into[key].append(value)
	else:
		into[key] = [value]


# Level (half metres) -> columns to flood from.
func _seeds() -> Dictionary:
	var seeds := {}
	for k: int in _cells:
		var c := k - k % DZ
		if not (_cells.has(k + 1) or _cells.has(k + 2) or _cells.has(k + 3)):
			_append(seeds, k % DZ - Y_OFF + 1, c)
		if not _cells.has(k - 1):  # an underside: maybe over bare ground
			_seed_ground(seeds, c, (k % DZ - Y_OFF) * C)
	for c: int in _spans:
		for s: Array in _spans[c]:
			_seed_ground(seeds, c, s[0])
			if not s[2]:
				_append(seeds, roundi(s[1] / C), c)
	for roof in _roofs:
		for x in range(_cell(roof.x0), _cell(roof.x1) + 1):
			for z in range(_cell(roof.z0), _cell(roof.z1) + 1):
				_seed_ground(seeds, _column(x, z), roof.y)
	for d in _decor:  # tells "no roof" from "outside"
		if RoomTypes.makes_room(d.type):
			_append(seeds, roundi(d.pos.y / C), _standing_at(d))
	return seeds


func _seed_ground(seeds: Dictionary, c: int, under: float) -> void:
	var g := _ground(c)
	if under > g + CHEST:
		_append(seeds, roundi(g / C), c)


# Column a piece of furniture belongs to. Wall pieces hang on the face itself, so look
# a little into the room.
func _standing_at(d: Dictionary) -> int:
	var off := 0.1 if d.def.rule == "wall" else 0.0
	return _column(_cell(d.pos.x + sin(d.yaw) * off), _cell(d.pos.z + cos(d.yaw) * off))


# ---------- flooding ----------
func _flood_level(level: int, seeds: Array, regions: Array[Dictionary]) -> void:
	_level = level
	_y = level * C
	_chest = _y + CHEST
	_ceil = {}
	_soft = {}
	_seen = {}
	var flood := 0
	for seed: int in seeds:
		if _seen.has(seed) or _overhead(seed) == BLOCKED or not _is_floor(seed):
			continue
		flood += 1
		var columns: Array[int] = [seed]
		_seen[seed] = flood
		var at := 0
		var out := false
		while at < columns.size() and not out:
			var c := columns[at]
			at += 1
			var x := _col_x(c)
			var z := _col_z(c)
			if x <= _x0 or x >= _x1 or z <= _z0 or z >= _z1:
				out = true
				break
			for side in 4:
				var axis := 1 if side < 2 else 0
				var n := c + (DX if axis == 1 else DZ) * (1 if side % 2 == 0 else -1)
				var other: int = _seen.get(n, 0)
				if other == flood or not _connected(c, n, axis):
					continue
				if other != 0:  # only a flood that got out leaves neighbours behind
					out = true
					break
				_seen[n] = flood
				columns.append(n)
		if out:
			continue
		columns.sort()  # by x, then z
		var floor_columns: Array[int] = []
		var roofed := 0
		for c in columns:
			if _is_floor(c):
				floor_columns.append(c)
				if _overhead(c) != INF:
					roofed += 1
		# Mostly air: the upper half of a tall room, seen from its balcony or a tabletop.
		if floor_columns.size() * 2 < columns.size():
			continue
		var why := ""
		if floor_columns.size() * C * C < MIN_AREA:
			why = "too small"
		elif roofed < floor_columns.size() * MIN_ROOFED:
			why = "no roof"
		regions.append({level = level, floor = floor_columns, columns = columns, why = why, ceil = _ceil,
			seen = _seen, flood = flood, items = []})


## Underside of whatever is above chest height in a column; BLOCKED when chest height is solid.
func _overhead(c: int) -> float:
	var known: Variant = _ceil.get(c)
	if known != null:
		return known
	var chest_key := c + _level + CHEST_LAYER + Y_OFF
	var over := INF
	if _cells.has(chest_key) or (_terrain != null and _ground(c) >= _chest) or (_terrain == null and _chest <= 0.0):
		over = BLOCKED
	else:
		for up in range(1, _top - _level - CHEST_LAYER + 1):
			if _cells.has(chest_key + up):
				over = (_level + CHEST_LAYER + up) * C
				break
		for s: Array in _spans.get(c, []):
			if s[0] <= _chest and s[1] > _chest:
				over = BLOCKED
				break
			if s[0] > _chest and s[0] < over:
				over = s[0]
				_soft[c] = true
		if over != BLOCKED:
			for roof in _roofs:
				var top := _roof_top(roof, c)
				if top > _chest and top < over:
					over = top
					_soft[c] = true
	_ceil[c] = over
	return over


static func _roof_top(roof: RoofDef, c: int) -> float:
	return roof.top_at(_mid_x(c), _mid_z(c))


func _is_floor(c: int) -> bool:
	var base := c + _level + Y_OFF
	if _cells.has(base - 1) and not _cells.has(base) and _clear(c, _y):
		return true
	var g := _ground(c)
	if g >= _y - 0.25 and g < _y + 0.25 and _clear(c, g):
		return true
	for s: Array in _spans.get(c, []):
		if not s[2] and s[1] >= _y - 0.25 and s[1] < _y + 0.25 and _clear(c, s[1]):
			return true
	return false


## Nothing solid between a surface and chest height.
func _clear(c: int, from: float) -> bool:
	if _ground(c) > from + 0.25:
		return false
	for layer in range(floori(from / C + 0.01), _level + CHEST_LAYER + 1):
		if _cells.has(c + layer + Y_OFF):
			return false
	for s: Array in _spans.get(c, []):
		if s[1] > from + 0.05 and s[0] < _chest:
			return false
	return true


## Do two neighbouring columns belong to the same space?
func _connected(a: int, b: int, axis: int) -> bool:
	if _overhead(b) == BLOCKED:
		return false
	var edge := maxi(a, b)  # walls lie on the low edge of the higher column
	if _wall(edge, _level + CHEST_LAYER, axis):
		return false
	for s: Array in _edges.get(edge * 2 + axis, []):
		if s[0] <= _chest and s[1] > _chest:
			return false
	for roof in _roofs:  # through a slope or a gable end
		if _chest >= roof.y and (_roof_top(roof, a) > _chest) != (_roof_top(roof, b) > _chest):
			return false
	var along := DX if axis == 0 else DZ
	var header := _header(edge, axis)
	if header != Opening.NONE:
		if header == Opening.WINDOW:
			return false
		var width := 1
		for way: int in [along, -along]:
			var i := 1
			while i <= MAX_RUN and _header(edge + way * i, axis) == Opening.DOOR:
				i += 1
			width += i - 1
		return width > MAX_RUN
	var lintel := _lintel(a, b)
	if lintel != Opening.NONE:
		if lintel == Opening.WINDOW:
			return false
		var width := 1
		for way: int in [along, -along]:
			var i := 1
			while i <= MAX_RUN and _lintel(a + way * i, b + way * i) == Opening.DOOR:
				i += 1
			width += i - 1
		return width > MAX_RUN
	return true


## Thin wall or board above an opening, between two columns.
func _header(edge: int, axis: int) -> Opening:
	var over_a := _overhead(edge)
	var over_b := _overhead(edge - (DZ if axis == 0 else DX))
	if over_a == BLOCKED or over_b == BLOCKED or _wall(edge, _level + CHEST_LAYER, axis):
		return Opening.NONE
	var top := minf(_y + MAX_HEADER, minf(over_a, over_b)) - 0.05
	var header := false
	for layer in range(_level + CHEST_LAYER + 1, mini(ceili(top / C), _top + 1)):
		if _wall(edge, layer, axis):
			header = true
			break
	var sill := header and (_wall(edge, _level, axis) or _wall(edge, _level + 1, axis))
	for s: Array in _edges.get(edge * 2 + axis, []):
		if s[0] <= _chest and s[1] > _chest:
			return Opening.NONE  # closed, not an opening
		if not s[2] and s[0] > _chest and s[0] < top:
			header = true
		if s[1] <= _chest and s[1] > _y + 0.3:
			sill = true
	if not header:
		return Opening.NONE
	return Opening.WINDOW if sill else Opening.DOOR


## Blocks above an opening: the ceiling drops for the depth of a wall only. Where it
## stays low, it is just a lower part of the same room.
func _lintel(a: int, b: int) -> Opening:
	var over_a := minf(_overhead(a), _y + MAX_HEADER)
	var over_b := minf(_overhead(b), _y + MAX_HEADER)
	if over_a == BLOCKED or over_b == BLOCKED or absf(over_a - over_b) < 0.4:
		return Opening.NONE
	var low := a if over_a < over_b else b
	if _soft.has(low):
		return Opening.NONE
	var step := a - b if over_a < over_b else b - a
	var under := minf(over_a, over_b)
	for depth in range(1, MAX_LINTEL_DEPTH + 1):
		var over := _overhead(low + step * depth)
		if over == BLOCKED or over > under + 0.4:
			var base := low + _level + Y_OFF
			return Opening.WINDOW if _cells.has(base) or _cells.has(base + 1) else Opening.DOOR
	return Opening.NONE


# ---------- furniture ----------
func _furnish(regions: Array[Dictionary]) -> void:
	for d in _decor:
		var c := _standing_at(d)
		var best := {}
		for r in regions:  # sorted by level: the last fit is the highest floor below it
			if r.level * C <= d.pos.y + 0.3 and r.seen.get(c, 0) == r.flood and d.pos.y <= r.ceil[c] + 0.05:
				best = r
		if not best.is_empty() and best.why == "":
			best.items.append(d)
		elif RoomTypes.makes_room(d.type):
			var why: String = "outside" if best.is_empty() else best.why
			if best.is_empty() and _covered(c, d.pos.y):
				why = "open on one side"
			unhoused.append([d.def.name, why])
	for r in regions:
		if r.why != "":
			continue
		var types: Array[String] = []
		var room := Room.new()
		for d: Dictionary in r.items:
			types.append(d.type)
			if d.def.station != "":
				room.stations.append(d.id)
				_by_station[d.id] = room
		room.floor_y = r.level * C
		room.area = r.floor.size() * C * C
		for c: int in r.floor:
			room.cells.append(Vector2i(_col_x(c), _col_z(c)))
		for c: int in r.columns:
			room.space.append(Vector2i(_col_x(c), _col_z(c)))
			room.ceilings.append(r.ceil[c])
		var verdict := RoomTypes.judge(types, room.area)
		room.type = verdict.type
		room.stars = verdict.stars
		room.advice = verdict.advice
		list.append(room)
	list.sort_custom(func(a: Room, b: Room) -> bool:
		return a.stars > b.stars if a.stars != b.stars else a.area > b.area)


func _covered(c: int, y: float) -> bool:
	_level = roundi(y / C)
	_y = _level * C
	_chest = _y + CHEST
	_ceil = {}
	_soft = {}
	return is_finite(_overhead(c))


# ---------- export ----------
## The "rooms" field of a building file. min and max are [x, z] in metres.
func to_json() -> Array:
	var out := []
	for r in list:
		var lo := r.cells[0]
		var hi := r.cells[0]
		for c in r.cells:
			lo = lo.min(c)
			hi = hi.max(c)
		out.append({type = r.type.get("id", "room"), name = r.name, stars = r.stars, bonus = r.bonus,
			area = r.area, y = r.floor_y, min = [lo.x * C, lo.y * C],
			max = [(hi.x + 1) * C, (hi.y + 1) * C], stations = r.stations.duplicate()})
	return out
