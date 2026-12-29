class_name LiquidRenderer
extends Node3D
## Draws Liquids: one mesh per 32 m chunk with one surface per skin, rebuilt
## only for chunks an edit touched. Nothing runs per frame, the shaders move.

## Glowing skins light the room through at most this many shadowless lamps.
const MAX_LIGHTS := 8

const CLEAR := preload("res://demo/shaders/liquid_clear.gdshader")
const HOT := preload("res://demo/shaders/liquid_hot.gdshader")

static var _materials: Array[ShaderMaterial] = []

var _meshes: Dictionary[Vector2i, MeshInstance3D] = {}
var _glows: Dictionary[Vector2i, Array] = {} # chunk -> [[area, position, skin], ...]
var _lights: Array[OmniLight3D] = []
var _shown: Liquids


static func material(skin: int) -> ShaderMaterial:
	if _materials.is_empty():
		var soft := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.02)
		var plates := _noise(FastNoiseLite.TYPE_CELLULAR, 0.03)
		for s in Liquids.SKINS:
			var m := ShaderMaterial.new()
			m.shader = HOT if s.alpha >= 1.0 else CLEAR
			m.set_shader_parameter("noise", soft)
			m.set_shader_parameter("cells", plates)
			m.set_shader_parameter("color", s.color)
			m.set_shader_parameter("deep", s.deep)
			if s.alpha < 1.0:
				m.set_shader_parameter("alpha", s.alpha)
				m.set_shader_parameter("glow", s.light)
				m.set_shader_parameter("bubbles", 1.0 if s.harm != "" else 0.0)
			_materials.append(m)
	return _materials[skin]


static func _noise(type: FastNoiseLite.NoiseType, frequency: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = frequency
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if type == FastNoiseLite.TYPE_SIMPLEX_SMOOTH else FastNoiseLite.FRACTAL_NONE
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var t := NoiseTexture2D.new() # made on a thread, so opening a scene doesn't wait
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	return t


## Bring the meshes in line after an edit, undo or load.
func sync(liquids: Liquids, passes: Callable) -> void:
	if _shown != liquids:
		_shown = liquids
		for m: MeshInstance3D in _meshes.values():
			m.queue_free()
		_meshes.clear()
		_glows.clear()
		for chunk in liquids.chunks():
			liquids.dirty[chunk] = true
	elif liquids.dirty.is_empty():
		return
	for chunk: Vector2i in liquids.dirty:
		_rebuild(liquids, chunk, passes)
	liquids.dirty.clear()
	_place_lights()


## Hide everything above a height (walls down); INF shows all.
func set_cut(y: float) -> void:
	for skin in Liquids.SKINS.size():
		material(skin).set_shader_parameter("cut_y", minf(y, 1e6))


func triangles() -> int:
	var n := 0
	for m: MeshInstance3D in _meshes.values():
		@warning_ignore("integer_division")
		n += m.mesh.get_faces().size() / 3
	return n


func _rebuild(liquids: Liquids, chunk: Vector2i, passes: Callable) -> void:
	_glows.erase(chunk)
	var parts := LiquidMesh.build(liquids, chunk, passes)
	if parts.is_empty():
		if _meshes.has(chunk):
			_meshes[chunk].queue_free()
			_meshes.erase(chunk)
		return
	var mesh := ArrayMesh.new()
	var glows := []
	for skin: int in parts:
		var s := parts[skin]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(skin))
		if Liquids.SKINS[skin].light > 0.0 and s.glow_area > 0.0:
			glows.append([s.glow_area, s.glow_at, skin])
	if not glows.is_empty():
		_glows[chunk] = glows
	if not _meshes.has(chunk):
		var m := MeshInstance3D.new()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_meshes[chunk] = m
		add_child(m)
	_meshes[chunk].mesh = mesh


# The largest glowing surfaces get the lamps.
func _place_lights() -> void:
	var all := []
	for g: Array in _glows.values():
		all.append_array(g)
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var want := mini(all.size(), MAX_LIGHTS)
	while _lights.size() < want:
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
	for i in _lights.size():
		_lights[i].visible = i < want
		if i >= want:
			continue
		var s := Liquids.SKINS[all[i][2]]
		var reach := clampf(sqrt(all[i][0]) * 1.2, 1.5, 10.0)
		_lights[i].position = all[i][1] + Vector3.UP * minf(reach * 0.35, 1.5)
		_lights[i].omni_range = reach + 2.5
		_lights[i].light_color = s.color
		_lights[i].light_energy = 2.2 * s.light
