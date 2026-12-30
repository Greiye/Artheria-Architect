## KORI, the player's body in Play: the model and clips Artheria: Delver uses, with hair
## and coat on spring bones. She faces -z, like the player she is a child of.
class_name Kori
extends Node3D

const MODEL := preload("res://assets/characters/kori.glb")
const SCALE := 1.7 / 2.79  ## the model is 2.79 units tall, the player's capsule 1.7 m
## Metres a second each gait covers at normal speed, at this scale.
const PACE := {"walk": 1.1, "jog": 3.8, "sprint": 5.0}
const LOOPS := ["idle", "walk", "jog", "sprint", "jump_air", "pole_climb"]

var clip: String:
	get: return _anim.current_animation

var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _springs: Array[SpringBoneSimulator3D] = []
var _was := Vector3.INF


func _init() -> void:
	var model: Node3D = MODEL.instantiate()
	model.rotation.y = PI
	model.scale = Vector3.ONE * SCALE
	add_child(model)
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for name: String in LOOPS:
		_anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_spring("Coat_", 1.6, 1.8, 0.025, 0.15)
	for side: String in ["Left", "Right"]:
		_keep_out(_springs[0], side + "UpLeg", side + "Leg", 0.13)
		_keep_out(_springs[0], side + "Leg", side + "Foot", 0.09)
	_spring("Hair_", 3.0, 0.15, 0.01, 0.065)
	_keep_out(_springs[1], "Head", "HeadTop_End", 0.125)
	_play("idle")


## speed: over the ground, metres a second.
func move(speed: float, on_floor: bool, climbing := 0.0) -> void:
	if climbing != 0:
		_play("pole_climb", climbing)
	elif not on_floor:
		_play("jump_air")
	elif speed < 0.3:
		_play("idle")
	else:
		var gait := "walk" if speed < 2.2 else "jog" if speed < 6 else "sprint"
		_play(gait, speed / PACE[gait])


func _play(name: String, rate := 1.0) -> void:
	if _anim.current_animation != name:
		_anim.play(name, 0.15)
	_anim.speed_scale = rate


## Put somewhere else in one go: hang still there instead of streaming across the map.
func _process(delta: float) -> void:
	if _was.distance_to(global_position) > maxf(1, 60 * delta):
		for springs in _springs:
			springs.reset()
	_was = global_position


# ---------- hair and coat ----------
## Swings every chain of bones whose first is named <start>*_0. Lengths are in the
## model's own units.
func _spring(start: String, stiffness: float, gravity: float, radius: float, tip: float) -> void:
	var springs := SpringBoneSimulator3D.new()
	_skeleton.add_child(springs)
	_springs.append(springs)
	for bone in _skeleton.get_bone_count():
		var name := _skeleton.get_bone_name(bone)
		if not (name.begins_with(start) and name.ends_with("_0")):
			continue
		var end := bone
		while not _skeleton.get_bone_children(end).is_empty():
			end = _skeleton.get_bone_children(end)[0]
		var i := springs.setting_count
		springs.setting_count = i + 1
		springs.set_root_bone(i, bone)
		springs.set_end_bone(i, end)
		springs.set_extend_end_bone(i, true)
		springs.set_end_bone_length(i, tip)
		springs.set_stiffness(i, stiffness)
		springs.set_drag(i, 0.4)
		springs.set_gravity(i, gravity)
		springs.set_radius(i, radius)
		springs.set_enable_all_child_collisions(i, true)


## Keeps the chains out of the limb between two joints.
func _keep_out(springs: SpringBoneSimulator3D, from: String, to: String, radius: float) -> void:
	var bone := _skeleton.find_bone("mixamorig_" + from)
	var rest := _skeleton.get_bone_global_rest(bone)
	var a := rest.origin
	var b := _skeleton.get_bone_global_rest(_skeleton.find_bone("mixamorig_" + to)).origin
	var limb := SpringBoneCollisionCapsule3D.new()
	springs.add_child(limb)
	limb.bone_name = _skeleton.get_bone_name(bone)
	limb.radius = radius
	limb.height = maxf(a.distance_to(b), 2 * radius)
	limb.position_offset = rest.affine_inverse() * ((a + b) / 2)
	limb.rotation_offset = rest.basis.get_rotation_quaternion().inverse() \
			* Quaternion(Vector3.UP, a.direction_to(b))
