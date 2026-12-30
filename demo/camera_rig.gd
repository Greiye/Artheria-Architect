## Orbit camera: right or middle drag turns it, the wheel zooms, WASD pans, Q and E
## rotate.
class_name CameraRig
extends Camera3D

var target := Vector3(0, 1, 0)
var yaw := 0.7
var pitch := 0.62
var dist := 26.0
var orbiting := false


func _init() -> void:
	fov = 55
	far = 600


func look() -> void:
	position = target + Basis.from_euler(Vector3(-pitch, yaw, 0)) * Vector3(0, 0, dist)
	look_at(target)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Where WASD points on the ground, at most 1 long.
func walk_direction() -> Vector3:
	var ahead := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var aside := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	return (forward() * ahead + Vector3(cos(yaw), 0, -sin(yaw)) * aside).limit_length()


## Pan and turn from the keyboard. True when the camera panned.
func fly(delta: float) -> bool:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return false  # those letters are being typed
	var move := walk_direction()
	var turn := float(Input.is_key_pressed(KEY_Q)) - float(Input.is_key_pressed(KEY_E))
	if move == Vector3.ZERO and turn == 0:
		return false
	target += move * dist * 0.55 * (2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0) * delta
	yaw += turn * delta * 1.2
	look()
	return move != Vector3.ZERO


## True when the event was a camera move.
func take(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE: orbiting = e.pressed
			MOUSE_BUTTON_WHEEL_UP when e.pressed: dist = maxf(3, dist * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN when e.pressed: dist = minf(300, dist * 1.1)
			_: return false
	elif e is InputEventMouseMotion and orbiting:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch + e.relative.y * 0.005, 0.05, 1.45)
	else:
		return false
	look()
	return true
