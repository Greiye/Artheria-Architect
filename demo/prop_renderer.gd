## Placed decor, from its GLB models: one MultiMesh per model part, so every copy of
## a chair is one draw call. A missing model file falls back to a plain box.
class_name PropRenderer
extends Node3D

const ROOT := "res://assets/props/"


class Part:
	var mesh: Mesh
	var at: Transform3D
	var material: Material

	func _init(p_mesh: Mesh, p_at: Transform3D, p_material: Material) -> void:
		mesh = p_mesh
		at = p_at
		material = p_material


static var _models: Dictionary[String, Array] = {}  # by look: its parts

var _drawn: Dictionary[String, Array] = {}  # by look: a MultiMeshInstance3D per part
var _plain := MeshInstance3D.new()  # decor of other versions, as boxes
var _boxes: Array = []  # [size, transform] per solid
var _body: StaticBody3D


func _init() -> void:
	_plain.material_override = ChunkRenderer.material
	add_child(_plain)


func sync(world: BuildWorld) -> void:
	var places: Dictionary[String, Array] = {}
	_boxes.clear()
	for d: Variant in world.decor:
		var def := DecorShape.def_of(d)
		if def == null or def.model == "":
			continue
		var at := DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d))
		var look: String = look_of(d.type, DecorShape.face_of(d)) + (d.paint if d.get("paint") is String else "")
		var from := Cutaway.anchor(d)
		places.get_or_add(look, []).append([at, Color(from.x, from.y, from.z, 1)])
		for box: AABB in DecorShape.solid_boxes(d):
			_boxes.append([box.size, at.translated_local(box.get_center())])
	for type in _drawn:
		if not places.has(type):
			for node: MultiMeshInstance3D in _drawn[type]:
				node.visible = false
	for type in places:
		var parts := parts_of(type)
		if not _drawn.has(type):
			_drawn[type] = parts.map(_many)
		for i in parts.size():
			var node: MultiMeshInstance3D = _drawn[type][i]
			node.visible = true
			node.multimesh.instance_count = places[type].size()
			for j in places[type].size():
				node.multimesh.set_instance_transform(j, places[type][j][0] * parts[i].at)
				node.multimesh.set_instance_color(j, Color.WHITE)
				node.multimesh.set_instance_custom_data(j, places[type][j][1])
	var plain := MeshBuilder.build_plain_decor(world)
	_plain.mesh = null if plain.is_empty() else plain.to_mesh()
	if _body != null:
		_body.free()
		_body = null


func _many(part: Part) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = true  # white: without, custom data turns them black in OpenGL
	node.multimesh.use_custom_data = true  # what the cutaway goes by, see Cutaway.anchor
	node.multimesh.mesh = part.mesh
	node.material_override = part.material
	add_child(node)
	return node


func make_solid() -> void:
	if _body == null:
		_body = Solid.body(self)
		for b: Array in _boxes:
			Solid.box(_body, b[0], b[1])


## Replace a node's children with a decor's model.
static func fill(holder: Node3D, look: String, material: Material = null) -> void:
	for child in holder.get_children():
		child.queue_free()
	for part: Part in parts_of(look):
		var node := MeshInstance3D.new()
		node.mesh = part.mesh
		node.transform = part.at
		node.material_override = part.material if material == null else material
		holder.add_child(node)


## Add every decor's model to one mesh, for the ghost of a whole building.
static func append_models(world: BuildWorld, into: ArrayMesh) -> void:
	var tool := SurfaceTool.new()
	var any := false
	for d: Variant in world.decor:
		if MachineCatalog.def_of(d) != null:
			var box := DecorShape.bounds(d)
			if DecorShape.has_bounds(box):
				tool.append_from(_box_mesh(box), 0, Transform3D(Basis.IDENTITY, box.get_center()))
				any = true
			continue
		var def := DecorShape.def_of(d)
		if def == null or def.model == "":
			continue
		var at := DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d))
		for part: Part in parts_of(look_of(d.type, DecorShape.face_of(d))):
			for s in part.mesh.get_surface_count():
				tool.append_from(part.mesh, s, at * part.at)
				any = true
	if any:
		tool.commit(into)


