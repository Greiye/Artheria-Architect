# Draws the light and fog of the rooms that have a mood.
# Light: a reflection probe used only for its ambient colour. It takes the place of the
# sky's light inside its box, stops at the walls and is no lamp, so there is no shadow to
# pay for. Fog: a box with one calculation per pixel (room_fog.gdshader).
class_name RoomMoodView
extends Node3D

## Godot keeps 64 probes (rendering/reflections/reflection_atlas/reflection_count).
const MOST := 64
## Boxes end in the middle of a thin wall, and this far into blocks.
const GROW := 0.03

static var _cube: BoxMesh

var _drawn := {} # key of shape and mood -> Array[Node3D]
var _of := {} # Rooms.Room -> its key
var _cost := {} # key -> boxes
var _cut := INF
var _boxes := 0


func set_cut(hide_above_y: float) -> void:
	_cut = hide_above_y
	for nodes: Array in _drawn.values():
		for n: Node3D in nodes:
			if n is MeshInstance3D:
				n.material_override.set_shader_parameter("cut_y", minf(_cut, 1e6))


## After each detection. Rooms are new objects each time, but one with the same shape
## and mood keeps its boxes. near: when there are too many, rooms close to it win.
func sync(rooms: Array[Rooms.Room], settings: RoomSettings, near := Vector3.ZERO) -> void:
	var moody: Array[Rooms.Room] = []
	var moods := {}
	var keep := {}
	for room in rooms:
		if settings.get_value(room, RoomMood.KEY) != null:
			moody.append(room)
			moods[room] = RoomMood.clean(settings.get_value(room, RoomMood.KEY))
			keep[_key(room, moods[room])] = true
	for key: int in _drawn.keys():
		if not keep.has(key):
			_drop(key)
	_of.clear()
	if _drawn.size() < keep.size():
		var far := {}
		for room in moody:
			far[room] = room.cells[0].distance_squared_to(Vector2i(roundi(near.x / RoomMood.C), roundi(near.z / RoomMood.C)))
		moody.sort_custom(func(a: Rooms.Room, b: Rooms.Room) -> bool: return far[a] < far[b])
	for room in moody:
		_draw_room(room, moods[room])


## One room, also while a slider moves.
func show_mood(room: Rooms.Room, mood: Dictionary) -> void:
	if _of.has(room):
		_drop(_of[room])
		_of.erase(room)
	_draw_room(room, mood)


static func _key(room: Rooms.Room, mood: Dictionary) -> int:
	return hash([room.floor_y, room.space, room.ceilings, mood])


func _draw_room(room: Rooms.Room, mood: Dictionary) -> void:
	if not (mood.has("light") or mood.has("fog")):
		return
	var key := _key(room, mood)
	if not _drawn.has(key):
		var boxes := RoomMood.boxes(room)
		if _boxes + boxes.size() > MOST:
			return
		_boxes += boxes.size()
		_cost[key] = boxes.size()
		var nodes: Array[Node3D] = []
		for box in boxes:
			if mood.has("light"):
				nodes.append(_light(box.grow(GROW), mood))
			if mood.has("fog") and mood.thick > 0.0:
				nodes.append(_fog(box, mood))
		for n in nodes:
			add_child(n)
		_drawn[key] = nodes
	_of[room] = key


func _drop(key: int) -> void:
	for n: Node3D in _drawn.get(key, []):
		n.queue_free()
	_drawn.erase(key)
	_boxes -= _cost.get(key, 0)
	_cost.erase(key)


static func _light(box: AABB, mood: Dictionary) -> ReflectionProbe:
	var p := ReflectionProbe.new()
	p.position = box.get_center()
	p.size = box.size
	p.interior = true
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.ambient_color = Color(mood.light)
	p.ambient_color_energy = mood.bright
	p.blend_distance = 0.0
	p.cull_mask = 0 # draws nothing into it
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	return p


func _fog(box: AABB, mood: Dictionary) -> MeshInstance3D:
	if _cube == null:
		_cube = BoxMesh.new()
	var m := MeshInstance3D.new()
	m.mesh = _cube
	m.position = box.get_center()
	m.scale = box.size
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://demo/shaders/room_fog.gdshader")
	mat.set_shader_parameter("box_min", box.position)
	mat.set_shader_parameter("box_max", box.end)
	mat.set_shader_parameter("tint", Color(mood.fog))
	mat.set_shader_parameter("density", mood.thick)
	mat.set_shader_parameter("height", mood.height)
	mat.set_shader_parameter("cut_y", minf(_cut, 1e6))
	m.material_override = mat
	return m
