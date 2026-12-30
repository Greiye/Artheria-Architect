## Texture sets to compare: --look=realistic or --look=painted. tools/texture-looks.py
## makes them. Not for the finished editor, which will have one.
class_name Looks

const MEANS := {
	"realistic": [[0.376, 0.295, 0.225], [0.326, 0.29, 0.246], [0.436, 0.403, 0.371], [0.587, 0.435, 0.314], [0.79, 0.692, 0.567], [0.331, 0.313, 0.287], [0.693, 0.614, 0.476], [0.33, 0.285, 0.242], [0.592, 0.515, 0.35]],
	"painted": [[0.378, 0.296, 0.225], [0.324, 0.289, 0.245], [0.432, 0.401, 0.372], [0.581, 0.394, 0.288], [0.791, 0.697, 0.574], [0.322, 0.304, 0.279], [0.698, 0.618, 0.48], [0.327, 0.281, 0.238], [0.583, 0.507, 0.343]],
}


static func _sheet(name: String) -> Texture2DArray:
	var sheet := Image.load_from_file("res://demo/looks/%s.webp" % name)
	sheet.convert(Image.FORMAT_RGB8)
	var size := sheet.get_width()
	var tiles: Array[Image] = []
	for i in sheet.get_height() / size:
		var tile := sheet.get_region(Rect2i(0, i * size, size, size))
		tile.generate_mipmaps()
		tiles.append(tile)
	var out := Texture2DArray.new()
	out.create_from_images(tiles)
	return out


static func wear(look: String, m: Main) -> void:
	var sheet := _sheet(look)
	var means := PackedVector3Array()
	for c: Array in MEANS[look]:
		means.append(Vector3(c[0], c[1], c[2]))
	for material: ShaderMaterial in [ChunkRenderer.material, m.ground.material]:
		material.set_shader_parameter("look", 1 if look == "realistic" else 2)
		material.set_shader_parameter("looks", sheet)
		material.set_shader_parameter("look_means", means)
	if look == "realistic":
		ChunkRenderer.material.set_shader_parameter("look_normals", _sheet(look + "_normal"))
	var fine := _sheet(look + "_props")
	var materials: Array = PropRenderer.materials()
	materials.append_array([Surfaces.material, m.ground.material, m.machines.view._material])
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("surfaces_fine", fine)
		material.set_shader_parameter("fine", true)
