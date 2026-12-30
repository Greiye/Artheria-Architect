## Makes a whole furnished building from a seed, as a blueprint to place. The same seed
## and options give the same building. Units are 0.5 m cells; the floor slab lies flush
## with the ground.
##
## Steps: storeys (slab, outer walls), rooms by splitting the floor, doors along a tree
## through the rooms and a few more, stairs up the back, windows, roof, furniture.
## Furniture never blocks a way of two cells between the doors of its room, and the
## front of each piece can be walked up to.
class_name HouseGen

const C := Catalog.CELL
const STOREY := 7  ## cells from floor to floor: a slab and 3 m of wall
const MIN_ROOM := 5
const STAIR_WIDTH := 4  ## what every stairs piece has
const FACE := 0.075  ## half a thin wall

const SIZES := {"Small": Vector2i(12, 10), "Medium": Vector2i(16, 12), "Large": Vector2i(20, 16)}

## rooms: how often each kind comes up; a building gets one of each, in this order, first.
const THEMES := {
	"tenement": {name = "Burgh tenement", floor = "stone", upper = "wood", wall = "plaster", inner = ["plaster", "wood"],
		trim = "core", roof = "thatch", frame = "wood", windows = 0.9, lamp = "lantern",
		rooms = {hall = 1, bedroom = 3, kitchen = 1, storage = 1, study = 1}},
	"outpost": {name = "Falconer outpost", floor = "stone", upper = "core", wall = "stone", inner = ["stone", "core"],
		trim = "brick", roof = "", frame = "wood", windows = 0.6, lamp = "lantern",
		rooms = {barracks = 3, armoury = 2, workshop = 2, office = 1, storage = 1}},
	"nest": {name = "Iron Host nest", floor = "iron", upper = "iron", wall = "iron", inner = ["iron", "iron"],
		trim = "stone", roof = "", frame = "iron", windows = 0.3, lamp = "torch",
		rooms = {lair = 3, workshop = 2, storage = 2}},
}

## [furniture, where, how many]: 1.6 is one, and a second 60 % of the time. Where: "wall"
## (standing against one), "center", "near:x", "on:x", "mount" (hung on a wall), "ceiling".
const FURNITURE := {
	"hall": [["hearth", "wall", 0.8], ["table", "center", 1], ["chair", "near:table", 3], ["candle", "on:table", 1], ["mug", "on:table", 1.5],
		["chandelier", "ceiling", 0.6], ["rug", "center", 0.5], ["banner", "mount", 0.8], ["torch", "mount", 2], ["barrel", "wall", 0.7]],
	"bedroom": [["bed", "wall", 1], ["chest", "wall", 0.9], ["candle", "on:chest", 0.7], ["rug", "center", 0.5], ["painting", "mount", 0.7],
		["lantern", "ceiling", 1], ["fern", "wall", 0.4]],
	"kitchen": [["stove", "wall", 1], ["workbench", "wall", 1], ["barrel", "wall", 2], ["pot", "on:workbench", 1], ["mug", "on:workbench", 1],
		["wallshelf", "mount", 1], ["lantern", "ceiling", 1]],
	"storage": [["storageShelf", "wall", 1.5], ["barrel", "wall", 2.5], ["chest", "wall", 1.5], ["torch", "mount", 1]],
	"study": [["bookshelf", "wall", 2], ["table", "center", 1], ["chair", "near:table", 1], ["books", "on:table", 1], ["candle", "on:table", 1],
		["wallshelf", "mount", 1], ["lantern", "ceiling", 1]],
	"barracks": [["bed", "wall", 3], ["chest", "wall", 2], ["torch", "mount", 2], ["lantern", "ceiling", 1]],
	"armoury": [["workbench", "wall", 1.5], ["barrel", "wall", 2], ["chest", "wall", 2], ["banner", "mount", 1], ["torch", "mount", 2]],
	"workshop": [["workbench", "wall", 2], ["storageShelf", "wall", 0.7], ["barrel", "wall", 1], ["chest", "wall", 1], ["books", "on:workbench", 1],
		["torch", "mount", 2]],
	"office": [["table", "center", 1], ["chair", "near:table", 1], ["bookshelf", "wall", 1], ["books", "on:table", 1], ["painting", "mount", 1],
		["lantern", "ceiling", 1]],
	"lair": [["barrel", "wall", 3], ["chest", "wall", 1.2], ["torch", "mount", 3]],
}
const FLIGHT := {2.0: "stairs", 1.0: "stairs1", 0.5: "stairsHalf"}  ## rise in metres, up to one storey
const LIGHTS := ["lantern", "torch", "chandelier"]
const HUNG_AT := {"banner": 2.2, "torch": 1.9, "painting": 1.6, "wallshelf": 1.5}  ## metres above the floor

