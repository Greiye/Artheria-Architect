## Tools for liquids: fill a basin, place liquid blocks, change a pool's skin and drain
## it. BuildTools hands clicks and ghosts here; the functions answer true when the tool
## in hand is one of these.
class_name LiquidTools
extends Node

const Kind := BuildTools.Kind
const TOOLS := [Kind.FILL, Kind.POUR, Kind.RESKIN, Kind.DRAIN]

var m: Main
var skin := 0

var _from: Variant = null  # Vector3i while a rectangle of blocks is dragged
# The last search, kept until the cell or the world changes: a big one takes 10 ms.
var _found: Array[int] = []
var _found_for: Array = []


func _init(main: Main) -> void:
	m = main


func busy() -> bool:
	return _from != null


func cancel() -> void:
	_from = null


## Do clicks of this tool land on liquid, or go through it to what is below?
static func hits_liquid(kind: Kind) -> bool:
	return kind in TOOLS or kind == Kind.CARVE


func click(hit: Picker.Hit, pressed: bool) -> bool:
	var tool := m.tools.kind
	if not tool in TOOLS:
		return false
	if hit == null:
		if not pressed:
			_from = null
		return true
	if tool == Kind.POUR:
		if pressed:
			_from = _cell(hit)
		elif _from != null:
			var keys := _block(hit)
			_from = null
			_done(m.world.pour_liquid(keys, skin), "Placed", "Something is already there.")
	elif pressed:
		var keys := _target(hit)
		match tool:
			Kind.FILL:
				_done(m.world.pour_liquid(keys, skin), "Filled",
						"It would run out here. Close the gaps, or click lower in the basin."
						if keys.is_empty() else "Already filled to here.")
			Kind.RESKIN:
				_done(m.world.pour_liquid(keys, skin), "Changed",
						"Click a pool to change it." if keys.is_empty() else "It is %s already." % _name())
			Kind.DRAIN:
				_done(0 if keys.is_empty() else m.world.drain_liquid(keys[0]), "Drained", "Click a pool to drain it.")
	return true


func _name() -> String:
	return Liquids.SKINS[skin].name.to_lower()


func _done(cells: int, what: String, why_not: String) -> void:
	if cells == 0:
		m.say(why_not)
		return
	m.changed()
	var volume := "%.1f m³" % (cells * pow(Catalog.CELL, 3))
	m.say("Drained %s." % volume if what == "Drained" else "%s: %s of %s." % [what, volume, _name()])


## The free cell in front of the face that was hit.
func _cell(hit: Picker.Hit) -> Vector3i:
	var at := Vector3i(((hit.point + hit.normal * 0.26) / Catalog.CELL).floor())
	at.y = maxi(m.sites.ground_level(hit.point), at.y)
	return at


## One layer of blocks from where the drag began to the cursor.
func _block(hit: Picker.Hit) -> Array[int]:
	var to := _cell(hit)
	var from: Vector3i = to if _from == null else _from
	var keys: Array[int] = []
	for x in range(mini(from.x, to.x), maxi(from.x, to.x) + 1):
		for z in range(mini(from.z, to.z), maxi(from.z, to.z) + 1):
			keys.append(NodeKey.cell(x, from.y, z))
	return keys


## The cells a click would fill, or the pool under the cursor.
func _target(hit: Picker.Hit) -> Array[int]:
	var fill := m.tools.kind == Kind.FILL
	var at: Variant = _cell(hit) if fill else hit.liquid
	var now := [fill, at, m.world.version, m.world.terrain.version, m.world.liquids, m.world.liquids.version]
	if now != _found_for:
		_found_for = now
		_found = m.world.liquid_fill(at) if fill else m.world.liquids.pool(at)
	return _found


func show_ghost(hit: Picker.Hit) -> bool:
	var tool := m.tools.kind
	if not tool in TOOLS:
		return false
	var keys := _block(hit) if tool == Kind.POUR else _target(hit)
	if keys.is_empty():
		if tool == Kind.FILL:
			m.ghost.show_box(AABB(Vector3(_cell(hit)) * Catalog.CELL, Vector3.ONE * Catalog.CELL), false)
		else:
			m.ghost.clear()
		return true
	var some := {}
	for k in keys:
		some[k] = 0
	var boxes: Array[AABB] = []
	for b in Liquids.boxes_of(some):
		boxes.append(AABB(Vector3(b.at) * Catalog.CELL, Vector3(b.size) * Catalog.CELL).grow(0.005))
	m.ghost.show_boxes(boxes, tool != Kind.DRAIN)
	return true
