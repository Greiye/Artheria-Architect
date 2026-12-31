## Lays wire or a rune line: drag along a floor, wall or ceiling. The run goes straight, then round one
## corner, and stops where something is in the way. Shift takes wire up instead. One drag
## is one undo step.
class_name WireTool
extends Node

const Kind := BuildTools.Kind
const C := Catalog.CELL
const MAX := 64  ## tiles each way

var m: Main
var _from: Variant = null  # Vector3 on the surface
var _normal := Vector3.UP
var _released := 0


func _init(main: Main) -> void:
	m = main


func _type() -> String:
	return Wires.RUNE if m.tools.id == "rune" else Wires.TYPE


func busy() -> bool:
	return _from != null


func cancel() -> void:
	_from = null


func click(hit: Picker.Hit, pressed: bool) -> bool:
	if m.tools.kind != Kind.WIRE:
		return false
	if pressed and hit != null:
		_from = hit.point
		_normal = _face(hit)
	elif not pressed and _from != null:
		var path := _path(_from, _end(), _normal)
		_from = null
		if Input.is_key_pressed(KEY_SHIFT):
			_take_up(path)
		else:
			_lay(path)
	return true


## The side of a wall, or straight up or down: a slope counts as a floor.
static func _face(hit: Picker.Hit) -> Vector3:
	var n := hit.normal
	if absf(n.y) > 0.5 or hit.ground:
		return Vector3.UP if n.y >= 0 or hit.ground else Vector3.DOWN
	return Vector3(signf(n.x), 0, 0) if absf(n.x) > absf(n.z) else Vector3(0, 0, signf(n.z))


## Where the cursor is on the plane the drag began on.
func _end() -> Vector3:
	var at: Variant = Plane(_normal, _from).intersects_ray(m.camera.project_ray_origin(m.tools.mouse),
			m.camera.project_ray_normal(m.tools.mouse))
	return _from if at == null else at


## Middles of the tiles from a to b, the longer way first.
func _path(a: Vector3, b: Vector3, normal: Vector3) -> Array[Vector3]:
	var out := normal.abs().max_axis_index()
	var axes := [0, 1, 2]
	axes.erase(out)
	var from := Vector3i((a / C).floor())
	var to := Vector3i((b / C).floor())
	if absi(to[axes[1]] - from[axes[1]]) > absi(to[axes[0]] - from[axes[0]]):
		axes.reverse()
	var cells: Array[Vector3i] = [from]
	var at := from
	for axis: int in axes:
		for i in mini(absi(to[axis] - from[axis]), MAX):
			at[axis] += signi(to[axis] - from[axis])
			cells.append(at)
	var path: Array[Vector3] = []
	for cell in cells:
		var p := (Vector3(cell) + Vector3.ONE / 2) * C
		p[out] = a[out]
		path.append(p)
	return path


## The tile for a place, on the ground where that is what it lies on.
func _tile(p: Vector3, normal: Vector3) -> Dictionary:
	var ground := m.world.terrain
	if normal != Vector3.UP or ground.is_level():
		return Wires.entry(p, normal, _type())
	var q := Vector3(p.x, ground.height_at(p.x, p.z), p.z)
	if m.world.touches_anything(AABB(p - Vector3.ONE * 0.02, Vector3.ONE * 0.04)):
		return Wires.entry(p, normal, _type())
	return Wires.entry(q, normal, _type())


## Entries for the tiles that can go down, up to the first one that can't.
func _tiles(path: Array[Vector3]) -> Array[Dictionary]:
	var there := _placed()
	var tiles: Array[Dictionary] = []
	for p in path:
		var tile := _tile(p, _normal)
		if there.has(_place_of(tile)):
			continue
		var front := Vector3i(((p + _normal * 0.1) / C).floor())
		if m.world.has(NodeKey.cell(front.x, front.y, front.z)) or not m.world.mounted(tile):
			break
		tiles.append(tile)
	return tiles


func _placed() -> Dictionary:
	var there := {}
	for d: Variant in m.world.decor:
		if Wires.is_wire(d):
			there[_place_of(d)] = DecorShape.id_of(d)
	return there


static func _place_of(d: Dictionary) -> Vector4i:
	var at := Vector3i((DecorShape.bounds(d).get_center() * 10).round())
	return Vector4i(at.x, at.y, at.z, Wires.normal_of(d).abs().max_axis_index())


func _lay(path: Array[Vector3]) -> void:
	var tiles := _tiles(path)
	if tiles.is_empty():
		m.say(MachineCatalog.parts[_type()].name + " lies on a floor, wall or ceiling. There is some here already, or nothing to hold it.")
		return
	m.world.place_all_decor(tiles)
	m.changed()
	var run: Wires.Run = m.machines.wires.run_of.get(DecorShape.id_of(m.world.decor[-1]))
	var parts := {}
	for joint in m.machines.wires.joints:
		if run.tiles.has(joint.x) and not m.machines.wires.run_of.has(joint.y):
			parts[joint.y] = true
	m.say("%.1f m of %s. It touches %s." % [tiles.size() * C, MachineCatalog.parts[_type()].name.to_lower(),
			"no parts yet: run it up to them" if parts.is_empty() else ", ".join(parts.keys().map(m.machines._name))])


func _take_up(path: Array[Vector3]) -> void:
	var there := _placed()
	var ids := []
	for p in path:
		var at := _place_of(_tile(p, _normal))
		if there.has(at):
			ids.append(there[at])
	if ids.is_empty():
		m.say("No wire there. Without Shift, a drag lays some.")
		return
	m.world.remove_things([], ids)
	m.changed()
	m.say("%.1f m of wire taken up." % (ids.size() * C))


func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != Kind.WIRE:
		return false
	var off := Input.is_key_pressed(KEY_SHIFT)
	var path: Array[Vector3]
	if _from == null:
		_normal = _face(hit)
		path = _path(hit.point, hit.point, _normal)
	else:
		path = _path(_from, _end(), _normal)
	var boxes: Array[AABB] = []
	if off:
		for p in path:
			boxes.append(DecorShape.bounds(_tile(p, _normal)).grow(0.01))
	else:
		for tile in _tiles(path):
			boxes.append(DecorShape.bounds(tile).grow(0.01))
	if boxes.is_empty():
		m.ghost.show_box(DecorShape.bounds(_tile(path[0], _normal)).grow(0.01), false)
	else:
		m.ghost.show_boxes(boxes, not off)
	return true


## Releases that happened over the UI.
func _process(_delta: float) -> void:
	_released = 0 if _from == null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else _released + 1
	if _released > 2:
		m.tools.cancel()
