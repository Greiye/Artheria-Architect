## Pictures of the tools for their buttons: each is drawn once, from the real thing, by
## what draws it in the building. Tools that place nothing have a line icon.
class_name Thumbs
extends SubViewport

const Kind := BuildTools.Kind
const PIXELS := 128
const FROM := Vector3(0.55, 0.45, 1.0)
## Under the ground, where neither lowered walls nor the cutaway reach: their shaders go
## by the place in the world, and take this for a part of the building.
const PLACE := Vector3(0, -512, 0)
const HOUSE_NUMBER := 1
const MODELS := [Kind.WALL, Kind.ROOM, Kind.FLOOR, Kind.PIECE, Kind.STAMP, Kind.DECOR, Kind.PART, Kind.ROOF, Kind.BLUEPRINT, Kind.HOUSE, Kind.TOWER]

## What a piece is shown in when it isn't wood.
const SHAPES_IN := {"round": "stone", "buttress": "stone", "arch": "stone", "chimney": "brick", "dormer": "tile", "spire": "slate", "grate": "iron"}

static var _done: Dictionary[String, Texture2D] = {}

var blueprints: BlueprintFolder

var _wanted: Array = []  # [kind, id, its button]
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
	_holder.position = PLACE
	for node: Node in [_holder, sun, _camera]:
		add_child(node)


func want(kind: Kind, id: String, button: Button) -> void:
	var name := _name(kind, id)
	if _done.has(name):
		button.icon = _done[name]
	elif not kind in MODELS:
		button.icon = ToolIcons.of(Terrain.LAYERS[int(id)].color if id.begins_with("paint") and kind == Kind.TERRAIN else id)
	elif DisplayServer.get_name() != "headless":
		_wanted.append([kind, id, button])
		_work()


func forget() -> void:
	_wanted.clear()


## A blueprint is made anew when it changes, under the same name.
func _name(kind: Kind, id: String) -> String:
	var name := UiPrefs.key(kind, id)
	if kind == Kind.BLUEPRINT and blueprints.items.has(id):
		name += " %d" % blueprints.items[id].get_instance_id()
	return name


func _work() -> void:
	if _busy:
		return
	_busy = true
	while not _wanted.is_empty():
		var next: Array = _wanted.pop_front()
		if not is_instance_valid(next[2]):
			continue
		var name := _name(next[0], next[1])
		if not _done.has(name):
			if not _pose(next[0], next[1]):
				continue
			render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			_done[name] = ImageTexture.create_from_image(get_texture().get_image())
		if is_instance_valid(next[2]):
			next[2].icon = _done[name]
	for child in _holder.get_children():
		child.queue_free()
	_busy = false


## False when there is nothing to see.
func _pose(kind: Kind, id: String) -> bool:
	for child in _holder.get_children():
		child.free()
	if kind == Kind.DECOR:
		var model := Node3D.new()
		_holder.add_child(model)
		PropRenderer.fill(model, id)
	else:
		_build(sample(kind, id))
	var box := AABB()
	for node: GeometryInstance3D in _holder.find_children("*", "GeometryInstance3D", true, false):
		if node is CPUParticles3D or node is Label3D or not node.is_visible_in_tree():
			continue
		var b := node.global_transform * node.get_aabb()
		if b.size != Vector3.ZERO:
			box = b if box.size == Vector3.ZERO else box.merge(b)
	if box.size == Vector3.ZERO:
		return false
	var mid := box.get_center()
	_camera.look_at_from_position(mid + FROM.normalized() * (box.size.length() + 1.0), mid)
	var reach := 0.0
	for i in 8:
		var p := _camera.basis.inverse() * (box.get_endpoint(i) - mid)
		reach = maxf(reach, maxf(absf(p.x), absf(p.y)))
	_camera.size = reach * 2.12
	_camera.far = box.size.length() * 3.0 + 5.0
	return true


