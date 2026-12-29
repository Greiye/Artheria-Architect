# Draws hidden rooms as dark blocks until they are revealed. One mesh per hidden room,
# built only when the rooms change; a revealed one fades out and costs nothing after.
class_name HiddenRoomView
extends Node3D

const C := 0.5
const INSET := 0.12 ## sides stand back from the wall's middle, clear of a shut door
const FADE := 0.5

var _material := ShaderMaterial.new()
var _covers := {} # Rooms.Room -> MeshInstance3D


func _init() -> void:
	_material.shader = preload("res://demo/shaders/hidden_room.gdshader")


func set_cut(hide_above_y: float) -> void:
	_material.set_shader_parameter("cut_y", hide_above_y)


## heights: room -> metres from its floor to its ceiling.
func sync(hidden: HiddenRooms, heights: Dictionary) -> void:
	for old: MeshInstance3D in _covers.values():
		old.queue_free()
	_covers.clear()
	for room in hidden.rooms:
		if hidden.is_revealed(room):
			continue
		var cover := MeshInstance3D.new()
		cover.mesh = mesh_of(room, heights.get(room, 2.5))
		cover.material_override = _material
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cover)
		_covers[room] = cover


func reveal(room: Rooms.Room) -> void:
	var cover: MeshInstance3D = _covers.get(room)
	if cover == null:
		return
	_covers.erase(room)
	var fade := cover.create_tween()
	fade.tween_method(func(v: float) -> void: cover.set_instance_shader_parameter("shown", v), 1.0, 0.0, FADE)
	fade.tween_callback(cover.queue_free)


## Top and outer sides; the floor is never seen from below. Clockwise, as Godot wants.
static func mesh_of(room: Rooms.Room, height: float) -> ArrayMesh:
	var low := room.floor_y + 0.01
	var top := room.floor_y + height
	var inside := {}
	for c in room.cells:
		inside[c] = true
	var points := PackedVector3Array()
	for c in room.cells:
		var x0 := c.x * C
		var z0 := c.y * C
		var x1 := x0 + C
		var z1 := z0 + C
		if not inside.has(c + Vector2i.LEFT): # one strip per row of cells
			var end := c
			while inside.has(end + Vector2i.RIGHT):
				end += Vector2i.RIGHT
			var far := (end.x + 1) * C
			_quad(points, Vector3(x0, top, z0), Vector3(far, top, z0), Vector3(far, top, z1), Vector3(x0, top, z1))
			_side(points, Vector2(x0 + INSET, z0), Vector2(x0 + INSET, z1), low, top)
		if not inside.has(c + Vector2i.RIGHT):
			_side(points, Vector2(x1 - INSET, z1), Vector2(x1 - INSET, z0), low, top)
		if not inside.has(c + Vector2i.UP):
			_side(points, Vector2(x1, z0 + INSET), Vector2(x0, z0 + INSET), low, top)
		if not inside.has(c + Vector2i.DOWN):
			_side(points, Vector2(x0, z1 - INSET), Vector2(x1, z1 - INSET), low, top)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# From a to b as seen from outside, left to right.
static func _side(points: PackedVector3Array, a: Vector2, b: Vector2, low: float, top: float) -> void:
	_quad(points, Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(b.x, low, b.y), Vector3(a.x, low, a.y))


static func _quad(points: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	points.append_array(PackedVector3Array([a, b, c, a, c, d]))
