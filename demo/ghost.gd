## Preview of what a click will do: boxes, a turned piece, a decor model or a whole
## building. Green goes, red doesn't.
class_name Ghost
extends Node3D

var _tinted := ShaderMaterial.new()
var _tinted_mesh := ShaderMaterial.new()
var _boxes := MultiMeshInstance3D.new()
var _mesh := MeshInstance3D.new()
var _decor := Node3D.new()
var _decor_type := ""


func _init() -> void:
	_tinted.shader = preload("shaders/ghost.gdshader")
	_tinted_mesh.shader = preload("shaders/ghost_mesh.gdshader")
	_boxes.multimesh = MultiMesh.new()
	_boxes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_boxes.multimesh.mesh = BoxMesh.new()
	_boxes.material_override = _tinted
	_mesh.material_override = _tinted_mesh
	for node: Node3D in [_boxes, _mesh, _decor]:
		add_child(node)
	clear()


func clear() -> void:
	for node: Node3D in [_boxes, _mesh, _decor]:
		node.visible = false


func _show(node: Node3D, ok: bool) -> void:
	clear()
	node.visible = true
	_tinted.set_shader_parameter("tint", Color(0.2, 1, 0.6, 0.45) if ok else Color(1, 0.25, 0.2, 0.5))


func show_boxes(boxes: Array[AABB], ok: bool) -> void:
	var many := _boxes.multimesh
	many.instance_count = boxes.size()
	for i in boxes.size():
		many.set_instance_transform(i, Transform3D(Basis.from_scale(boxes[i].size), boxes[i].get_center()))
	_show(_boxes, ok)


func show_box(box: AABB, ok: bool) -> void:
	show_boxes([box], ok)


func show_piece(p: BuildWorld.PieceNode, ok: bool) -> void:
	show_turned(p.at.basis, p.pos, p.size, ok)


func show_pieces(pieces: Array[SupportGraph.PieceNode], ok: bool) -> void:
	_boxes.multimesh.instance_count = pieces.size()
	for i in pieces.size():
		_boxes.multimesh.set_instance_transform(i, pieces[i].at.scaled_local(pieces[i].size))
	_show(_boxes, ok)


func show_turned(turn: Basis, centre: Vector3, size: Vector3, ok: bool) -> void:
	_boxes.multimesh.instance_count = 1
	_boxes.multimesh.set_instance_transform(0, Transform3D(turn, centre).scaled_local(size))
	_show(_boxes, ok)


func show_decor(type: String, pos: Vector3, yaw: float, ok: bool, face := "") -> void:
	type = PropRenderer.look_of(type, face)
	if _decor_type != type:
		_decor_type = type
		PropRenderer.fill(_decor, type, _tinted)
	_decor.transform = DecorShape.place(pos, yaw)
	_show(_decor, ok)


## Moving a mesh costs nothing but the position.
func show_mesh(mesh: Mesh, at: Vector3, ok: bool) -> void:
	_mesh.mesh = mesh
	_mesh.position = at
	_show(_mesh, ok)
	_tinted_mesh.set_shader_parameter("tint", Color(0.35, 1, 0.7, 0.65) if ok else Color(1, 0.35, 0.3, 0.65))
