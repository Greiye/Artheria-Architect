# Draws hidden rooms as dark blocks until they are revealed. One mesh per hidden room,
# built only when the rooms change; a revealed one fades out and costs nothing after.
class_name HiddenRoomView
extends Node3D

const C := Catalog.CELL
const INSET := 0.12 ## sides stand back from the wall's middle, clear of a shut door
const LAP := 0.01 ## strips overlap, or the wall between two covers glints through
const FADE := 0.5
const OPEN_SKY := 3.0 ## cover height where there is no ceiling

var _material := ShaderMaterial.new()
var _cut := INF
var _covers := {} # Rooms.Room -> MeshInstance3D


func _init() -> void:
	_material.shader = preload("res://demo/shaders/hidden_room.gdshader")


## Walls down: the shader lowers the covers to the cut, but not those of storeys above.
func set_cut(hide_above_y: float) -> void:
	_cut = hide_above_y
	for room: Rooms.Room in _covers:
		_covers[room].visible = room.floor_y < _cut


## all: every room found, hidden or not.
func sync(hidden: HiddenRooms, all: Array[Rooms.Room]) -> void:
	clear()
	for room in hidden.rooms:
		if hidden.is_revealed(room):
			continue
		var cover := MeshInstance3D.new()
		cover.mesh = mesh_of(room, all)
		cover.material_override = _material
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cover.visible = room.floor_y < _cut
		add_child(cover)
		_covers[room] = cover


func reveal(room: Rooms.Room) -> void:
	var cover: MeshInstance3D = _covers.get(room)
	if cover == null:
		return
	_covers.erase(room)
	if not cover.is_inside_tree():
		cover.queue_free()
		return
	var fade := cover.create_tween()
	fade.tween_method(func(v: float) -> void: cover.set_instance_shader_parameter("shown", v), 1.0, 0.0, FADE)
	fade.tween_callback(cover.queue_free)


func clear() -> void:
	for cover: MeshInstance3D in _covers.values():
		cover.queue_free()
	_covers.clear()


func count() -> int:
	return _covers.size()


## Reaches the ceiling over every column, so nothing shows above it under a sloped roof.
## Tops and sides only: the floor is never seen from below. Clockwise, as Godot wants.
## all: the rooms it must not reach into, up a stair hole.
static func mesh_of(room: Rooms.Room, all: Array[Rooms.Room] = []) -> ArrayMesh:
	var low := room.floor_y + 0.01
	var tops := {}
	for i in room.space.size():
		var ceiling := room.ceilings[i]
		tops[room.space[i]] = ceiling if is_finite(ceiling) else room.floor_y + OPEN_SKY
	for other in all:
		if other.floor_y > room.floor_y:
			for c in other.space:
				if tops.get(c, -INF) > other.floor_y:
					tops[c] = other.floor_y
	var points := PackedVector3Array()
	for c: Vector2i in tops:
		var top: float = tops[c]
		var x0 := c.x * C
		var z0 := c.y * C
		var x1 := x0 + C
		var z1 := z0 + C
		if tops.get(c + Vector2i.LEFT) != top: # one strip per row of equal height
			var end := c
			while tops.get(end + Vector2i.RIGHT) == top:
				end += Vector2i.RIGHT
			var far := (end.x + 1) * C
			_quad(points, Vector3(x0 - LAP, top, z0 - LAP), Vector3(far + LAP, top, z0 - LAP),
					Vector3(far + LAP, top, z1 + LAP), Vector3(x0 - LAP, top, z1 + LAP))
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var beside: float = tops.get(c + way, -INF)
			if beside >= top:
				continue
			# A step down to a lower part of the room, or the edge of it.
			var inset := INSET if beside == -INF else 0.0
			var from := maxf(low, beside)
			match way:
				Vector2i.LEFT: _side(points, Vector2(x0 + inset, z0), Vector2(x0 + inset, z1), from, top)
				Vector2i.RIGHT: _side(points, Vector2(x1 - inset, z1), Vector2(x1 - inset, z0), from, top)
				Vector2i.UP: _side(points, Vector2(x1, z0 + inset), Vector2(x0, z0 + inset), from, top)
				Vector2i.DOWN: _side(points, Vector2(x0, z1 - inset), Vector2(x1, z1 - inset), from, top)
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
