# What the builder chose for single rooms: hidden, mood and so on. No Node types.
#
# Rooms are found again after every edit and have no lasting id, so an entry hangs on a
# floor cell: {at: [x, y, z], hidden: true, mood: {...}}, half-metre cells, y = the floor.
# It belongs to the room on that floor. When the room goes, the entry sleeps, and comes
# back with the room. Every feature owns one key and leaves the others alone.
# The entries live in BuildWorld.room_settings, which saves and undoes them.
class_name RoomSettings
extends RefCounted

const C := Catalog.CELL
## Cells. Something built on the anchor cell itself must not put the entry to sleep.
const REACH := 2

var _world: BuildWorld
var _rooms: Array[Rooms.Room] = []
var _seen: Array # the list _of was made from
var _of := {} # Rooms.Room -> its entries, in list order
static var _near: Array[Vector2i] = [] # offsets within REACH, nearest first


func _init(world: BuildWorld) -> void:
	_world = world


## Match the entries to the rooms. Call after each detection. Changes to the entries
## themselves, by an undo or through another RoomSettings, are noticed without it.
func resolve(rooms: Array[Rooms.Room]) -> void:
	_rooms = rooms
	_seen = _world.room_settings
	_of.clear()
	var near: Array[Dictionary] = []
	for e: Dictionary in _world.room_settings:
		if not _give(e, rooms, [Vector2i.ZERO]):
			near.append(e)
	# After the exact ones, so that they can't override a room's own settings.
	for e in near:
		_give(e, rooms, _offsets())


func _entries_of(room: Rooms.Room) -> Array:
	if not is_same(_seen, _world.room_settings):
		resolve(_rooms)
	return _of.get(room, [])


func _give(e: Dictionary, rooms: Array[Rooms.Room], offsets: Array[Vector2i]) -> bool:
	for off in offsets:
		for room in rooms:
			if roundi(room.floor_y / C) == e.at[1] and room.cells.has(Vector2i(e.at[0], e.at[2]) + off):
				if not _of.has(room):
					_of[room] = []
				_of[room].append(e)
				return true
	return false


static func _offsets() -> Array[Vector2i]:
	if _near.is_empty():
		for x in range(-REACH, REACH + 1):
			for z in range(-REACH, REACH + 1):
				if x * x + z * z <= REACH * REACH:
					_near.append(Vector2i(x, z))
		_near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.length_squared() < b.length_squared())
	return _near


## When walls between rooms go, the first entry that has the key wins.
func get_value(room: Rooms.Room, key: String, default: Variant = null) -> Variant:
	for e: Dictionary in _entries_of(room):
		if e.has(key):
			return e[key]
	return default


## One undo step. null clears the key.
func set_value(room: Rooms.Room, key: String, value: Variant) -> void:
	var mine := _entries_of(room)
	if value == null: # from all of them, or the next one in line would take over
		_replace(room, mine.filter(func(e: Dictionary) -> bool: return e.has(key)), key, null)
		return
	var with := mine.filter(func(e: Dictionary) -> bool: return e.has(key))
	if with.is_empty():
		with = mine
	if with.is_empty():
		var m := room.middle()
		with = [{at = [floori(m.x / C), roundi(room.floor_y / C), floori(m.z / C)]}]
	_replace(room, [with[0]], key, value)


# Undo shares the entries with the live list, so changed ones are swapped for copies.
func _replace(room: Rooms.Room, old: Array, key: String, value: Variant) -> void:
	var list: Array = _world.room_settings.duplicate()
	var mine: Array = _of.get(room, []).duplicate()
	for e: Dictionary in old:
		var copy := e.duplicate()
		if value == null:
			copy.erase(key)
		else:
			copy[key] = value
		for into: Array in [list, mine]:
			var i := into.find_custom(func(x: Dictionary) -> bool: return is_same(x, e))
			if copy.size() == 1:
				into.remove_at(i)
			elif i < 0:
				into.append(copy)
			else:
				into[i] = copy
	_of[room] = mine
	_world.set_room_settings(list)
	_seen = _world.room_settings


## Every setting of a room, for the export.
func all_of(room: Rooms.Room) -> Dictionary:
	var out := {}
	for e: Dictionary in _entries_of(room):
		out.merge(e)
	out.erase("at")
	return out.duplicate(true)


## The cell that names a room as long as its settings last.
func anchor(room: Rooms.Room) -> Vector3i:
	var at: Array = _entries_of(room)[0].at
	return Vector3i(at[0], at[1], at[2])


# ---------- saving and copying ----------
## The entries of a file, without anything malformed: files get edited by hand.
static func read(data: Variant) -> Array:
	return JsonText.list(data).filter(func(e: Variant) -> bool:
		return e is Dictionary and e.size() > 1 and BuildWorld._is_row(e.get("at"), 0, 3)
	).map(func(e: Dictionary) -> Dictionary:
		var copy := e.duplicate(true)
		copy.at = [int(e.at[0]), int(e.at[1]), int(e.at[2])]
		return copy)


## Copies, turned and then shifted in cells.
static func move(entries: Array, r: int, by: Vector3i) -> Array:
	return entries.map(func(e: Dictionary) -> Dictionary:
		var copy := e.duplicate(true)
		var to := QuarterTurn.cell(e.at[0], e.at[2], r)
		copy.at = [to.x + by.x, e.at[1] + by.y, to.y + by.z]
		return copy)


## Those anchored in a box of cells, upper corner left out.
static func within(entries: Array, lo: Vector3i, hi: Vector3i) -> Array:
	return entries.filter(func(e: Dictionary) -> bool:
		var at := Vector3i(e.at[0], e.at[1], e.at[2])
		return at == at.clamp(lo, hi - Vector3i.ONE))


## Both lists; a new entry replaces one on the same cell.
static func join(old: Array, new: Array) -> Array:
	return old.filter(func(e: Dictionary) -> bool:
		return not new.any(func(n: Dictionary) -> bool: return n.at == e.at)) + new
