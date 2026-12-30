# Hidden rooms: which doors reveal them, and which have been revealed. No Node types.
# A room marked hidden stays covered until a machine door in its walls starts to open,
# and stays revealed until play starts over. Doors are found by where they stand, so
# there is nothing to link.
class_name HiddenRooms
extends RefCounted

const KEY := "hidden" ## in RoomSettings
const DOORS: Array[String] = ["mech_door", "mech_portcullis"]
const C := Catalog.CELL
const OPEN := 0.02 ## openness from which one can see in
## How far in front of and behind a door its rooms start: thin walls, then block walls.
const STEPS: Array[float] = [0.3, 0.55, 0.8]

var rooms: Array[Rooms.Room] = [] ## the hidden ones
var doors := {} ## door id -> Array[Rooms.Room], hidden ones only

var carriers := {} ## the same for a bearing or piston that carries part of its walls

var _anchor := {} # room -> Vector3i
var _revealed := {} # anchors


## After each detection or change of settings. Rooms already revealed stay so.
func update(all: Array[Rooms.Room], settings: RoomSettings, decor: Array, structures: Array = []) -> void:
	rooms.clear()
	doors.clear()
	carriers.clear()
	_anchor.clear()
	for room in all:
		if settings.get_value(room, KEY, false) == true:
			rooms.append(room)
			_anchor[room] = settings.anchor(room)
	if rooms.is_empty():
		return
	for d: Variant in decor:
		if DOORS.has(DecorShape.type_of(d)):
			var beside := rooms_beside(d, rooms)
			if not beside.is_empty():
				doors[DecorShape.id_of(d)] = beside
	for s: Structure in structures:
		var beside := rooms.filter(_walls_in.bind(s))
		if not beside.is_empty():
			carriers[s.mover] = beside


## Do carried blocks or walls stand beside this room, at the height of a body?
static func _walls_in(room: Rooms.Room, s: Structure) -> bool:
	var inside := {}
	for c in room.space:
		inside[c] = true
	for k in s.nodes:
		if NodeKey.is_piece(k):
			continue
		var at: Vector3i
		var beside: Array[Vector2i]
		if k < 0:
			var w := NodeKey.wall_of(k)
			at = Vector3i(w.x, w.y, w.z)
			beside = [Vector2i.ZERO, Vector2i(0, -1) if w.w == 0 else Vector2i(-1, 0)]
		else:
			at = NodeKey.cell_of(k)
			beside = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		if at.y * C < room.floor_y - 0.1 or at.y * C > room.floor_y + 1.6:
			continue
		for d in beside:
			if inside.has(Vector2i(at.x, at.z) + d):
				return true
	return false


## The rooms a door leads to: none, one or two.
static func rooms_beside(door: Dictionary, among: Array[Rooms.Room]) -> Array[Rooms.Room]:
	var out: Array[Rooms.Room] = []
	var pos := DecorShape.pos_of(door)
	var yaw := DecorShape.yaw_of(door)
	for side: float in [1.0, -1.0]:
		var found: Rooms.Room = null
		for step in STEPS:
			var cell := Vector2i(floori((pos.x + sin(yaw) * side * step) / C),
				floori((pos.z + cos(yaw) * side * step) / C))
			for room in among:
				if absf(room.floor_y - pos.y) < 0.6 and room.cells.has(cell):
					found = room
					break
			if found != null:
				break
		if found != null and not out.has(found):
			out.append(found)
	return out


func doors_of(room: Rooms.Room) -> Array[int]:
	var out: Array[int] = []
	for id: int in doors:
		if doors[id].has(room):
			out.append(id)
	for id: int in carriers:
		if carriers[id].has(room):
			out.append(id)
	return out


## Tell it how far a door is open. Returns the rooms that this reveals.
func door_at(id: int, openness: float) -> Array[Rooms.Room]:
	var out: Array[Rooms.Room] = []
	if openness < OPEN:
		return out
	for room: Rooms.Room in doors.get(id, carriers.get(id, [])):
		if not is_revealed(room):
			_revealed[_anchor[room]] = true
			out.append(room)
	return out


func is_revealed(room: Rooms.Room) -> bool:
	return _revealed.has(_anchor.get(room))


## Is this inside a room that is still hidden? Covers end at the walls-down cut, and
## what stands higher would show above them.
func covers_point(pos: Vector3) -> bool:
	return _covered_room(pos) != null


func _covered_room(pos: Vector3) -> Rooms.Room:
	var cell := Vector2i(floori(pos.x / C), floori(pos.z / C))
	for room in rooms:
		if pos.y > room.floor_y - 0.3 and not is_revealed(room):
			var i := room.space.find(cell)
			if i >= 0 and pos.y < room.ceilings[i]:
				return room
	return null


## The player is here, perhaps through a window or a hole. Returns the room that this
## reveals, or null.
func enter(pos: Vector3) -> Rooms.Room:
	var room := _covered_room(pos)
	if room != null:
		_revealed[_anchor[room]] = true
	return room


## The same for a machine part. A door shows as long as one side of it does.
func covers_part(decor: Dictionary) -> bool:
	var id := DecorShape.id_of(decor)
	if doors.has(id):
		return doors[id].size() == 2 and not doors[id].any(is_revealed)
	return covers_point(DecorShape.pos_of(decor))


## Cover everything again, when play starts.
func reset() -> void:
	_revealed.clear()


## Adds the settings to the items of Rooms.to_json(), which come in the same order, and
## to hidden ones the ids of the doors that reveal them.
func add_to_export(items: Array, all: Array[Rooms.Room], settings: RoomSettings) -> void:
	for i in items.size():
		items[i].merge(settings.all_of(all[i]))
		if rooms.has(all[i]):
			items[i].doors = doors_of(all[i])
