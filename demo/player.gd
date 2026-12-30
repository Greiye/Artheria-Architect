## Play mode: walk through the building, work levers, pick up small props. Leaving
## puts the building back as it was.
class_name Player
extends CharacterBody3D

const START := Vector3(0, 0.5, 0.6)
const HEALTH := 100.0

const CLIMB := 2.2
const REACH := 1.8  ## metres from the chest

var m: Main
var playing := false
var start := START
var held := ""  ## decor type in hand

var _before := {}  # the building as saved when Play started
var _view := {}
var _hint := ""
var _use := Callable()  # what E does right now
var _body := Kori.new()
var _hand := Node3D.new()
var _jump := false
var _health := HEALTH
var _ladders: Array[Ladders.Run] = []


func _init(main: Main) -> void:
	m = main
	visible = false
	floor_max_angle = deg_to_rad(50)  # stairs are 45 degrees, right at the default limit
	platform_floor_layers = 0  # Machines moves whoever stands on a moving part
	floor_block_on_wall = false  # or the edge where stairs meet a floor stops the climb
	add_child(_body)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	_hand.position = Vector3(0, 1.2, -0.65)
	add_child(_hand)


func toggle() -> void:
	if playing:
		stop()
	else:
		play()


func play() -> void:
	_before = m.world.serialize()
	_hint = m.ui.hint.text
	for key: String in ["target", "dist", "yaw", "pitch"]:
		_view[key] = m.camera.get(key)
	get_viewport().gui_release_focus()
	playing = true
	m.blocks.leaves = false
	m.blocks.sync(m.world, m.cut())
	m.doors.start(m.world)
	m.make_solid()
	_ladders = Ladders.runs(m.world.pieces.values())
	position = start
	position.y = maxf(start.y, m.world.terrain.height_at(start.x, start.z) + 0.05)
	velocity = Vector3.ZERO
	_health = HEALTH
	visible = true
	_hold("")
	m.camera.dist = 12
	m.camera.target = position + Vector3.UP
	m.camera.look()
	m.hidden.playing = true
	m.pools.start()
	m.moods.playing = true
	m.tools.cancel()
	m.ui.refresh_buttons()
	m.say("Play: WASD move, into a ladder to climb · Shift sprint · Space jump · E open doors, use, pick up or drop · Esc return to build")


## Back to building. Without restore, for when another building takes its place.
func stop(restore := true) -> void:
	if not playing:
		return
	playing = false
	visible = false
	m.doors.clear()
	m.blocks.leaves = true
	m.machines.sim.let_go()
	m.ui.use_button.visible = false
	m.hidden.playing = false
	m.pools.stop()
	m.moods.playing = false
	_jump = false
	_hold("")
	m.ui.refresh_buttons()
	if not restore:
		return
	m.world.load_save(_before)
	for key: String in _view:
		m.camera.set(key, _view[key])
	m.camera.look()
	m.say(_hint)
	m.changed()
	m.pawn.seek()
	m.tools.show_ghost()


func take(e: InputEventKey) -> void:
	if not e.pressed or e.echo:
		return
	match e.keycode:
		KEY_E: use()
		KEY_SPACE: _jump = true
		KEY_ESCAPE: stop()
		_: m.machines.press_key(e.keycode)


## E, or a click on the button: work what the button names.
func use() -> void:
	_look_around()
	if _use.is_valid():
		_use.call()
	elif m.machines.signal_door_near(_chest(), REACH):
		m.say("This door is worked by what is linked to it: look for its lever, button or plate.")
	else:
		m.say("Nothing within reach. Go up to a door, a lever or a small prop.")
	_look_around()


func _chest() -> Vector3:
	return position + Vector3.UP * 1.2