# Sides of a rectangle by the quarter turn that faces away from them: -z, -x, +z, +x.
const INTO: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]


class Room:
	var kind := ""
	var floor := 0  ## 0 is the ground floor
	var area: Rect2i
	var doors: Array[Rect2i] = []  ## the 2 x 2 cells inside each doorway
	var fronts: Array[Rect2i] = []  ## where one stands to use the furniture
	var placed := {}  ## furniture id: its decor entries

	func _init(p_floor: int, p_area: Rect2i) -> void:
		floor = p_floor
		area = p_area


var rooms: Array[Room] = []

var _theme: Dictionary
var _floors: int
var _plan: Rect2i  # the building's own footprint; the stairs lie before it
var _rng := RandomNumberGenerator.new()
var _mats := {}  # node key: material
var _shut := {}  # wall column (x, floor, z, axis) with a door or window in it
var _used := {}  # (x, floor, z) with something standing there
var _tall := {}  # the same, higher than what hangs on a wall
var _b := Blueprint.new()


static func make(theme: String, size: Vector2i, floors: int, number: int) -> Blueprint:
	return HouseGen.new(theme, size, floors, number)._b


func _init(theme: String, size: Vector2i, floors: int, number: int) -> void:
	_theme = THEMES[theme]
	_floors = clampi(floors, 1, 2)
	_plan = Rect2i(Vector2i(0, STAIR_WIDTH if _floors == 2 else 0), size.max(Vector2i(10, 8)))
	_rng.seed = number
	_shell()
	for f in _floors:
		_divide(f)
	_entrance()
	if _floors == 2:
		_stairs()
	for r in rooms:
		_windows(r)
	_top()
	for k: int in _mats:
		_b.world.raw_set(k, BuildWorld._new_node(k, _mats[k]))
	_furnish_all()
	_b.name = _theme.name
	_b.size = _plan.end
	_b.ground = 1


# ---------- structure ----------
## An edge wall: along x at z = line (axis 0), along z at x = line (axis 1).
static func _edge(axis: int, line: int, t: int, y: int) -> int:
	return NodeKey.wall(t, y, line, 0) if axis == 0 else NodeKey.wall(line, y, t, 1)


## [axis, line, from, to] per side, in the order of INTO.
static func _sides(r: Rect2i) -> Array:
	return [[0, r.position.y, r.position.x, r.end.x], [1, r.position.x, r.position.y, r.end.y],
		[0, r.end.y, r.position.x, r.end.x], [1, r.end.x, r.position.y, r.end.y]]


func _shell() -> void:
	for f in _floors + 1:
		if f == _floors and _theme.roof != "":
			break  # a smooth roof is its own ceiling
		for x in range(_plan.position.x, _plan.end.x):
			for z in range(_plan.position.y, _plan.end.y):
				_mats[NodeKey.cell(x, f * STOREY, z)] = _theme.floor if f == 0 else _theme.upper
	# One run past the slab edges, so the load goes down the walls. Posts and a band on top.
	var top := _floors * STOREY
	for side: Array in _sides(_plan):
		for t in range(side[2], side[3]):
			for y in range(1, top):
				var trim: bool = t == side[2] or t == side[3] - 1 or y == top - 1
				_mats[_edge(side[0], side[1], t, y)] = _theme.trim if trim else _theme.wall


## A smooth roof, or a parapet with gaps around a flat one.
func _top() -> void:
	var y := _floors * STOREY
	if _theme.roof != "":
		var roof := RoofDef.make(false, Rect2(Vector2(_plan.position) * C, Vector2(_plan.size) * C), y * C, 45)
		roof.color = RoofDef.color_for(_theme.roof)
		_b.world.roofs = [roof.to_json()]
		return
	for side: Array in _sides(_plan):
		for t in range(side[2], side[3]):
			for i in 3 if (t - side[2]) % 4 < 2 else 2:
				_mats[_edge(side[0], side[1], t, y + i)] = _theme.trim


