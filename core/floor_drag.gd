class_name FloorDrag
## One drag lays one floor: a rectangle of blocks a single layer thick, at one level.
## Blocks and not floor tiles, so the mesher merges the slab into one surface, and saves
## and exports need no new field. Works out the level, the blocks, and whether they hold.

## Floor blocks: one click lays a square, with sides of so many cells.
const BLOCKS := {"floorBlockHalf": 1, "floorBlock1": 2, "floorBlock2": 4, "floorBlock4": 8}
const BLOCK_NAMES := {"floorBlockHalf": "Floor block 0.5 m", "floorBlock1": "Floor block 1 m",
	"floorBlock2": "Floor block 2 m", "floorBlock4": "Floor block 4 m"}
const MAX_SIDE := 128 ## cells (64 m), so a drag toward the horizon stays finite


class Plan:
	var keys: Array[int] = [] ## the empty cells the floor fills
	var from := Vector3i.ZERO      ## lowest cell of the rectangle
	var size := Vector2i.ZERO      ## cells along x and z, after the size limit
	var falling := 0               ## how many of the new cells nothing would hold up

	func ok() -> bool:
		return not keys.is_empty() and falling == 0

	func box() -> AABB:
		return AABB(Vector3(from) * 0.5, Vector3(size.x, 1, size.y) * 0.5)


## Level for a drag starting at `point`. On the ground the floor lies flush with it, as a
## room's floor does. On an existing floor it carries on at that floor's level. On anything
## else (a wall top, a step) it lies on top. `ground` is the ground's cell level there.
static func level_at(cells: Dictionary, hit_cell: Variant, on_ground: bool, point: Vector3, ground: int) -> int:
	if on_ground:
		return ground - 1
	if hit_cell != null:
		var c: Vector3i = hit_cell
		if _is_floor(cells, NodeKey.cell(c.x, c.y, c.z)):
			return c.y
	return maxi(ground, roundi(point.y / 0.5))


## The square of a floor block over a point, on a grid of its own size, so that blocks
## laid side by side join up.
static func block(world: BuildWorld, point: Vector3, side: int, level: int, mat: Catalog.MaterialDef) -> Plan:
	var at := Vector2i((Vector2(point.x, point.z) / (side * 0.5)).floor()) * side
	return plan(world, at, at + Vector2i(side, side), level, mat)


## A floor is at least 2 x 2 cells; the top of a block wall is one cell wide.
static func _is_floor(cells: Dictionary, k: int) -> bool:
	for dx: int in [-NodeKey.DX, NodeKey.DX]:
		for dz: int in [-NodeKey.DZ, NodeKey.DZ]:
			if cells.has(k + dx) and cells.has(k + dz) and cells.has(k + dx + dz):
				return true
	return false


## The floor between grid points a and b (cell corners, x and z) at a level.
static func plan(world: BuildWorld, a: Vector2i, b: Vector2i, level: int, mat: Catalog.MaterialDef) -> Plan:
	var p := Plan.new()
	var d := (b - a).clamp(Vector2i(-MAX_SIDE, -MAX_SIDE), Vector2i(MAX_SIDE, MAX_SIDE))
	var lo := a.min(a + d)
	p.from = Vector3i(lo.x, level, lo.y)
	p.size = d.abs()
	var cells: Dictionary = world.cells
	for x in p.size.x:
		var k := NodeKey.cell(lo.x + x, level, lo.y)
		for z in p.size.y:
			if not cells.has(k):
				p.keys.append(k)
			k += NodeKey.DZ
	if not p.keys.is_empty() and not _on_level_ground(world, level):
		p.falling = _count_falling(world, p, mat)
	return p


static func _on_level_ground(world: BuildWorld, level: int) -> bool:
	return world.terrain.is_level() and level * 0.5 <= 0.05


