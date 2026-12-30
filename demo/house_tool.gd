## The Generate tab: the generated building in hand. SiteTools shows and places it like
## a blueprint. Placing one brings up the next.
class_name HouseTool
extends Node

var m: Main
var size := "Medium"
var floors := 2
var number := randi() % 10000

var _made: Blueprint
var _for: Array = []


func _init(main: Main) -> void:
	m = main


func blueprint() -> Blueprint:
	var want := [m.tools.id, size, floors, number]
	if want != _for:
		_for = want
		_made = HouseGen.make(m.tools.id, HouseGen.SIZES[size], floors, number)
	return _made


func another() -> void:
	number = (number + 1) % 10000
	m.tools.forget_ghost()


## Put the one in hand among the saved blueprints.
func keep() -> void:
	var b := blueprint()
	b.name = m.sites.blueprints.free_name(b.name)
	_for = []
	m.ui.tab = "Blueprints"
	m.sites._keep(b, "Kept")
