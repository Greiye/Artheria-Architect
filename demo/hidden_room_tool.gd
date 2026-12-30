## Hidden rooms in the editor: the switch in the room panel, and in play mode the
## covers, which go when a door starts to open.
class_name HiddenRoomTool
extends Node3D

## The switch changed the world: one undo step.
signal edited
## What hides_part and hides_point say may have changed.
signal covers_changed

var switch := CheckButton.new()
var note := Label.new()
## Covers show only while playing. Each time play starts, everything is hidden again.
var playing := false:
	set(on):
		if on and not playing:
			_hidden.reset()
		playing = on
		set_process(on)
		_draw()

var _view: RoomView
var _panel: RoomPanel
var _world: BuildWorld
var _sim: LogicSim
var _movers: Movers
var _settings: RoomSettings
var _hidden := HiddenRooms.new()
var _covers := HiddenRoomView.new()


func _init(view: RoomView, panel: RoomPanel) -> void:
	_view = view
	_panel = panel
	set_process(false)
	add_child(_covers)
	switch.text = "Hidden until a door opens"
	switch.focus_mode = Control.FOCUS_NONE
	switch.add_theme_font_size_override("font_size", 12)
	switch.toggled.connect(_on_toggled)
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.rows.add_child(switch)
	panel.rows.add_child(note)
	view.changed.connect(refresh)
	panel.room_selected.connect(func(_room: Rooms.Room) -> void: _show())


## After an edit, undo or load, whenever the logic is rebuilt.
func setup(world: BuildWorld, sim: LogicSim, movers: Movers = null) -> void:
	_sim = sim
	_movers = movers
	if world != _world:
		_world = world
		_settings = RoomSettings.new(world)
	refresh()


## The rooms, their settings or the doors changed.
func refresh() -> void:
	if _world == null:
		return
	var found: Array[Rooms.Room] = []
	if _view.rooms != null:  # else another building, still being looked at
		found = _view.rooms.list
	_settings.resolve(found)
	_hidden.update(found, _settings, _world.decor, _world.structures)
	_draw()
	_show()


func set_cut(hide_above_y: float) -> void:
	_covers.set_cut(hide_above_y)


## Is this machine part, or whoever stands here, out of sight in a covered room?
func hides_part(id: int) -> bool:
	return playing and not _hidden.rooms.is_empty() and _hidden.covers_part(_world.decor_by_id(id))


func hides_point(pos: Vector3) -> bool:
	return playing and _hidden.covers_point(pos)


## The player reveals the room they stand in: nobody should be stuck in the dark.
func enter(pos: Vector3) -> void:
	var room := _hidden.enter(pos)
	if room != null:
		_covers.reveal(room)
		covers_changed.emit()


func covers() -> int:
	return _covers.count()


func _process(_delta: float) -> void:
	check_doors()


func check_doors() -> void:
	if _sim == null:
		return
	for id: int in _hidden.doors:
		if not _sim.signal_of(id) and not _sim.is_by_hand(id):  # shut, or still closing from the last time
			continue
		for room in _hidden.door_at(id, _sim.openness(id)):
			_covers.reveal(room)
			covers_changed.emit()
	for id: int in _hidden.carriers:
		var mover := _movers.find(id) if _movers != null else null
		if mover == null or mover.pos == 0:
			continue
		for room in _hidden.door_at(id, mover.pos / mover.reach):
			_covers.reveal(room)
			covers_changed.emit()


func _draw() -> void:
	if playing and _view.rooms != null:
		_covers.sync(_hidden, _view.rooms.list)
	else:
		_covers.clear()
	covers_changed.emit()


func _show() -> void:
	var room := _panel.selected
	if room == null or _settings == null:
		return
	var on: bool = _hidden.rooms.has(room)
	switch.set_pressed_no_signal(on)
	note.visible = on
	if on:
		var count := _hidden.doors_of(room).size()
		note.text = "No door yet: put a swing door, a portcullis or a wall that moves in its walls." if count == 0 \
				else "%d door%s will reveal it in play mode." % [count, "" if count == 1 else "s"]


func _on_toggled(on: bool) -> void:
	if _panel.selected == null or _settings == null:
		return
	_settings.set_value(_panel.selected, HiddenRooms.KEY, true if on else null)
	refresh()
	edited.emit()