func _divide(f: int) -> void:
	var mine: Array[Room] = []
	_split(f, _plan, mine)
	rooms.append_array(mine)
	var ways := []
	for i in mine.size():
		for j in range(i + 1, mine.size()):
			var way := _between(mine[i].area, mine[j].area)
			if not way.is_empty():
				ways.append([mine[i], mine[j], way])
	_shuffle(ways)
	var group := {}  # rooms that can already reach each other share a number
	for i in mine.size():
		group[mine[i]] = i
	for w: Array in ways:
		var a: int = group[w[0]]
		var b: int = group[w[1]]
		if a == b and _rng.randf() >= 0.25:
			continue
		for r: Room in group:
			if group[r] == b:
				group[r] = a
		_door(f, w[2][0], w[2][1], _rng.randi_range(w[2][2], w[2][3] - 2))


func _split(f: int, r: Rect2i, into: Array[Room]) -> void:
	var by_x := r.size.x >= 2 * MIN_ROOM
	var by_z := r.size.y >= 2 * MIN_ROOM
	if not (by_x or by_z) or r.get_area() <= 48 and _rng.randf() < 0.55:
		into.append(Room.new(f, r))
		return
	var axis := 0 if by_x and (not by_z or r.size.x > r.size.y or r.size.x == r.size.y and _rng.randf() < 0.5) else 1
	var a := r
	var b := r
	var cut := _rng.randi_range(MIN_ROOM, r.size[axis] - MIN_ROOM)
	a.size[axis] = cut
	b.position[axis] += cut
	b.size[axis] -= cut
	for t in range(r.position[1 - axis], r.end[1 - axis]):
		for y in range(1, STOREY):
			_mats[_edge(1 - axis, b.position[axis], t, f * STOREY + y)] = _theme.inner[mini(f, 1)]
	_split(f, a, into)
	_split(f, b, into)


## [axis, line, from, to] of the wall two rooms share, if a door fits in it.
static func _between(a: Rect2i, b: Rect2i) -> Array:
	for axis in 2:  # 0: beside each other in x
		if a.end[axis] == b.position[axis] or b.end[axis] == a.position[axis]:
			var from := maxi(a.position[1 - axis], b.position[1 - axis])
			var to := mini(a.end[1 - axis], b.end[1 - axis])
			if to - from >= 2:
				return [1 - axis, maxi(a.position[axis], b.position[axis]), from, to]
	return []


## Open a doorway of 1 x 2 m, and keep both sides of it clear.
func _door(f: int, axis: int, line: int, at: int, frame := false) -> void:
	_open(f, axis, line, at, 1, 4)
	if frame:
		_frame("doorFrame", f, axis, line, at, 2)
	for side: int in [line - 2, line]:
		var inside := Rect2i(at, side, 2, 2) if axis == 0 else Rect2i(side, at, 2, 2)
		for r in rooms:
			if r.floor == f and r.area.encloses(inside):
				r.doors.append(inside)


func _open(f: int, axis: int, line: int, at: int, sill: int, high: int) -> void:
	for t: int in [at, at + 1]:
		_shut[_column(f, axis, line, t)] = true
		for y in high:
			_mats.erase(_edge(axis, line, t, f * STOREY + sill + y))


static func _column(f: int, axis: int, line: int, t: int) -> Vector4i:
	return Vector4i(axis, line, t, f)


## A frame piece in an opening; middle: cells from the slab's top to the piece's middle.
func _frame(id: String, f: int, axis: int, line: int, at: int, middle: int) -> void:
	var along := (at + 1) * C
	var y := (f * STOREY + 1 + middle) * C
	_b.world.raw_set(NodeKey.piece(_b.world.next_piece_id), BuildWorld.PieceNode.new(id, _theme.frame,
			Vector3(along, y, line * C) if axis == 0 else Vector3(line * C, y, along), axis * PI / 2))


