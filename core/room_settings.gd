# What the builder chose for single rooms: hidden, mood and so on. No Node types.
#
# Rooms are found again after every edit and have no lasting id, so an entry hangs on a
# floor cell: {at: [x, y, z], hidden: true, mood: {...}}, half-metre cells, y = the floor.
# It belongs to the room on that floor. When the room goes, the entry sleeps, and comes
# back with the room. Every feature owns one key and leaves the others alone.
class_name RoomSettings
extends RefCounted

const C := 0.5 # Catalog cell size
## Cells. Something built on the anchor cell itself must not put the entry to sleep.
const REACH := 2

var entries: Array[Dictionary] = []

var _of := {} # Rooms.Room -> its entries, in list order
static var _near: Array[Vector2i] = [] # offsets within REACH, nearest first


## Match the entries to the rooms. Call after each detection, and after an undo or load.
func resolve(rooms: Array[Rooms.Room]) -> void:
	_of.clear()
	var near: Array[Dictionary] = []
	for e in entries:
		if not _give(e, rooms, [Vector2i.ZERO]):
			near.append(e)
	# After the exact ones, so that they can't override a room's own settings.
	for e in near:
		_give(e, rooms, _offsets())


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
	for e: Dictionary in _of.get(room, []):
		if e.has(key):
			return e[key]
	return default


## null clears the key. Goes through the world's edit step, so that undo covers it.
func set_value(room: Rooms.Room, key: String, value: Variant) -> void:
	var mine: Array = _of.get(room, [])
	if value == null: # from all of them, or the next one in line would take over
		for e: Dictionary in mine.duplicate():
			e.erase(key)
			if e.size() == 1:
				entries.erase(e)
				mine.erase(e)
		return
	for e: Dictionary in mine:
		if e.has(key):
			e[key] = value
			return
	if mine.is_empty():
		var m := room.middle()
		mine.append({at = [floori(m.x / C), roundi(room.floor_y / C), floori(m.z / C)]})
		entries.append(mine[0])
		_of[room] = mine
	mine[0][key] = value


## Every setting of a room, for the export.
func all_of(room: Rooms.Room) -> Dictionary:
	var out := {}
	for e: Dictionary in _of.get(room, []):
		out.merge(e)
	out.erase("at")
	return out.duplicate(true)


## The cell that names a room as long as its settings last.
func anchor(room: Rooms.Room) -> Vector3i:
	var at: Array = _of[room][0].at
	return Vector3i(at[0], at[1], at[2])


# ---------- saving and copying ----------
func to_json() -> Array:
	return entries.duplicate(true)


## Skips anything malformed: files get edited by hand.
func from_json(data: Variant) -> void:
	entries.clear()
	_of.clear()
	if data is not Array:
		return
	for e: Variant in data:
		if e is Dictionary and e.get("at") is Array and e.at.size() == 3 and e.size() > 1 \
				and e.at.all(func(v: Variant) -> bool: return v is int or v is float):
			var copy: Dictionary = e.duplicate(true)
			copy.at = [int(e.at[0]), int(e.at[1]), int(e.at[2])]
			entries.append(copy)


## The entries inside a box of cells (end not included), counted from its low corner.
func cut_out(from: Vector3i, end: Vector3i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in entries:
		var at := Vector3i(e.at[0], e.at[1], e.at[2])
		if at == at.clamp(from, end - Vector3i.ONE):
			var copy := e.duplicate(true)
			copy.at = [at.x - from.x, at.y - from.y, at.z - from.z]
			out.append(copy)
	return out


## Adds copied entries, turned like QuarterTurn.cell and then moved. They replace what
## is anchored on the same cells.
func stamp(copies: Array[Dictionary], turn: int, by: Vector3i) -> void:
	for e in copies:
		var copy := e.duplicate(true)
		var x: int = e.at[0]
		var z: int = e.at[2]
		for i in posmod(turn, 4):
			var old_x := x
			x = -z - 1
			z = old_x
		copy.at = [x + by.x, e.at[1] + by.y, z + by.z]
		for i in range(entries.size() - 1, -1, -1):
			if entries[i].at == copy.at:
				entries.remove_at(i)
		entries.append(copy)