## Find the nearest thing to use and name it on the button.
func _look_around() -> void:
	var from := _chest()
	var part := m.machines.nearest(from, REACH)
	var door := m.doors.nearest(from, part[1])
	var item: Variant = BuilderOps.nearest_pickup(m.world.decor, position, 2) if held == "" else null
	if item != null and DecorShape.pos_of(item).distance_to(from) >= door[1] and (door[0] != 0 or part[0] != 0):
		item = null
	var text := ""
	_use = Callable()
	if item != null:
		text = "Pick up %s" % BuilderCatalog.decor[item.type].name.to_lower()
		_use = _pick_or_drop
	elif door[0] != 0:
		text = "Close door" if m.doors.doors[door[0]].target == 1 else "Open door"
		_use = m.doors.use.bind(door[0], position)
	elif part[0] != 0:
		text = m.machines.use_text(part[0])
		_use = _work.bind(part[0])
	elif held != "":
		text = "Put down %s" % BuilderCatalog.decor[held].name.to_lower()
		_use = _pick_or_drop
	m.ui.use_button.visible = text != ""
	m.ui.use_button.text = "E   " + text


func _work(id: int) -> void:
	m.machines.use(id, position)
	if m.machines.sim.swings_by_hand(id) and not m.machines.sim.opens(id):
		m.say("The door shuts once you step clear of it.")


func _hold(type: String) -> void:
	held = type
	_hand.visible = type != ""
	if type != "":
		PropRenderer.fill(_hand, type)


func _pick_or_drop() -> void:
	if held == "":
		var item: Variant = BuilderOps.nearest_pickup(m.world.decor, position, 2)
		_hold(item.type)
		m.world.remove_decor(DecorShape.id_of(item))
		m.say("Picked up %s. Press E to drop it while standing." % BuilderCatalog.decor[held].name)
	elif not is_on_floor():
		m.say("Land before dropping the prop.")
		return
	else:
		m.world.place_decor(BuilderOps.decor_json(held, position - basis.z * 0.9, 0))
		_hold("")
		m.say("Dropped prop. Press E near another small prop to pick it up.")
	m.changed()


func _physics_process(delta: float) -> void:
	if not playing:
		return
	var move := m.camera.walk_direction()
	var speed := 7.5 if Input.is_key_pressed(KEY_SHIFT) else 4.5
	var wet := m.pools.touching(position, 1.7)
	if not wet.is_empty():
		speed *= Liquids.SKINS[wet.skin].slow
	velocity = Vector3(move.x * speed, velocity.y - 18 * delta, move.z * speed)
	if wet.get("depth", 0.0) > 1.0:  # deep enough to swim: sink slowly, Space rises
		velocity.y = 2.5 if Input.is_key_pressed(KEY_SPACE) else maxf(velocity.y, -1.5)
	if _jump and is_on_floor():
		velocity.y = 5.5
	_jump = false
	var ladder := Ladders.held(_ladders, position)
	if ladder != null:  # walk at it to climb; let go and slide down slowly
		var to := Vector3(ladder.x - position.x, 0, ladder.z - position.z).normalized()
		velocity.y = CLIMB if move.dot(to) > 0.5 else maxf(velocity.y, -CLIMB)
	m.doors.step(delta, position)
	move_and_slide()
	_body.move(Vector2(velocity.x, velocity.z).length(), is_on_floor() or not wet.is_empty(),
			signf(velocity.y) if ladder != null and not is_on_floor() else 0.0)
	m.hidden.enter(position)
	_hurt(wet, delta)
	if move != Vector3.ZERO:
		rotation.y = atan2(-move.x, -move.z)
	m.camera.target = position + Vector3.UP
	m.camera.look()
	_look_around()


## Harmful liquid costs health for as long as the player stands in it.
func _hurt(wet: Dictionary, delta: float) -> void:
	var skin: Dictionary = {} if wet.is_empty() else Liquids.SKINS[wet.skin]
	if skin.get("harm", "") == "":
		if _health < HEALTH:
			_health = minf(HEALTH, _health + 25 * delta)
			if _health == HEALTH:
				m.say("Health is back to full.")
		return
	_health -= skin.damage * delta
	if _health > 0:
		m.say("%s! Health %d. Get out." % [skin.name, ceili(_health)])
		return
	_health = HEALTH
	velocity = Vector3.ZERO
	position = start
	position.y = maxf(start.y, m.world.terrain.height_at(start.x, start.z) + 0.05)
	m.say("The %s got you. Back to the start." % skin.name.to_lower())