## Places along a wall where a door leads into one room, not onto the end of a wall.
func _door_spots(f: int, axis: int, line: int, from: int, to: int, inward: int) -> Array:
	return range(from, to - 1).filter(func(t: int) -> bool:
		var inside := Rect2i(t, line + mini(inward * 2, 0), 2, 2) if axis == 0 else Rect2i(line + mini(inward * 2, 0), t, 2, 2)
		return rooms.any(func(r: Room) -> bool: return r.floor == f and r.area.encloses(inside)))


## The way in: mostly at the front (+z), else in a side wall.
func _entrance() -> void:
	var turn := 2 if _rng.randf() < 0.6 else 1 if _rng.randf() < 0.5 else 3
	var side: Array = _sides(_plan)[turn]
	var spots := _door_spots(0, side[0], side[1], side[2] + 1, side[3] - 1, INTO[turn][1 - side[0]])
	var at: int = spots[_rng.randi_range(0, spots.size() - 1)]
	_door(0, side[0], side[1], at, true)
	var out := (Vector2(at + 1, side[1]) if side[0] == 0 else Vector2(side[1], at + 1)) * C
	_b.world.markers = [{"kind": "entrance", "x": out.x, "y": C, "z": out.y, "side": ["n", "w", "s", "e"][turn]}]


## Steps along the back wall, up to a landing at a door on the upper floor.
func _stairs() -> void:
	var spots := _door_spots(1, 0, _plan.position.y, STOREY, _plan.end.x, 1)
	var at: int = spots[_rng.randi_range(0, spots.size() - 1)]
	# Pieces rising to +x, their board tops along the walking line, to a landing of blocks.
	var x := (at - STOREY) * C
	var y := C
	for rise: float in FLIGHT:
		_b.world.raw_set(NodeKey.piece(_b.world.next_piece_id), BuildWorld.PieceNode.new(FLIGHT[rise],
				"wood", Vector3(x + rise / 2, y + rise / 2 - 0.1 * sqrt(2), STAIR_WIDTH * C / 2), PI / 2))
		x += rise
		y += rise
	for i in 2:
		for level in range(1, STOREY + 1):
			for z in STAIR_WIDTH:
				_mats[NodeKey.cell(at + i, level, z)] = _theme.floor
	for i in STOREY + 2:  # what is behind the steps gets no window
		_shut[_column(0, 0, _plan.position.y, at - STOREY + i)] = true
	_door(1, 0, _plan.position.y, at, true)


func _windows(r: Room) -> void:
	var outer := _sides(_plan)
	var mine := _sides(r.area)
	for i in 4:
		var side: Array = mine[i]
		if side[1] != outer[i][1]:
			continue
		var n := maxi(1, (side[3] - side[2]) / 7)
		for j in n:
			var at: int = side[2] + roundi((side[3] - side[2]) * (j + 0.5) / n) - 1
			var free := range(at - 1, at + 3).all(func(t: int) -> bool: return not _shut.has(_column(r.floor, side[0], side[1], t)))
			if free and _rng.randf() < _theme.windows:
				_open(r.floor, side[0], side[1], at, 3, 2)
				_frame("windowFrame", r.floor, side[0], side[1], at, 3)


# ---------- furniture ----------
func _furnish_all() -> void:
	var order := rooms.duplicate()
	order.sort_custom(func(a: Room, b: Room) -> bool:
		return a.floor < b.floor or a.floor == b.floor and (a.area.get_area() > b.area.get_area()
				or a.area.get_area() == b.area.get_area() and a.area.position < b.area.position))
	var kinds: Array = _theme.rooms.keys()
	for i in order.size():
		var r: Room = order[i]
		r.kind = kinds[i] if i < kinds.size() else kinds[_rng.rand_weighted(PackedFloat32Array(_theme.rooms.values()))]
		for want: Array in FURNITURE[r.kind]:
			for n in floori(want[2]) + int(_rng.randf() < fmod(want[2], 1)):
				_put(r, want[0], want[1])
		if not LIGHTS.any(func(id: String) -> bool: return r.placed.has(id)):
			_put(r, _theme.lamp, "mount" if _theme.lamp == "torch" else "ceiling")


