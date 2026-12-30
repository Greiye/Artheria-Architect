## The pools and hollows that open pipe ends reach, as Vessels for FlowSim. Each is
## looked at once, when Play starts: how far it can fill before it runs over, and how much
## every half-metre layer holds. What runs over a rim is lost.
class_name Basins

const CELL := Catalog.CELL
const CELL_VOLUME := CELL * CELL * CELL
const MOST_LAYERS := 40

## Vessel -> Array of layers, lowest first, each an Array of cell keys.
var layers: Dictionary[Vessel, Array] = {}

var _world: BuildWorld
var _found: Dictionary[int, Vessel] = {}  # by every cell up to the rim


func _init(world: BuildWorld) -> void:
	_world = world
	world._index_pieces()


## What FlowSim.start asks for.
func find(front: Vector3i, own: Vector3i) -> Dictionary:
	if not Liquids.in_range(front) or not Liquids.in_range(own):
		return {}
	var k := NodeKey.cell(front.x, front.y, front.z)
	var inside := NodeKey.cell(own.x, own.y, own.z)
	var dir := Liquids.STEPS.find(k - inside)
	if not _world._takes_liquid(k) or not _passes(inside, dir):
		if not _world.liquids.cells.has(inside):
			return {}
		k = inside  # the end touches the wall or floor of the pool it is in
	while not _found.has(k) and not _world.liquids.cells.has(k) and _passes(k, Liquids.DOWN):
		k -= Liquids.STEP_Y
		if NodeKey.cell_of(k).y <= 1 - Liquids.YOFF:
			return {"vessel": null, "land": NodeKey.cell_of(k).y * CELL}
	var land := NodeKey.cell_of(k).y * CELL
	return {"vessel": _found[k] if _found.has(k) else _survey(k), "land": land}


func _passes(k: int, dir: int) -> bool:
	return _world.open_to_liquid(k, dir) and not _world._piece_between(k, k + Liquids.STEPS[dir])


func _fill(k: int) -> Array[int]:
	return _world.liquids.fill_keys(NodeKey.cell_of(k), _passes)


static func _y(k: int) -> int:
	return NodeKey.cell_of(k).y


## The vessel around a cell where something would come to rest; null on open ground.
func _survey(k: int) -> Vessel:
	var liquids := _world.liquids
	var wet := liquids.cells.has(k)
	var own: Array[int]
	if wet:
		own = liquids.pool(k)
	else:
		own = _fill(k)
		if own.is_empty():
			return null
		var lowest: int = own.reduce(func(a: int, b: int) -> int: return b if _y(b) < _y(a) else a)
		if _found.has(lowest):
			return _found[lowest]
		if liquids.cells.has(lowest):
			return _survey(lowest)
		own = _fill(lowest)
	var volume := own.size() * CELL_VOLUME if wet else 0.0
	var by_height := {}
	var known := {}
	for c in own:
		by_height.get_or_add(_y(c), []).append(c)
		known[c] = true
	_raise(by_height, known)

	var heights := by_height.keys()
	heights.sort()
	var stack := []
	var tops := PackedFloat64Array()
	var sizes := PackedFloat64Array()
	for y: int in heights:
		stack.append(by_height[y])
		tops.append(y * CELL + Liquids.SURFACE)
		sizes.append(by_height[y].size() * CELL_VOLUME)
	var vessel := Vessel.new(heights[0] * CELL, tops, sizes)
	if wet:
		vessel.fill(Liquids.SKINS[liquids.cells[k]].id, volume)
	for c: int in known:
		_found[c] = vessel
	layers[vessel] = stack
	return vessel


## Add layers until it would run over a rim, into a hollow beside it or another pool.
func _raise(by_height: Dictionary, known: Dictionary) -> void:
	for i in MOST_LAYERS:
		var top: int = by_height.keys().max()
		var way := -1
		for c: int in by_height[top]:
			if _passes(c, Liquids.UP):
				way = c + Liquids.STEP_Y
				break
		if way < 0:
			return
		var more := _fill(way).filter(func(c: int) -> bool: return not known.has(c))
		if more.is_empty() or more.any(func(c: int) -> bool:
				return _y(c) <= top or _found.has(c) or _world.liquids.cells.has(c)):
			return
		by_height[top + 1] = more
		for c: int in more:
			known[c] = true
