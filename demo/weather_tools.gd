## Decay and overgrowth brushes. Hold and drag over built surfaces; a stroke is one
## undo step and rebuilds no meshes.
class_name WeatherTools
extends Node3D

const Kind := BuildTools.Kind
const Channel := Weathering.Channel
const TAP := 0.35  ## a click alone, before strength
const PER_SECOND := 2.4

var m: Main
var size := "medium"
var strength := 0.5
var view := WeatherView.new(ChunkRenderer.material)

var _painting := false
var _ring := MeshInstance3D.new()


func _init(main: Main) -> void:
	m = main
	var ring := TorusMesh.new()
	ring.inner_radius = 0.95
	ring.outer_radius = 1.0
	ring.rings = 48
	ring.ring_segments = 4
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(1, 0.95, 0.6)
	look.no_depth_test = true
	_ring.mesh = ring
	_ring.material_override = look
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func cancel() -> void:
	_ring.visible = false
	_end()


func click(hit: Picker.Hit, pressed: bool) -> bool:
	if m.tools.kind != Kind.WEATHER:
		return false
	if not pressed:
		_end()
	elif hit != null:
		_painting = true
		_dab(TAP)
	return true


func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != Kind.WEATHER:
		_ring.visible = false
		return false
	m.ghost.clear()
	_ring.visible = not hit.ground
	if _ring.visible:
		var up := hit.normal
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
		_ring.transform = Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3.ONE * Weathering.RADII[size]),
				hit.point + up * 0.02)
	return true


func _dab(amount: float) -> void:
	var hit := m.tools.hit_at(m.tools.mouse)
	if hit == null or hit.ground:
		return
	var id := m.tools.id
	amount *= strength * 2
	if id == "clean" or Input.is_key_pressed(KEY_SHIFT):
		amount = -amount
	var radius: float = Weathering.RADII[size]
	if id != "overgrowth":
		m.world.brush_weather(Channel.DECAY, hit.point, hit.normal, radius, amount)
	if id != "decay":
		m.world.brush_weather(Channel.GROWTH, hit.point, hit.normal, radius, amount)
	view.sync(m.world.weathering)


func _end() -> void:
	if _painting:
		_painting = false
		m.world.end_weather_stroke()
		view.sync(m.world.weathering)
		m.ui.refresh_stats()


## Held-button work, and releases that happened over the UI.
func _process(delta: float) -> void:
	if not _painting:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not m.player.playing:
		_dab(PER_SECOND * minf(delta, 0.05))
	else:
		_end()