func _put(r: Room, id: String, where: String) -> void:
	var how := where.get_slice(":", 0)
	var host: Array = r.placed.get(where.get_slice(":", 1), [])
	if how in ["near", "on"] and host.is_empty():
		return
	for attempt in 24:
		var done := false
		match how:
			"wall": done = _against_wall(r, id)
			"center": done = _in_middle(r, id)
			"near": done = _beside(r, id, host[0])
			"on": done = _on_top(r, id, host[_rng.randi_range(0, host.size() - 1)])
			"mount": done = _on_wall(r, id)
			"ceiling": done = _under_ceiling(r, id, attempt)
		if done:
			return


func _against_wall(r: Room, id: String) -> bool:
	var turn := _rng.randi_range(0, 3)
	var size := _footprint(id, turn)
	var into := INTO[turn]
	var at := r.area.position
	var across := 1 if into.x == 0 else 0  # the axis away from the wall
	if into[across] < 0:
		at[across] = r.area.end[across] - size[across]
	var room := r.area.size[1 - across] - size[1 - across]
	if room < 0:
		return false
	at[1 - across] += _rng.randi_range(0, room)
	var spot := Rect2i(at, size)
	if BuilderCatalog.decor[id].h > 1:
		var side: Array = _sides(r.area)[turn]
		for t in range(at[1 - across], at[1 - across] + size[1 - across]):
			if _shut.has(_column(r.floor, side[0], side[1], t)):
				return false
	return _stand(r, id, spot, turn, _front(spot, turn), Vector2(into) * 0.1)


## The row of cells before something that faces that way.
static func _front(spot: Rect2i, turn: int) -> Rect2i:
	var into := INTO[turn]
	var across := 1 if into.x == 0 else 0
	var front := spot
	front.position += into * (spot.size if into[across] > 0 else Vector2i.ONE)
	front.size[across] = 1
	return front


func _in_middle(r: Room, id: String) -> bool:
	var turn := _rng.randi_range(0, 1)
	var size := _footprint(id, turn)
	var free := r.area.size - size
	if BuilderCatalog.decor[id].flat:
		if mini(free.x, free.y) < 0:
			return false
		_add(r, id, Vector2(r.area.position) + Vector2(free) / 2 + Vector2(size) / 2, 0, turn * PI / 2)
		return true
	if mini(free.x, free.y) < 2:
		return false
	var spot := Rect2i(r.area.position + Vector2i(_rng.randi_range(1, free.x - 1), _rng.randi_range(1, free.y - 1)), size)
	return _stand(r, id, spot, turn, _front(spot, turn))


## A chair at the edge of a table, facing it.
func _beside(r: Room, id: String, host: Dictionary) -> bool:
	var b: Dictionary = host.bounds
	var from := Vector2i(roundi(b.minx / C), roundi(b.minz / C))
	var table := Rect2i(from, Vector2i(roundi(b.maxx / C), roundi(b.maxz / C)) - from)
	var turn := _rng.randi_range(0, 3)
	var into := INTO[turn]
	var at := table.position + Vector2i(_rng.randi_range(0, table.size.x - 1), _rng.randi_range(0, table.size.y - 1))
	if into.x == 0:
		at.y = table.position.y - 1 if into.y > 0 else table.end.y
	else:
		at.x = table.position.x - 1 if into.x > 0 else table.end.x
	return _stand(r, id, Rect2i(at, Vector2i.ONE), turn)


func _on_top(r: Room, id: String, host: Dictionary) -> bool:
	var b := DecorShape.bounds(host).grow(-0.18)
	var at := Vector2(_rng.randf_range(b.position.x, b.end.x), _rng.randf_range(b.position.z, b.end.z)).snappedf(0.01)
	for ids: Array in r.placed.values():
		for d: Dictionary in ids:
			if BuilderCatalog.decor[d.type].rule == "surface" and Vector2(d.pos.x, d.pos.z).distance_to(at) < 0.25:
				return false
	_add(r, id, at / C, BuilderCatalog.decor[host.type].h, _rng.randi_range(0, 7) * PI / 4)
	return true


