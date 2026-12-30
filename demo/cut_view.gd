## The automatic cutaway in the editor: follows the camera from room to room and tells
## the shaders. Turning the camera sets one shader value, another room a small texture;
## no mesh is built again.
class_name CutView
extends Node

## Another room, or none, is cut open.
signal room_changed
## What Cutaway.hides says may have changed: the eye moved or the room did.
signal moved

## Do the materials have the shaders with the cutaway?
static var dressed := false
static var _variants := {}  # shader -> [plain, with the cutaway]

var cut := Cutaway.new()
var on := false:
	set(value):
		on = value
		_dress()
		update()

var _m: Main
var _by_column := {}
var _map: ImageTexture


func _init(main: Main) -> void:
	_m = main


func _ready() -> void:
	_m.rooms.changed.connect(_rooms_changed)


func _process(_delta: float) -> void:
	if on:
		update()


## Every room is a new object after an edit, also one that looks the same.
func _rooms_changed() -> void:
	_by_column = {}
	if on:
		if _m.rooms.rooms == null:
			_look_into(null)
		else:
			_open(RoomPanel.same_room(cut.room, _m.rooms.rooms.list))
			update(true)


## Look again where the camera is. Cheap when nothing moved.
func update(again := false) -> void:
	var found := _m.rooms.rooms
	var room: Rooms.Room = null
	if on and not _m.walls_down and found != null:
		if _by_column.is_empty():
			_by_column = RoomMood.index(found.list)
		room = Cutaway.pick(_by_column, _m.player.position + Vector3.UP if _m.player.playing else _m.camera.target, cut)
	var eye := _m.camera.global_position
	if room != cut.room or again:
		cut.eye = eye
		RenderingServer.global_shader_parameter_set("cutaway_eye", eye)
		_look_into(room)
	elif room != null and eye != cut.eye:
		cut.eye = eye
		RenderingServer.global_shader_parameter_set("cutaway_eye", eye)
		moved.emit()


func _open(room: Rooms.Room) -> void:
	if room == null:
		cut.look_into(null)
		return
	var stairs: Array[AABB] = []
	for p: BuildWorld.PieceNode in _m.world.pieces.values():
		if Catalog.pieces[p.def_id].kind == "stairs":
			stairs.append(p.box)
	cut.look_into(room, _m.rooms.rooms.list, stairs)


func _look_into(room: Rooms.Room) -> void:
	_open(room)
	if room != null:
		_map = ImageTexture.create_from_image(Image.create_from_data(cut.size.x, cut.size.y, false, Image.FORMAT_RGBAF,
				cut.columns.to_byte_array()))
		RenderingServer.global_shader_parameter_set("cutaway_map", _map)
		RenderingServer.global_shader_parameter_set("cutaway_height", Vector2(cut.floor_y, cut.top))
	RenderingServer.global_shader_parameter_set("cutaway_box", Vector4(cut.origin.x, cut.origin.y, cut.size.x, cut.size.y))
	room_changed.emit()
	moved.emit()


## Point the camera at a room.
func go_to(room: Rooms.Room) -> void:
	if on and room != null and not _m.player.playing:
		_m.camera.target = room.middle() + Vector3.UP
		_m.camera.look()


## One storey up or down. False when there is none.
func climb(way: int) -> bool:
	if _m.rooms.rooms == null:
		return false
	var y: Variant = Cutaway.next_storey(_m.rooms.rooms.list, cut.floor_y if cut.room != null else _m.camera.target.y - 1, way)
	if y == null:
		return false
	_m.camera.target.y = y + 1
	_m.camera.look()
	return true


# ---------- shaders ----------
## Only while the cutaway is on do the materials pay for it.
func _dress() -> void:
	if on == dressed:
		return
	dressed = on
	var materials: Array[ShaderMaterial] = [ChunkRenderer.material, ChunkRenderer.glass, _m.ground.material]
	materials.append_array(PropRenderer.materials())
	materials.append_array(LiquidRenderer.materials())
	for m in materials:
		m.shader = variant(m.shader, on)


## The shader with or without the cutaway. Solid ones also draw their backs, which fill
## the cut.
static func variant(shader: Shader, cutaway: bool) -> Shader:
	if not _variants.has(shader):
		var other := Shader.new()
		other.code = shader.code.replace("render_mode ", "#define CUTAWAY\nrender_mode ")
		if shader == preload("shaders/building.gdshader"):
			other.code = other.code.replace("render_mode ", "render_mode cull_disabled, ")
		_variants[shader] = [shader, other]
		_variants[other] = _variants[shader]
	return _variants[shader][int(cutaway)]
