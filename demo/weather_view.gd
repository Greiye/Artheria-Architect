class_name WeatherView
extends RefCounted
## Hands the painted decay and growth to the building material: one small
## texture layer per 0.5 m level, covering only the box that has been painted.
## A brush dab uploads just the layers it touched.

const PAD := 8       # spare cells around the box, so strokes rarely outgrow it
const MAX_SIDE := 512 # 256 m

static var _noise: ImageTexture # made when something is first painted

var _material: ShaderMaterial
var _tex: Texture2DArray
var _layers: Array[PackedByteArray] = []
var _origin := Vector3i.ZERO
var _size := Vector3i.ZERO
var _seen := -1
var _of: Weathering


func _init(material: ShaderMaterial) -> void:
	_material = material
	_material.set_shader_parameter("weather_size", Vector3.ZERO)


func sync(w: Weathering) -> void:
	if w == _of and w.version == _seen:
		return
	var fits := w == _of and _tex != null
	_of = w
	_seen = w.version
	if w.is_empty():
		w.dirty.clear()
		_tex = null
		_size = Vector3i.ZERO
		_material.set_shader_parameter("weather_size", Vector3.ZERO)
		return
	if fits:
		for k in w.dirty:
			if not _inside(NodeKey.cell_of(k)) and w.levels.has(k):
				fits = false
				break
	if fits:
		_update(w)
	else:
		_rebuild(w)
	w.dirty.clear()


func _inside(c: Vector3i) -> bool:
	var p := c - _origin
	return p.x >= 0 and p.y >= 0 and p.z >= 0 and p.x < _size.x and p.y < _size.y and p.z < _size.z


func _write(c: Vector3i, v: int) -> void:
	var p := c - _origin
	_layers[p.y].encode_u16((p.z * _size.x + p.x) * 2, v)


func _update(w: Weathering) -> void:
	var touched := {}
	for k in w.dirty:
		var c := NodeKey.cell_of(k)
		if _inside(c):
			_write(c, w.levels.get(k, 0))
			touched[c.y - _origin.y] = true
	for y: int in touched:
		_tex.update_layer(_image(y), y)


func _rebuild(w: Weathering) -> void:
	var lo := Vector3i.MAX
	var hi := Vector3i.MIN
	for k in w.levels:
		var c := NodeKey.cell_of(k)
		lo = lo.min(c)
		hi = hi.max(c)
	_origin = lo - Vector3i(PAD, 2, PAD)
	_size = hi - lo + Vector3i(PAD * 2, 4, PAD * 2) + Vector3i.ONE
	_size = _size.min(Vector3i(MAX_SIDE, 256, MAX_SIDE))
	_layers.clear()
	for y in _size.y:
		var bytes := PackedByteArray()
		bytes.resize(_size.x * _size.z * 2)
		_layers.append(bytes)
	for k in w.levels:
		var c := NodeKey.cell_of(k)
		if _inside(c):
			_write(c, w.levels[k])
	var images: Array[Image] = []
	for y in _size.y:
		images.append(_image(y))
	if _noise == null:
		_noise = _make_noise()
		_material.set_shader_parameter("weather_noise", _noise)
	_tex = Texture2DArray.new()
	_tex.create_from_images(images)
	_material.set_shader_parameter("weather_map", _tex)
	_material.set_shader_parameter("weather_origin", Vector3(_origin))
	_material.set_shader_parameter("weather_size", Vector3(_size))


func _image(y: int) -> Image:
	return Image.create_from_data(_size.x, _size.z, false, Image.FORMAT_RG8, _layers[y])


## 8 m of repeating noise at the walls' 32 texels a metre. Red: patches,
## green: distance to the nearest crack, blue: grain. Each spans the full 0-1.
static func _make_noise() -> ImageTexture:
	const N := 256
	var patches := FastNoiseLite.new()
	patches.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patches.frequency = 0.022
	patches.fractal_octaves = 4
	var cracks := FastNoiseLite.new()
	cracks.noise_type = FastNoiseLite.TYPE_CELLULAR
	cracks.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cracks.frequency = 0.028
	cracks.fractal_type = FastNoiseLite.FRACTAL_NONE
	cracks.domain_warp_enabled = true
	cracks.domain_warp_amplitude = 14.0
	cracks.domain_warp_frequency = 0.03
	var grain := FastNoiseLite.new()
	grain.noise_type = FastNoiseLite.TYPE_VALUE
	grain.frequency = 0.35
	grain.fractal_octaves = 2
	var parts: Array[PackedByteArray] = []
	for n: FastNoiseLite in [patches, cracks, grain]:
		var img := n.get_seamless_image(N, N)
		img.convert(Image.FORMAT_L8)
		parts.append(img.get_data())
	var rgb := PackedByteArray()
	rgb.resize(N * N * 3)
	for i in N * N:
		for c in 3:
			rgb[i * 3 + c] = parts[c][i]
	return ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGB8, rgb))
