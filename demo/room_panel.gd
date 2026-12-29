## The list of rooms, best first. Click one to select it: the panel then shows its
## rating and `rows`, where other components add their controls once and refill them on
## `room_selected`. The selection follows the room through edits.
class_name RoomPanel
extends VBoxContainer

## Another room was selected, or the selected one was worked out again. Null = none.
signal room_selected(room: Rooms.Room)

const LIST_HEIGHT := 150.0

var selected: Rooms.Room = null
## Controls for the selected room; hidden while none is.
var rows := VBoxContainer.new()

var _view: RoomView
var _list := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _note := Label.new()
var _detail := Label.new()


func _init(view: RoomView) -> void:
	_view = view
	custom_minimum_size.x = 280
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
	for l: Label in [_note, _detail]:
		l.add_theme_font_size_override("font_size", 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for c: Control in [_scroll, _note, _detail, rows]:
		add_child(c)
	view.changed.connect(_refill)
	_refill()


func select(room: Rooms.Room) -> void:
	selected = room
	_show_selected()
	room_selected.emit(room)


func _refill() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var rooms := _view.rooms
	var found: Rooms.Room = null
	if rooms != null:
		found = same_room(selected, rooms.list)
		for r in rooms.list:
			var b := Button.new()
			b.text = "%s %s  %.0f m²" % [r.name, RoomView.stars_text(r.stars), r.area]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 12)
			b.pressed.connect(func() -> void: select(null if r == selected else r))
			b.set_meta("room", r)
			_list.add_child(b)
	_note.text = _view.note()
	_note.visible = _note.text != ""
	_scroll.visible = _list.get_child_count() > 0
	_scroll.custom_minimum_size.y = minf(LIST_HEIGHT, _list.get_combined_minimum_size().y)
	if found != selected:
		select(found)
	else:
		_show_selected()


func _show_selected() -> void:
	for b: Button in _list.get_children():
		b.set_pressed_no_signal(b.get_meta("room") == selected)
	_detail.visible = selected != null
	rows.visible = selected != null
	if selected == null:
		return
	var parts: Array[String] = ["Bonus +%d%%" % roundi(selected.bonus * 100) if selected.bonus > 0 else "No bonus"]
	if selected.advice != "":
		parts.append("next star: " + selected.advice)
	_detail.text = " · ".join(parts)


## The room that shares most floor with an earlier one, or null.
static func same_room(old: Rooms.Room, now: Array[Rooms.Room]) -> Rooms.Room:
	if old == null:
		return null
	var cells := {}
	for c in old.cells:
		cells[c] = true
	var best: Rooms.Room = null
	var most := 0
	for r in now:
		if absf(r.floor_y - old.floor_y) > 0.1:
			continue
		var shared := 0
		for c in r.cells:
			if cells.has(c):
				shared += 1
		if shared > most:
			most = shared
			best = r
	return best
