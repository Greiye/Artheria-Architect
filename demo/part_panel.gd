## The settings of the selected machine part, above the dock. With several parts of one
## type selected a change goes to all of them, as one undo step.
class_name PartPanel
extends PanelContainer

var m: Main
var ids: Array[int] = []
var waiting := false  ## the next key pressed becomes the part's key

var _shown: Array = []  # the entries the rows were made for
var _list := VBoxContainer.new()


func _init(main: Main) -> void:
	m = main
	visible = false
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_list.custom_minimum_size.x = 286
	add_child(_list)


## Show what belongs to the selection, or nothing.
func refresh() -> void:
	var entries := []
	if m.tools.kind == BuildTools.Kind.SELECT and not m.player.playing:
		entries = m.select.ids.keys().map(m.world.decor_by_id).filter(func(d: Variant) -> bool: return d != null)
	if entries.any(func(d: Dictionary) -> bool: return d.type != entries[0].type):
		entries.clear()
	var same := entries.size() == _shown.size()
	for i in entries.size() if same else 0:
		same = same and is_same(entries[i], _shown[i])
	if same:
		return
	_shown = entries
	waiting = false
	ids.assign(entries.map(DecorShape.id_of))
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	visible = false
	if entries.is_empty():
		return
	var first: Dictionary = entries[0]
	var settings := PartSettings.of(first)
	if settings.is_empty() and not PartSettings.takes_key(first):
		return
	var title: String = MachineCatalog.def_of(first).name
	_list.add_child(BuilderUi.label(title if ids.size() == 1 else "%s, %d of them" % [title, ids.size()], 15))
	for s in settings:
		_add_row(s)
	if PartSettings.takes_key(first):
		_add_key(first)
	visible = true
	_fit()


## As small as its rows, at the right under the budget meter.
func _fit() -> void:
	var top := m.ui.budget.position.y + m.ui.budget.size.y + 8
	offset_left = -10
	offset_right = -10
	offset_top = top
	offset_bottom = top


func _line(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := BuilderUi.label(title, 13)
	name.custom_minimum_size.x = 88
	row.add_child(name)
	_list.add_child(row)
	return row


func _add_row(s: PartSettings.Setting) -> void:
	var row := _line(s.title)
	row.name = s.field
	if s.values.size() == 2:
		var other := 1 - s.now
		var b := BuilderUi.button(s.texts[s.now], _put.bind(s.field, s.saved(other)), "Click for: %s" % s.texts[other])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		return
	for step: int in [-1, 1]:
		var to := s.now + step
		var b := BuilderUi.button("−" if step < 0 else "+", func() -> void: _put(s.field, s.saved(to)))
		b.disabled = to < 0 or to >= s.values.size()
		b.custom_minimum_size.x = 30
		row.add_child(b)
	var value := BuilderUi.label(s.texts[s.now], 13)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	row.move_child(value, 2)


func _add_key(d: Dictionary) -> void:
	var row := _line("Key in Play")
	row.name = "key"
	var key := PartSettings.key_of(d)
	var b := BuilderUi.button("None" if key == KEY_NONE else OS.get_keycode_string(key), func() -> void: pass,
			"Pressing it in Play works the part from anywhere")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		waiting = true
		b.text = "Press a key...")
	row.add_child(b)
	if key != KEY_NONE:
		row.add_child(BuilderUi.button("×", _put.bind("key", null), "No key"))


func _put(field: String, value: Variant) -> void:
	m.world.set_decor_fields(ids, field, value)
	m.changed()


func _input(e: InputEvent) -> void:
	if not waiting:
		return
	if e is InputEventMouseButton and e.pressed:
		waiting = false
		_shown = []
		refresh.call_deferred()
		return
	if not e is InputEventKey or not e.pressed or e.echo:
		return
	get_viewport().set_input_as_handled()
	if e.keycode == KEY_ESCAPE:
		waiting = false
		_shown = []
		refresh()
	elif e.keycode in PartSettings.TAKEN:
		m.say("%s is already used in Play. Press another key." % OS.get_keycode_string(e.keycode))
	else:
		_put("key", OS.get_keycode_string(e.keycode))
