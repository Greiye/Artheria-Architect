## Animated flames on hearths, stoves, torches and lamps: billboards of a CC0
## flipbook (assets/flames/CREDITS.md). All are copies in one MultiMesh, so one
## draw call; the shader takes each flame's phase from its place.
class_name Flames
extends Node3D

## [foot in the model's space, width, height, casts light]
const SOURCES := {
	"hearth": [[Vector3(0, 0.2, 0), 0.55, 0.6, true]],
	"stove": [[Vector3(-0.16, 0.36, 0.46), 0.24, 0.18, true]],
	"forge": [[Vector3(-0.21, 0.68, -0.3), 0.7, 0.6, true]],
	"torch": [[Vector3(0, 0.18, 0.215), 0.24, 0.36, true]],
	"lantern": [[Vector3(0, -0.44, 0), 0.12, 0.18, false]],
	"candle": [[Vector3(0, 0.14, 0), 0.1, 0.16, false]],
	"chandelier": [
		[Vector3(0.4, -0.35, 0), 0.1, 0.18, false], [Vector3(-0.4, -0.35, 0), 0.1, 0.18, false],
		[Vector3(0, -0.35, 0.4), 0.1, 0.18, false], [Vector3(0, -0.35, -0.4), 0.1, 0.18, false],
	],
	"brazier": [[Vector3(0, 0.9, 0), 0.5, 0.55, true]],
	"bakeOven": [[Vector3(0, 0.6, 0.4), 0.34, 0.3, true]],
	"streetLamp": [[Vector3(0, 2.38, 0.35), 0.12, 0.2, true]],
	"candelabra": [
		[Vector3(0, 1.52, 0), 0.1, 0.16, true], [Vector3(0.24, 1.45, 0), 0.1, 0.16, false],
		[Vector3(0.074, 1.45, 0.228), 0.1, 0.16, false], [Vector3(-0.194, 1.45, 0.141), 0.1, 0.16, false],
		[Vector3(-0.194, 1.45, -0.141), 0.1, 0.16, false], [Vector3(0.074, 1.45, -0.228), 0.1, 0.16, false],
	],
	"altar": [[Vector3(0.55, 1.26, 0), 0.1, 0.16, true], [Vector3(-0.55, 1.26, 0), 0.1, 0.16, false]],
	"scribeDesk": [[Vector3(-0.42, 1.24, -0.26), 0.1, 0.16, false]],
	"alchemyTable": [[Vector3(-0.42, 0.88, -0.05), 0.1, 0.12, false]],
	"tavernFireplace": [[Vector3(0, 0.3, 0.1), 0.9, 0.9, true]],
	"tavernCauldron": [[Vector3(0, 0.3, 0), 1.0, 0.5, true]],
	"marketFireBasket": [[Vector3(0, 0.4, 0), 0.42, 0.55, true]],
	"smithyForge": [[Vector3(0, 0.8, 0.05), 0.75, 0.55, true]],
}


class Flame:
	var at: Transform3D
	var shown := false
	var light: OmniLight3D  ## or null
	var type: String
	var id: int
	var anchor: Vector3  ## of its decor, see Cutaway.anchor
	var lit := true


var _flames: Array[Flame] = []
var _material := ShaderMaterial.new()
var _copies := MultiMesh.new()  # the shown ones first
var _time := 0.0


func _init() -> void:
	_material.shader = preload("shaders/flame.gdshader")
	_material.set_shader_parameter("sheet", preload("res://assets/flames/fire_01.png"))
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0, 0.5, 0)
	quad.material = _material
	_copies.transform_format = MultiMesh.TRANSFORM_3D
	_copies.mesh = quad
	var node := MultiMeshInstance3D.new()
	node.multimesh = _copies
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 1  # the shader turns them to the camera
	add_child(node)


func sync(world: BuildWorld) -> void:
	for f in _flames:
		if f.light != null:
			f.light.queue_free()
	_flames.clear()
	for d: Variant in world.decor:
		var type := DecorShape.type_of(d)
		for src: Array in SOURCES.get(type, []):
			var f := Flame.new()
			f.type = type
			f.id = DecorShape.id_of(d)
			f.anchor = Cutaway.anchor(d)
			f.at = Transform3D(Basis.from_scale(Vector3(src[1], src[2], 1)),
					DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d)) * (src[0] as Vector3))
			if src[3]:
				f.light = OmniLight3D.new()
				f.light.position = f.at.origin + Vector3(0, src[2] / 2, 0)
				f.light.light_color = Color(1, 0.62, 0.3)
				f.light.omni_range = 6
				add_child(f.light)
			_flames.append(f)
	_copies.instance_count = _flames.size()
	_copies.visible_instance_count = 0


## A stove burns while its cook segments are open; a linked torch while its signal
## is on.
func light_up(segment: int, sim: LogicSim, cut: Cutaway) -> void:
	for f in _flames:
		f.lit = sim.light_on(f.id) and (f.type != "stove"
				or segment in BuilderCatalog.decor["stove"].open_segments)
		if f.light != null:
			f.light.visible = f.lit
	apply_cut(cut)


## A flame goes with its torch; the light stays.
func apply_cut(cut: Cutaway) -> void:
	var n := 0
	for f in _flames:
		f.shown = f.lit and not cut.hides(f.anchor)
		if f.shown:
			_copies.set_instance_transform(n, f.at)
			n += 1
	_copies.visible_instance_count = n


func _process(delta: float) -> void:
	_time += delta
	for i in _flames.size():
		var light := _flames[i].light
		if light != null:
			light.light_energy = 1.15 + 0.25 * sin(_time * 11 + i * 2.7) + 0.12 * sin(_time * 23 + i * 5.1)
