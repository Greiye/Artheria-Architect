# Joins room moods to the editor: Main tells it which rooms there are, which one is
# selected and where the player walks, and shows its panel.
class_name RoomMoods
extends Node3D

signal changed ## a mood was set: one undo step, already in the settings

const LOOK_EVERY := 0.2 ## seconds between looking which room the player is in

var view := RoomMoodView.new()
var sound := RoomSound.new()
var panel := RoomMoodPanel.new()

var _settings: RoomSettings
var _rooms: Array[Rooms.Room] = []
var _by_column := {} # made when someone walks, not on every edit
var _selected: Rooms.Room
var _wait := 0.0


func _init() -> void:
	add_child(view)
	add_child(sound)
	panel.previewed.connect(func(mood: Dictionary) -> void: _show(mood))
	panel.chosen.connect(_choose)


## After each detection, undo or load. The rooms are new objects each time, so the
## selection has to be made again with select().
func sync(rooms: Array[Rooms.Room], settings: RoomSettings, near := Vector3.ZERO) -> void:
	_settings = settings
	_rooms = rooms
	_by_column = {}
	_selected = null
	view.sync(rooms, settings, near)


func mood_of(room: Rooms.Room) -> Dictionary:
	return {} if room == null else RoomMood.clean(_settings.get_value(room, RoomMood.KEY))


## For RoomPanel.room_selected: the room whose mood the panel sets, null for none. It is
## heard while selected.
func select(room: Rooms.Room) -> void:
	_selected = room
	var mood := mood_of(room)
	panel.visible = room != null
	panel.show_mood(mood)
	sound.play(mood)


## Every frame in play: the background sound follows the player.
func walk(ears: Vector3, delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		if _by_column.is_empty() and not _rooms.is_empty():
			_by_column = RoomMood.index(_rooms)
		sound.play(mood_of(RoomMood.room_at(_by_column, ears)))


func _show(mood: Dictionary) -> void:
	if _selected != null:
		view.show_mood(_selected, mood)
		sound.play(mood)


func _choose(mood: Dictionary) -> void:
	if _selected == null:
		return
	_show(mood)
	_settings.set_value(_selected, RoomMood.KEY, null if mood.is_empty() else mood)
	changed.emit()
