## The View menu: switches for what is drawn, each with a tick. The menu's button is
## marked while the building isn't drawn as usual, so walls that are down aren't forgotten.
class_name ViewMenu
extends MenuButton

const AGAINST := {"walls": "cutaway", "cutaway": "walls"}  ## one or the other, or neither
const BUILDING: Array[String] = ["walls", "cutaway", "textures", "react"]  ## what the mark goes by

var _names: Array[String] = []  # by row
var _put: Dictionary[String, Callable] = {}
var _usual: Dictionary[String, bool] = {}


func _init() -> void:
	text = "View"
	flat = false
	focus_mode = FOCUS_NONE
	get_popup().hide_on_checkable_item_selection = false
	get_popup().index_pressed.connect(func(i: int) -> void:
		if get_popup().is_item_checkable(i):
			switch(_names[i], not get_popup().is_item_checked(i))
		else:
			_put[_names[i]].call())


## put: called with whether it is on now.
func add(name: String, title: String, on: bool, put: Callable, tip := "") -> void:
	_names.append(name)
	_put[name] = put
	_usual[name] = on
	get_popup().add_check_item(title)
	get_popup().set_item_checked(-1, on)
	get_popup().set_item_tooltip(-1, tip)


## A row without a tick.
func add_action(name: String, title: String, put: Callable, tip := "") -> void:
	_names.append(name)
	_put[name] = put
	get_popup().add_item(title)
	get_popup().set_item_tooltip(-1, tip)


func is_on(name: String) -> bool:
	return get_popup().is_item_checked(_names.find(name))


func switch(name: String, on: bool) -> void:
	if is_on(name) == on:
		return
	if on and AGAINST.has(name):
		switch(AGAINST[name], false)
	get_popup().set_item_checked(_names.find(name), on)
	_put[name].call(on)
	var usual := BUILDING.all(func(n: String) -> bool: return is_on(n) == _usual[n])
	if usual:
		remove_theme_stylebox_override("normal")
	else:
		add_theme_stylebox_override("normal", BuilderUi.marked())
