## Edit > Stretch: drag one side of a beam, post, floor or shaft to make it longer or
## shorter. The other side stays where it is, and a drag is one undo step.
class_name StretchTool
extends Node

const Kind := BuildTools.Kind
const HINT := "Drag the end of a beam, pole, pipe, ladder, floor, wall, roof tile or shaft. The other end stays."

var m: Main

var _from: Stretch.Target = null  # while dragging
var _axis := 0
var _way := 1
var _grabbed := Vector3.ZERO
var _to: Stretch.Target = null


func _init(main: Main) -> void:
	m = main


func dragging() -> bool:
	return _from != null


func cancel() -> void:
	_from = null
	_to = null


func click(hit: Picker.Hit, pressed: bool) -> bool:
	if m.tools.kind != Kind.STRETCH:
		return false
	if pressed:
		_from = _target(hit)
		_to = null
		if _from == null:
			m.say(HINT)
			return true
		var side := _from.grab(hit.point)
		_axis = side[0]
		_way = side[1]
		_grabbed = hit.point
	elif _from != null:
		_follow()
		var to := _to
		var changed := to != null and to.size != _from.size
		cancel()
		if changed:
			var problem := m.world.stretch(to)
			if problem == "":
				m.changed()
			m.say(problem if problem != "" else _name(to))
	return true


func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != Kind.STRETCH:
		return false
	var over := _target(hit)
	if over == null:
		m.ghost.clear()
	else:
		var side := over.grab(hit.point)
		var size := over.size + Vector3.ONE * 0.04
		size[side[0]] = 0.1
		m.ghost.show_turned(over.at.basis, over.side(side[0], side[1]), size, true)
		m.say("%s. Drag this side." % _name(over))
	return true


## While dragging: the length the cursor asks for.
func show_drag() -> void:
	var before := _to
	_follow()
	if _to == null or before != null and before.size == _to.size:
		return
	var problem := m.world.stretch_problem(_to)
	m.ghost.show_turned(_to.at.basis, _to.at.origin, _to.size + Vector3.ONE * 0.02, problem == "")
	m.say(_name(_to) if problem == "" else problem)


static func _name(t: Stretch.Target) -> String:
	var sizes: PackedStringArray = []
	for axis: int in t.axes:
		sizes.append(String.num(t.size[axis], 2))
	return "%s %s m" % [t.name, " x ".join(sizes)]


func _target(hit: Picker.Hit) -> Stretch.Target:
	return Stretch.target(m.world, hit.key, hit.decor_id) if hit != null else null


## Where the cursor's ray passes closest to the line the side moves along.
func _follow() -> void:
	var o := m.camera.project_ray_origin(m.tools.mouse) - _grabbed
	var d := m.camera.project_ray_normal(m.tools.mouse)
	var along := _from.at.basis[_axis] * _way
	var slant := d.dot(along)
	var flat := 1 - slant * slant
	if flat < 0.01:  # looking straight down the line: no telling how far
		return
	var moved := (o.dot(along) - o.dot(d) * slant) / flat
	_to = _from.to(_axis, _way, _from.fit(_from.size[_axis] + moved))
