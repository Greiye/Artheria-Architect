# Sets the mood of one room: presets, then colour and sliders for light, fog and sound.
class_name RoomMoodPanel
extends VBoxContainer

signal previewed(mood: Dictionary) ## while a slider or colour moves
signal chosen(mood: Dictionary) ## one per change, for the undo step

const LABELS := {bright = "Brightness", thick = "Thickness", height = "Height (m)", volume = "Volume"}
const TITLES := {light = "Light", fog = "Fog", sound = "Sound"}
const FIRST := {light = "ffa25a", fog = "b8c4cc", sound = "hearth"}

var _mood := {}
var _title := Label.new()
var _presets := HFlowContainer.new()
var _on := {} # part -> CheckBox
var _pick := {} # part -> ColorPickerButton or OptionButton
var _sliders := {} # number -> HSlider
var _rows := {} # part -> its slider rows
var _filling := false


func _init() -> void:
	add_child(_title)
	add_child(_presets)
	_preset("None", {})
	for p in RoomMood.PRESETS:
		_preset(p.name, RoomMood.clean(p.mood))
	for part: String in RoomMood.PARTS:
		_add_part(part)


func show_room(title: String, mood: Dictionary) -> void:
	_title.text = title
	_fill(mood)


func _preset(title: String, mood: Dictionary) -> void:
	var b := Button.new()
	b.text = title
	b.toggle_mode = true
	b.set_meta("mood", mood)
	b.pressed.connect(func() -> void: _choose(mood))
	_presets.add_child(b)


func _add_part(part: String) -> void:
	var head := HBoxContainer.new()
	var on := CheckBox.new()
	on.text = TITLES[part]
	on.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	on.toggled.connect(func(_pressed: bool) -> void: _changed(true))
	_on[part] = on
	head.add_child(on)
	if part == "sound":
		var list := OptionButton.new()
		for id: String in RoomMood.SOUNDS:
			list.add_item(RoomMood.SOUNDS[id])
			list.set_item_metadata(-1, id)
		list.item_selected.connect(func(_i: int) -> void: _changed(true))
		_pick[part] = list
	else:
		var colour := ColorPickerButton.new()
		colour.edit_alpha = false
		colour.custom_minimum_size = Vector2(64, 0)
		colour.color_changed.connect(func(_c: Color) -> void: _changed(false))
		colour.popup_closed.connect(func() -> void: _changed(true))
		_pick[part] = colour
	head.add_child(_pick[part])
	add_child(head)
	var rows := GridContainer.new()
	rows.columns = 2
	for key: String in RoomMood.PARTS[part]:
		var label := Label.new()
		label.text = LABELS[key]
		label.custom_minimum_size = Vector2(90, 0)
		rows.add_child(label)
		var limits: Array = RoomMood.NUMBERS[key]
		var s := HSlider.new()
		s.min_value = limits[0]
		s.max_value = limits[1]
		s.step = 0.01
		s.exp_edit = false
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size = Vector2(120, 20)
		s.scrollable = false # the wheel scrolls the panel
		s.value_changed.connect(func(_v: float) -> void: _changed(false))
		s.drag_ended.connect(func(moved: bool) -> void:
			if moved:
				_changed(true))
		s.gui_input.connect(func(e: InputEvent) -> void: # arrow keys have no drag
			if e is InputEventKey and not e.pressed:
				_changed(true))
		_sliders[key] = s
		rows.add_child(s)
	_rows[part] = rows
	add_child(rows)


func _fill(mood: Dictionary) -> void:
	_filling = true
	_mood = mood
	for part: String in RoomMood.PARTS:
		_on[part].button_pressed = mood.has(part)
		_rows[part].visible = mood.has(part)
		_pick[part].visible = mood.has(part)
		var value: String = mood.get(part, FIRST[part])
		if part == "sound":
			_pick[part].select(RoomMood.SOUNDS.keys().find(value))
		else:
			_pick[part].color = Color(value)
		for key: String in RoomMood.PARTS[part]:
			_sliders[key].value = mood.get(key, RoomMood.NUMBERS[key][2])
	_mark()
	_filling = false


func _mark() -> void:
	for b: Button in _presets.get_children():
		b.set_pressed_no_signal(b.get_meta("mood") == _mood)


func _read() -> Dictionary:
	var raw := {}
	for part: String in RoomMood.PARTS:
		if _on[part].button_pressed:
			raw[part] = _pick[part].get_selected_metadata() if part == "sound" else _pick[part].color.to_html(false)
			for key: String in RoomMood.PARTS[part]:
				raw[key] = snappedf(_sliders[key].value, 0.001)
	return RoomMood.clean(raw)


func _changed(final: bool) -> void:
	if _filling:
		return
	var mood := _read()
	if not final:
		_mark()
		previewed.emit(mood)
	elif mood != _mood:
		_choose(mood)


func _choose(mood: Dictionary) -> void:
	_fill(mood)
	chosen.emit(mood)