func _build(world: BuildWorld) -> void:
	if world == null:
		return
	var chunks := ChunkRenderer.new()
	var roofs := RoofRenderer.new()
	var props := PropRenderer.new()
	for node: Node3D in [chunks, roofs, props]:
		_holder.add_child(node)
	chunks.sync(world, INF)
	roofs.sync(world, false)
	props.sync(world)
	if world.decor.any(func(d: Variant) -> bool: return MachineCatalog.def_of(d) != null):
		var works := MachineWorks.new()
		_holder.add_child(works)
		works.set_up(world)


## A small world with just what the tool places.
func sample(kind: Kind, id: String) -> BuildWorld:
	var w := BuildWorld.new()
	match kind:
		Kind.WALL:
			_fill(w, BuilderOps.wall_run_keys(0, 0, 5, 0, 0, 6, true), "plaster")
		Kind.ROOM:
			_fill(w, BuilderOps.room_keys(0, 0, 8, 7, 0, 4, true), "plaster")
		Kind.FLOOR:
			var side: int = FloorDrag.BLOCKS.get(id, 6)
			for x in side:
				for z in side:
					w.raw_set(NodeKey.cell(x, 0, z), BuildWorld.CellNode.new("wood"))
		Kind.STAMP:
			_fill(w, BuilderOps.stamp_keys(BuilderCatalog.stamps[id], Vector3i.ZERO, 0), "stone")
		Kind.PIECE:
			w.raw_set(NodeKey.piece(1), BuildWorld.PieceNode.new(id, _material_of(id), Vector3.ZERO))
		Kind.TOWER when TowerTool.SWAP.has(id):
			w.raw_set(NodeKey.piece(1), BuildWorld.PieceNode.new("round6" + id, "stone", Vector3.ZERO))
		Kind.TOWER:
			var width := id.to_int()
			var plan := RoundTower.tower(width, "stone", Vector3.ZERO, 3, true) if id.begins_with("tower") \
					else RoundTower.corner(width, "stone", Vector3.ZERO, 3, 0)
			for i in plan.panels.size():
				w.raw_set(NodeKey.piece(i + 1), plan.panels[i])
		Kind.ROOF:
			_fill(w, BuilderOps.room_keys(0, 0, 10, 8, 0, 4, true), "plaster")
			w.roofs = [RoofDef.make(id == "hip", Rect2(0, 0, 5, 4), 2, 45).to_json()]
		Kind.PART:
			w.decor = [part(id)]
		Kind.BLUEPRINT:
			var b := blueprints.find(id)
			return null if b == null else b.turn(0).world
		Kind.HOUSE:
			return HouseGen.make(id, HouseGen.SIZES.Medium, 2, HOUSE_NUMBER).turn(0).world
	return w


static func _material_of(piece: String) -> String:
	for start: String in SHAPES_IN:
		if piece.begins_with(start):
			return SHAPES_IN[start]
	return "wood"


static func _fill(w: BuildWorld, keys: Array[int], mat: String) -> void:
	for k in keys:
		w.raw_set(k, BuildWorld.WallNode.new(mat) if k < 0 else BuildWorld.CellNode.new(mat))


## A machine part's entry, on the surface it is mostly used on, its front to the camera.
static func part(id: String) -> Dictionary:
	var def := MachineCatalog.parts[id]
	var d: Dictionary
	if RotationParts.is_part(id):
		d = RotationParts.json(id, Vector3.UP if id == FlowParts.HOSE else Vector3.ZERO, Vector3.BACK)  # a hose hangs down to the ground
	elif def.kind == MachineCatalog.Kind.FLOW:
		d = FlowParts.json(id, Vector3.ZERO)
	elif def.floor_only or def.size.y < 0.3 and def.size.x > 0.4:
		d = MachineCatalog.part_json(id, Vector3.ZERO, 0)
	else:
		d = MachineCatalog.face_json(id, Vector3.ZERO, "wall", 0)
	d.id = 1
	return d
