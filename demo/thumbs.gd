## Pictures of the furnishings for their buttons: each is drawn once, from its own model.
class_name Thumbs
extends SubViewport

const PIXELS := 128
const FROM := Vector3(0.55, 0.45, 1.0)

static var _done: Dictionary[String, Texture2D] = {}

var _wanted: Array = []  # [id, its button]
var _holder := Node3D.new()
var _camera := Camera3D.new()
var _busy := false


func _init() -> void:
	size = Vector2i(PIXELS, PIXELS)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 1.15
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.ambient_light_energy = 0.6
	_camera.environment = env
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	for node: Node in [_holder, sun, _camera]:
		add_child(node)


func want(id: String, button: Button) -> void:
	if _done.has(id):
		button.icon = _done[id]
	elif DisplayServer.get_name() != "headless":
		_wanted.append([id, button])
		_work()


func forget() -> void:
	_wanted.clear()


func _work() -> void:
	if _busy:
		return
	_busy = true
	while not _wanted.is_empty():
		var next: Array = _wanted.pop_front()
		if not _done.has(next[0]):
			_pose(next[0])
			render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			_done[next[0]] = ImageTexture.create_from_image(get_texture().get_image())
		if is_instance_valid(next[1]):
			next[1].icon = _done[next[0]]
	_busy = false


func _pose(id: String) -> void:
	for child in _holder.get_children():
		child.free()
	PropRenderer.fill(_holder, id)
	var box := AABB()
	for node: MeshInstance3D in _holder.get_children():
		var b := node.transform * node.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	var mid := box.get_center()
	_camera.look_at_from_position(mid + FROM.normalized() * (box.size.length() + 1.0), mid)
	var reach := 0.0
	for i in 8:
		var p := _camera.basis.inverse() * (box.get_endpoint(i) - mid)
		reach = maxf(reach, maxf(absf(p.x), absf(p.y)))
	_camera.size = reach * 2.12
	_camera.far = box.size.length() * 3.0 + 5.0
