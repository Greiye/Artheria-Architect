## Room moods in the editor: the controls in the room panel, the light and fog, and the
## sound of the room that is selected or, in play mode, walked through.
class_name RoomMoods
extends Node3D

## A mood was set: one undo step.
signal edited

const LOOK_EVERY := 0.2  ## seconds between looking which room the player is in

## In play mode the sound follows the listener.
var playing := false:
	set(on):
		playing = on
		set_process(on)
		_wait = 0.0
		_show()

var view := RoomMoodView.new()
var sound := RoomSound.new()
var controls := RoomMoodPanel.new()

var _rooms: RoomView
var _panel: RoomPanel
var _listener: Node3D
var _world: BuildWorld
var _settings: RoomSettings
var _by_column := {}  # made when someone walks, not on every edit
var _wait := 0.0


## listener: the player.
func _init(rooms: RoomView, panel: RoomPanel, listener: Node3D) -> void:
	_listener = listener
	_rooms = rooms
	_panel = panel
	set_process(false)
	add_child(view)
	add_child(sound)
	panel.rows.add_child(controls)
	controls.previewed.connect(_preview)
	controls.chosen.connect(_choose)
	rooms.changed.connect(refresh)
	panel.room_selected.connect(func(_room: Rooms.Room) -> void: _show())
	panel.visibility_changed.connect(_show)


## After an edit, undo or load.
func setup(world: BuildWorld) -> void:
	if world != _world:
		_world = world
		_settings = RoomSettings.new(world)
	refresh()


## The rooms or their settings changed.
func refresh() -> void:
	_by_column = {}
	if _world == null or _rooms.rooms == null:
		view.clear()
		sound.play({})
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_settings.resolve(_rooms.rooms.list)
	view.sync(_rooms.rooms.list, _settings, camera.global_position if camera != null else Vector3.ZERO)
	_show()


func mood_of(room: Rooms.Room) -> Dictionary:
	return {} if room == null or _settings == null else RoomMood.clean(_settings.get_value(room, RoomMood.KEY))


func _show() -> void:
	var mood := mood_of(_panel.selected)
	controls.show_mood(mood)
	if not playing:
		sound.play(mood if _panel.visible else {})


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _rooms.rooms == null:
		return
	_wait = LOOK_EVERY
	if _by_column.is_empty():
		_by_column = RoomMood.index(_rooms.rooms.list)
	sound.play(mood_of(RoomMood.room_at(_by_column, _listener.global_position + Vector3.UP)))


func _preview(mood: Dictionary) -> void:
	if _panel.selected != null:
		view.show_mood(_panel.selected, mood)
		sound.play(mood)


func _choose(mood: Dictionary) -> void:
	if _panel.selected == null:
		return
	_preview(mood)
	_settings.set_value(_panel.selected, RoomMood.KEY, null if mood.is_empty() else mood)
	edited.emit()