static func set_textures(on: bool) -> void:
	for type in _models:
		for part: Part in _models[type]:
			part.material.set_shader_parameter("textured", float(on))


# ---------- models ----------
## Of every model loaded so far.
static func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for parts: Array in _models.values():
		for part: Part in parts:
			out.append(part.material)
	return out


## What to draw: the type, and its surface when it has a post or bracket for it.
static func look_of(type: String, face: String) -> String:
	return type if DecorShape.holder(type, face).is_empty() else type + "/" + face


## look: what look_of gives, with "#rrggbb" after it when it is painted.
static func parts_of(look: String) -> Array:
	if not _models.has(look):
		var bare := look.get_slice("#", 0)
		if bare != look:
			_models[look] = _repaint(parts_of(bare), Color.from_string(look.trim_prefix(bare), Color.WHITE))
			return _models[look]
		var type := look.get_slice("/", 0)
		var parts := _load(BuilderCatalog.decor[type]) if type == look else parts_of(type).duplicate()
		var holder := DecorShape.holder(type, look.get_slice("/", 1)) if type != look else {}
		for box: AABB in holder.get("boxes", []):
			parts.append(Part.new(_box_mesh(box), Transform3D(Basis.IDENTITY, box.get_center()),
					_material(null, null, Color.html(holder.color).srgb_to_linear())))
		_models[look] = parts
	return _models[look]


static func _repaint(parts: Array, color: Color) -> Array:
	var tiled := parts.filter(func(p: Part) -> bool:
		return p.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] != null)
	var keep := Surfaces.unpainted(tiled.map(func(p: Part) -> Mesh: return p.mesh))
	return parts.map(func(p: Part) -> Part:
		if p in tiled:
			return Part.new(Surfaces.repaint(p.mesh, color, keep, 1 / 1.8), p.at, p.material)
		var material := p.material.duplicate()
		material.set_shader_parameter("repaint", color)
		return Part.new(p.mesh, p.at, material))


static func _load(def: BuilderCatalog.DecorDef) -> Array:
	var parts := []
	var path := ROOT + def.model + ".glb"
	if ResourceLoader.exists(path):
		# A kit with an atlas.png beside its models shares that one texture.
		var atlas := ROOT + def.model.get_slice("/", 0) + "/atlas.png"
		var scene: Node = load(path).instantiate()
		_collect(scene, Transform3D(Basis.from_scale(Vector3.ONE * def.scale), Vector3.ZERO), parts,
				load(atlas) if ResourceLoader.exists(atlas) else null)
		scene.free()
	if parts.is_empty():
		push_warning("No model %s: %s is drawn as a box" % [path, def.name])
		var box := DecorShape.extent(def)
		parts.append(Part.new(_box_mesh(box), Transform3D(Basis.IDENTITY, box.get_center()),
				_material(null, null, Color.html(def.color).srgb_to_linear())))
	return parts


static func _box_mesh(box: AABB) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = box.size
	return mesh


static func _collect(node: Node, parent: Transform3D, parts: Array, atlas: Texture2D) -> void:
	var at := parent * (node as Node3D).transform if node is Node3D else parent
	if node is MeshInstance3D and node.mesh != null:
		parts.append(Part.new(node.mesh, at, _material(node.mesh.surface_get_material(0), atlas, Color.WHITE)))
	for child in node.get_children():
		_collect(child, at, parts, atlas)


static func _material(source: BaseMaterial3D, atlas: Texture2D, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var two_sided := source != null and source.cull_mode == BaseMaterial3D.CULL_DISABLED
	m.shader = CutView.variant(preload("shaders/prop_two_sided.gdshader") if two_sided else preload("shaders/prop.gdshader"),
			CutView.dressed)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("surfaces", Surfaces.SHEET)
	m.set_shader_parameter("textured", float(Surfaces.textured))
	if atlas != null:
		m.set_shader_parameter("atlas", atlas)
		m.set_shader_parameter("palette", true)
	if source != null and source.emission_enabled:
		var e := source.emission.srgb_to_linear()
		m.set_shader_parameter("glow", Vector3(e.r, e.g, e.b))
	return m
