## Draws the light and fog of the rooms that have a mood.
## Light: a reflection probe used only for its ambient colour. It takes the place of the
## sky's light inside its box, stops at the walls and is no lamp, so there is no shadow to
## pay for. Fog: a box with one calculation per pixel (room_fog.gdshader).
class_name RoomMoodView
extends Node3D

## Godot keeps 64 probes (rendering/reflections/reflection_atlas/reflection_count).
const MOST := 64
## Light boxes end in the middle of a thin wall, and this far into blocks.
const GROW := 0.03
## Godot prepares new probes over several frames. Old ones stay this long, so that a room
## doesn't go dark while a wall moves. Seconds.
const LINGER := 1.0


class Drawn:
	var boxes: Array[AABB]
	var lights: Array[ReflectionProbe] = []
	var fogs: Array[MeshInstance3D] = []


var _cube := BoxMesh.new()
var _drawn: Dictionary[int, Drawn] = {}  # shape of the room -> what it shows
var _boxes := 0


## After each detection. Rooms are new objects each time, but one that kept its shape
## keeps its boxes. near: when there are too many, rooms close to it win.
func sync(rooms: Array[Rooms.Room], settings: RoomSettings, near := Vector3.ZERO) -> void:
	var moody: Array[Array] = []  # [distance, room, mood, shape]
	var keep := {}
	for room in rooms:
		var mood := RoomMood.clean(settings.get_value(room, RoomMood.KEY))
		if mood.has("light") or mood.has("fog"):
			var middle := Vector3(room.cells[0].x * RoomMood.C, room.floor_y, room.cells[0].y * RoomMood.C)
			var shape := _shape(room)
			moody.append([middle.distance_squared_to(near), room, mood, shape])
			keep[shape] = true
	for shape: int in _drawn.keys():
		if not keep.has(shape):
			_drop(shape, LINGER if keep.size() >= _drawn.size() else 0.0)
	moody.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for m in moody:
		_draw_room(m[1], m[2], m[3])


## Fog over a room that is cut open would hang in the air.
func apply_cut(cut: Cutaway) -> void:
	for d: Drawn in _drawn.values():
		for f in d.fogs:
			f.visible = not cut.is_above(f.position)


func clear() -> void:
	for shape: int in _drawn.keys():
		_drop(shape)


## One room, also while a slider moves.
func show_mood(room: Rooms.Room, mood: Dictionary) -> void:
	_draw_room(room, mood, _shape(room))


static func _shape(room: Rooms.Room) -> int:
	return hash([room.floor_y, room.space, room.ceilings])


func _draw_room(room: Rooms.Room, mood: Dictionary, shape: int) -> void:
	var has_fog: bool = mood.has("fog") and mood.thick > 0.0
	if not (mood.has("light") or has_fog):
		_drop(shape)
		return
	var d: Drawn = _drawn.get(shape)
	if d == null:
		d = Drawn.new()
		d.boxes = RoomMood.boxes(room)
		if _boxes + d.boxes.size() > MOST:
			return
		_boxes += d.boxes.size()
		_drawn[shape] = d
	if mood.has("light") != not d.lights.is_empty():
		_free(d.lights)
		if mood.has("light"):
			for box in d.boxes:
				d.lights.append(_light(box.grow(GROW)))
				add_child(d.lights[-1])
	for p in d.lights:
		p.ambient_color = Color(mood.light)
		p.ambient_color_energy = mood.bright
	if has_fog != not d.fogs.is_empty():
		_free(d.fogs)
		if has_fog:
			for box in d.boxes:
				d.fogs.append(_fog(box))
				add_child(d.fogs[-1])
	for f in d.fogs:
		var mat: ShaderMaterial = f.material_override
		mat.set_shader_parameter("tint", Color(mood.fog))
		mat.set_shader_parameter("density", mood.thick)
		mat.set_shader_parameter("height", mood.height)


func _drop(shape: int, linger := 0.0) -> void:
	var d: Drawn = _drawn.get(shape)
	if d == null:
		return
	_drawn.erase(shape)
	_boxes -= d.boxes.size()
	_free(d.fogs)
	if linger > 0.0 and is_inside_tree():
		var lights := d.lights
		create_tween().tween_callback(func() -> void: _free(lights)).set_delay(linger)
	else:
		_free(d.lights)


static func _free(nodes: Array) -> void:
	for n: Node in nodes:
		n.queue_free()
	nodes.clear()


static func _light(box: AABB) -> ReflectionProbe:
	var p := ReflectionProbe.new()
	p.position = box.get_center()
	p.size = box.size
	p.interior = true
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.blend_distance = 0.0
	p.cull_mask = 0  # draws nothing into it
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	return p


func _fog(box: AABB) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _cube
	m.position = box.get_center()
	m.scale = box.size
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://demo/shaders/room_fog.gdshader")
	mat.set_shader_parameter("box_min", box.position)
	mat.set_shader_parameter("box_max", box.end)
	m.material_override = mat
	return m
