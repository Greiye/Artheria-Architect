# The sun or moon, the sky and the light from it. Follows the segment clock; between
# changes it does nothing. Replaces the fixed sun and sky colour in Main.
class_name DayRig
extends Node3D

const SPEED := 3.0 ## hours a second while the sun moves to the next segment
const NOON := 10.0 ## the hour "keep daylight" shows

var keep_daylight := false:
	set(on):
		keep_daylight = on
		_aim(false)

var environment := Environment.new()
var _sun := DirectionalLight3D.new()
var _sky := ShaderMaterial.new()
var _hour := DayCycle.hour_of(0)
var _clock := _hour
var _target := _hour


func _init() -> void:
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220
	add_child(_sun)
	_sky.shader = preload("res://demo/shaders/sky.gdshader")
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = _sky
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_32 # nothing reflects it
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 60
	environment.fog_depth_end = 500
	environment.fog_density = 0.5
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_show()
	set_process(false)


## at_once: after loading or for a picture, without the sun travelling there.
func set_segment(segment: int, at_once := false) -> void:
	_clock = DayCycle.hour_of(segment)
	_aim(at_once)


func _aim(at_once: bool) -> void:
	_target = NOON if keep_daylight else _clock
	if at_once:
		_hour = _target
		_show()
	set_process(_hour != _target)


func _process(delta: float) -> void:
	# The clock runs forward; "keep daylight" may turn the sun back.
	var left := fposmod(_target - _hour, 24.0)
	if left > 12.0:
		left -= 24.0
	var step := SPEED * delta * maxf(1.0, absf(left) / 2.0)
	if absf(left) <= step:
		_hour = _target
		set_process(false)
	else:
		_hour = fposmod(_hour + signf(left) * step, 24.0)
	_show()


func _show() -> void:
	var s := DayCycle.at(_hour)
	_sun.basis = Basis.looking_at(-s.direction)
	_sun.light_color = s.colour
	_sun.light_energy = s.energy
	environment.ambient_light_color = s.ambient
	environment.ambient_light_energy = s.ambient_energy
	environment.fog_light_color = s.horizon
	_sky.set_shader_parameter("zenith", s.zenith)
	_sky.set_shader_parameter("horizon", s.horizon)
	_sky.set_shader_parameter("disc", s.colour)
	_sky.set_shader_parameter("to_light", s.direction)
	_sky.set_shader_parameter("night", 1.0 - s.day)