## Same rule as BuildWorld's support graph, on the rectangle only: a block takes its best
## neighbour's support less the material's loss. Sideways loss is the same at every step,
## so sweeping there and back settles the slab without a queue.
static func _count_falling(world: BuildWorld, p: Plan, mat: Catalog.MaterialDef) -> int:
	var nx := p.size.x
	var nz := p.size.y
	var s := PackedFloat64Array()
	s.resize(nx * nz)
	var fixed := PackedByteArray() # already built, or standing on the ground
	fixed.resize(nx * nz)
	var side: float = mat.h_loss * mat.max_support
	var up: float = mat.v_loss * mat.max_support
	var level_ground: bool = world.terrain.is_level()
	for x in nx:
		var k := NodeKey.cell(p.from.x + x, p.from.y, p.from.z)
		for z in nz:
			var i := x * nz + z
			if world.cells.has(k):
				s[i] = minf(world.support.get(k, 0.0), mat.max_support)
				fixed[i] = 1
			elif not level_ground and world.grounded(k):
				s[i] = mat.max_support
				fixed[i] = 1
			else:
				s[i] = _held_by(world, k, mat.max_support, side, up)
			k += NodeKey.DZ
	_add_pieces(world, p, mat, s, fixed)

	var changed := true
	while changed: # one round for an open rectangle, more only around obstacles
		changed = false
		for i in nx * nz:
			if fixed[i] == 0:
				var best := s[i]
				if i >= nz: best = maxf(best, s[i - nz] - side)
				if i % nz > 0: best = maxf(best, s[i - 1] - side)
				if best > s[i]:
					s[i] = best
					changed = true
		for i in range(nx * nz - 1, -1, -1):
			if fixed[i] == 0:
				var best := s[i]
				if i < nz * (nx - 1): best = maxf(best, s[i + nz] - side)
				if i % nz < nz - 1: best = maxf(best, s[i + 1] - side)
				if best > s[i]:
					s[i] = best
					changed = true

	var falling := 0
	for i in nx * nz:
		if fixed[i] == 0 and s[i] < mat.min_support:
			falling += 1
	return falling


## Support a new cell gets from the blocks and thin walls already around it.
static func _held_by(world: BuildWorld, k: int, top: float, side: float, up: float) -> float:
	var support: Dictionary = world.support
	var best := 0.0
	best = maxf(best, minf(maxf(support.get(k - NodeKey.DY, 0.0), support.get(k + NodeKey.DY, 0.0)), top) - up)
	for n: int in [k - NodeKey.DX, k + NodeKey.DX, k - NodeKey.DZ, k + NodeKey.DZ]:
		best = maxf(best, minf(support.get(n, 0.0), top) - side)
	if not world.walls.is_empty():
		for dy: int in [-NodeKey.DY, 0, NodeKey.DY]:
			# Edge walls on the cell's four sides: key -(cell * 2 + axis + 1).
			var w := (k + dy) * 2
			var held := maxf(maxf(support.get(-(w + 1), 0.0), support.get(-(w + 2 * NodeKey.DZ + 1), 0.0)),
				maxf(support.get(-(w + 2), 0.0), support.get(-(w + 2 * NodeKey.DX + 2), 0.0)))
			best = maxf(best, minf(held, top) - (side if dy == 0 else up))
	return best


## Poles, beams and wall panels the slab touches hold it too.
static func _add_pieces(world: BuildWorld, p: Plan, mat: Catalog.MaterialDef, s: PackedFloat64Array, fixed: PackedByteArray) -> void:
	var slab := p.box().grow(0.03)
	for id: int in world.pieces:
		var piece := world.pieces[id]
		var b: AABB = world.piece_aabb(piece)
		if not slab.intersects(b):
			continue
		var held: float = world.support.get(NodeKey.piece(id), 0.0)
		var lo := Vector3i(((b.position - Vector3.ONE * 0.03) / 0.5).floor())
		var hi := Vector3i(((b.end + Vector3.ONE * 0.03) / 0.5).ceil())
		for x in range(maxi(lo.x - p.from.x, 0), mini(hi.x - p.from.x, p.size.x)):
			for z in range(maxi(lo.z - p.from.z, 0), mini(hi.z - p.from.z, p.size.y)):
				var i := x * p.size.y + z
				if fixed[i] == 1:
					continue
				var way: Vector3 = (Vector3(p.from + Vector3i(x, 0, z)) + Vector3.ONE * 0.5) * 0.5 - piece.pos
				var l := maxf(way.length(), 1e-6)
				var loss: float = lerpf(mat.h_loss, mat.v_loss, absf(way.y) / l) * maxf(1.0, l / 0.5)
				s[i] = maxf(s[i], minf(held, mat.max_support) - loss * mat.max_support)