func _on_wall(r: Room, id: String) -> bool:
	var turn := _rng.randi_range(0, 3)
	var side: Array = _sides(r.area)[turn]
	var t := _rng.randi_range(side[2], side[3] - 1)
	var into := INTO[turn]
	var cell := Vector2i(t, side[1] + mini(into.y, 0)) if side[0] == 0 else Vector2i(side[1] + mini(into.x, 0), t)
	for near: int in [t - 1, t, t + 1]:
		if _shut.has(_column(r.floor, side[0], side[1], near)):
			return false
	var at := Vector3i(cell.x, r.floor, cell.y)
	if _tall.has(at):
		return false
	# Torches and shelves stick out far enough to bump into.
	if id in ["torch", "wallshelf"] and not _used.has(at) and not _claim(r, Rect2i(cell, Vector2i.ONE)):
		return false
	_tall[at] = true  # nothing else hangs here
	var middle := Vector2(cell) + Vector2.ONE / 2 - Vector2(into) * (0.5 - FACE / C)
	_add(r, id, middle, HUNG_AT[id], turn * PI / 2)
	return true


func _under_ceiling(r: Room, id: String, attempt: int) -> bool:
	if attempt > 0:
		return false
	_add(r, id, (Vector2(r.area.position) + Vector2(r.area.size) / 2).round(), (STOREY - 1) * C, 0)
	return true


static func _footprint(id: String, turn: int) -> Vector2i:
	var def := BuilderCatalog.decor[id]
	return Vector2i(def.fp_d, def.fp_w) if turn % 2 == 1 else Vector2i(def.fp_w, def.fp_d)


## Stand something on these cells if they are free and the room stays walkable.
func _stand(r: Room, id: String, spot: Rect2i, turn: int, front := Rect2i(), off := Vector2.ZERO) -> bool:
	if not _claim(r, spot, front):
		return false
	if BuilderCatalog.decor[id].h > 1.2:
		for c: Vector3i in _cells_of(r.floor, spot):
			_tall[c] = true
	_add(r, id, Vector2(spot.position) + Vector2(spot.size) / 2 + off / C, 0, turn * PI / 2)
	return true


func _claim(r: Room, spot: Rect2i, front := Rect2i()) -> bool:
	if not r.area.encloses(spot) or front.has_area() and not r.area.encloses(front):
		return false
	for keep: Rect2i in r.doors + r.fronts:
		if keep.intersects(spot):
			return false
	var cells := _cells_of(r.floor, spot)
	if _taken(cells) or _taken(_cells_of(r.floor, front)):
		return false
	for c: Vector3i in cells:
		_used[c] = true
	if front.has_area():
		r.fronts.append(front)
	if _walkable(r):
		return true
	for c: Vector3i in cells:
		_used.erase(c)
	if front.has_area():
		r.fronts.pop_back()
	return false


static func _cells_of(f: int, r: Rect2i) -> Array:
	var cells := []
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			cells.append(Vector3i(x, f, z))
	return cells


func _taken(cells: Array) -> bool:
	return cells.any(func(c: Vector3i) -> bool: return _used.has(c))


## Can someone two cells wide get from the first door to the others and to every front?
func _walkable(r: Room) -> bool:
	var start := r.doors[0].position
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var at: Vector2i = todo.pop_back()
		for step in INTO:
			var to := at + step
			var body := Rect2i(to, Vector2i(2, 2))
			if not seen.has(to) and r.area.encloses(body) and not _taken(_cells_of(r.floor, body)):
				seen[to] = true
				todo.append(to)
	return r.doors.all(func(d: Rect2i) -> bool: return seen.has(d.position)) \
			and r.fronts.all(func(front: Rect2i) -> bool:
				return seen.keys().any(func(at: Vector2i) -> bool: return front.intersects(Rect2i(at, Vector2i(2, 2)))))


## at: in cells; high: metres above the floor.
func _add(r: Room, id: String, at: Vector2, high: float, yaw: float) -> void:
	var d := BuilderOps.decor_json(id, Vector3(at.x * C, (r.floor * STOREY + 1) * C + high, at.y * C), yaw)
	d["id"] = _b.world.decor.size() + 1
	_b.world.decor.append(d)
	if not r.placed.has(id):
		r.placed[id] = []
	r.placed[id].append(d)


## Array.shuffle draws from the global generator; this one from the seed.
func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var kept: Variant = list[i]
		list[i] = list[j]
		list[j] = kept
