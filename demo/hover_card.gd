## A card at the cursor that tells what the prop or machine part under it is, what it
## does and how it is doing. It comes up when the cursor rests on one for a moment, in
## every tool, and takes no clicks.
class_name HoverCard
extends PanelContainer

const WAIT := 0.45  ## seconds on the same part
const LOOK := 0.2  ## seconds between two looks at what a part is doing
const WIDE := 270.0
const QUIET := Color(0.66, 0.72, 0.74)

var m: Main
var over := 0  ## decor id under the cursor

var _rested := 0.0
var _since := 0.0
var _mouse := Vector2.INF
var _title := BuilderUi.label("", 15)
var _state := BuilderUi.label("", 12)
var _about := BuilderUi.label("", 12)
var _facts := BuilderUi.label("", 11)


func _init(main: Main) -> void:
	m = main
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	var list := VBoxContainer.new()
	list.mouse_filter = MOUSE_FILTER_IGNORE
	list.add_theme_constant_override("separation", 3)
	add_child(list)
	_state.add_theme_color_override("font_color", BuilderUi.ACCENT)
	_facts.add_theme_color_override("font_color", QUIET)
	for l: Label in [_title, _state, _about, _facts]:
		l.mouse_filter = MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = WIDE
		list.add_child(l)


func _process(delta: float) -> void:
	if m.player.playing or m.machines.demo.visible or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) \
			or get_viewport().gui_get_hovered_control() != null:
		close()
		return
	_since += delta
	if m.tools.mouse != _mouse or _since >= LOOK:
		_since = 0
		var moved := m.tools.mouse != _mouse
		_mouse = m.tools.mouse
		var now := part_at(_mouse)
		if now != over:
			close()
			over = now
		elif visible:
			_state.text = state_of(over)
			_state.visible = _state.text != ""
			if moved:
				_put()
	if over == 0 or visible:
		return
	_rested += delta
	if _rested >= WAIT:
		open(over)


func part_at(screen: Vector2) -> int:
	var hit := m.tools.hit_at(screen)
	return hit.decor_id if hit != null and not hit.riding else 0


func close() -> void:
	visible = false
	over = 0
	_rested = 0


func open(id: int) -> void:
	var d: Variant = m.world.decor_by_id(id)
	if d == null:
		return
	over = id
	var type := DecorShape.type_of(d)
	_title.text = PartInfo.name_of(type)
	_about.text = PartInfo.about(type)
	_state.text = state_of(id)
	_state.visible = _state.text != ""
	_facts.text = "\n".join(settings_of(d) + links_of(id) + PartInfo.facts(type))
	visible = true
	_put()


## Beside the cursor, and never off the screen or over the dock.
func _put() -> void:
	size = Vector2.ZERO
	var room := get_viewport_rect().size
	room.y = m.ui.dock.global_position.y
	var at := _mouse + Vector2(20, 16)
	if at.x + size.x > room.x - 6:
		at.x = _mouse.x - size.x - 14
	at.y = clampf(at.y, 6, maxf(6, room.y - size.y - 6))
	position = at


## What it is doing now.
func state_of(id: int) -> String:
	var said := m.machines.state_of(id).trim_prefix(_title.text + ": ")
	return said.left(1).to_upper() + said.substr(1)


## What was set on it.
static func settings_of(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for s in PartSettings.of(d):
		if s.saved(s.now) != null:
			out.append("%s: %s" % [s.title, s.texts[s.now]])
	return out


func links_of(id: int) -> Array[String]:
	var to: Array[String] = []
	var from: Array[String] = []
	for l: MachineSite.LogicLink in m.world.links:
		if l.from == id:
			to.append(PartInfo.name_of(DecorShape.type_of(m.world.decor_by_id(l.to))).to_lower())
		elif l.to == id:
			from.append(PartInfo.name_of(DecorShape.type_of(m.world.decor_by_id(l.from))).to_lower())
	var out: Array[String] = []
	if not to.is_empty():
		out.append("Linked to %s" % ", ".join(to.slice(0, 4)))
	if not from.is_empty():
		out.append("Linked from %s" % ", ".join(from.slice(0, 4)))
	return out
