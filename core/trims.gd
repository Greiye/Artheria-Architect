## What makes a building look cared for: a frame round every opening it made, a curved
## top on the ways through, corner stones on masonry and a stone footing on the ground.
##
## Worked out from the blocks each time a chunk is drawn, and never saved, so it can't
## go stale. All of it goes into the chunk's own mesh: no extra draw calls.
class_name Trims

const CELL := Catalog.CELL
const MASONRY: Array[String] = ["stone", "brick", "marble"]
const STONE := "#b9b8ae"
const TIMBER := "#6f4a2c"

const BAND := 0.14  # width of a frame
const LIP := 0.04  # how far things stand out from the wall
const FOOT_HIGH := 0.22
const FOOT_LIP := 0.07
const LONG := 0.42  # corner stones, on alternate faces
const SHORT := 0.24
const STONE_HIGH := 0.44
const ARCH_STEPS := 6

static var _looks := {}  # css to [color, uv]


static func _look(css: String, mat: String) -> Array:
	if not _looks.has(css):
		var tile := BuilderCatalog.tile_for_material(mat)
		_looks[css] = [BuilderCatalog.color(css, Color.WHITE), Vector2(tile, BuilderCatalog.TILE_LUM[tile])]
	return _looks[css]


static func add(m: MeshData, world: BuildWorld, chunk: int, hide_above := INF) -> void:
	for made: Reactions.Reaction in world.reactions:
		var box := made.site.box()
		if not made.plain and BuildWorld.chunk_at(box.get_center()) == chunk and box.position.y < hide_above:
			_opening(m, world, made)
	_corners_and_footing(m, world, chunk, hide_above)


# ---------- openings ----------
## Drawn in the plane of the wall: `o` is the middle of the opening's foot, `u` runs
## along the wall, `n` through it.
static func _opening(m: MeshData, world: BuildWorld, made: Reactions.Reaction) -> void:
	var s := made.site
	var box := s.box()
	var u := Vector3.RIGHT if s.axis == 0 else Vector3.BACK
	var n := Vector3.UP.cross(u)
	var deep := (world.thin if s.thick == 0 else s.thick * CELL) / 2
	var foot := box.get_center() - Vector3(0, box.size.y / 2, 0)
	var half := s.width * CELL / 2
	var high := s.rows * CELL
	var wall := _wall_beside(world, s)
	var look := _look(STONE, "stone") if wall != null and wall.mat in MASONRY else _look(TIMBER, "core")
	var out := deep + LIP
	if s.kind == DoorwayFinder.Kind.GAP:
		return
	if s.kind == DoorwayFinder.Kind.ARCH:
		_arch(m, foot, u, n, half, high, deep, look, wall)
		return
	# A frame: beams beside, above and, for a window, below. Joined sides have none.
	var open := _open_sides(world, made)
	var window := s.rows < DoorwayFinder.DOOR_ROWS
	var left := -half - (0.0 if open & FrameFitter.LEFT else BAND)
	var right := half + (0.0 if open & FrameFitter.RIGHT else BAND)
	if not open & FrameFitter.LEFT:
		_beam(m, foot, u, n, Vector2(-half - BAND, 0), Vector2(-half, high), out, look)
	if not open & FrameFitter.RIGHT:
		_beam(m, foot, u, n, Vector2(half, 0), Vector2(half + BAND, high), out, look)
	if not open & FrameFitter.UP:
		_beam(m, foot, u, n, Vector2(left, high), Vector2(right, high + BAND), out, look)
	if window and not open & FrameFitter.DOWN:
		_beam(m, foot, u, n, Vector2(left, -BAND / 2), Vector2(right, 0), out + LIP, look)


## Which sides run on into the next window, seen along u instead of from the piece.
static func _open_sides(world: BuildWorld, made: Reactions.Reaction) -> int:
	if made.doors.is_empty():
		return 0
	var sides: int = world.joined.get(made.doors[0], 0)
	var p: BuildWorld.PieceNode = world.pieces.get(made.doors[0])
	if sides & 3 in [1, 2] and p != null and p.at.basis.x[made.site.axis * 2] < 0:
		sides ^= 3
	return sides


## A block or wall next to the opening, for its material and paint, or null.
static func _wall_beside(world: BuildWorld, s: DoorwayFinder.Site) -> RefCounted:
	for at: Vector2i in [Vector2i(s.start, s.base + s.rows), Vector2i(s.start - 1, s.base),
			Vector2i(s.start + s.width, s.base)]:
		var node := world.node_of(DoorwayFinder._keys(s, at.x, at.y)[0])
		if node != null:
			return node
	return null


## A bar through the wall, from one corner to the other in (along, up).
static func _beam(m: MeshData, o: Vector3, u: Vector3, n: Vector3, a: Vector2, b: Vector2, out: float, look: Array) -> void:
	_strip(m, o, u, n, [a, Vector2(b.x, a.y)], [Vector2(a.x, b.y), b], out, look, true)


## A way through: the wall's own material fills the upper corners down to the curve,
## and a band follows jambs and curve.
static func _arch(m: MeshData, o: Vector3, u: Vector3, n: Vector3, half: float, high: float, deep: float,
		look: Array, wall: RefCounted) -> void:
	var rise := minf(0.5, half * 0.6)
	var inner: Array[Vector2] = []
	var outer: Array[Vector2] = []
	for i in ARCH_STEPS + 1:
		var a := PI * i / ARCH_STEPS
		var dir := Vector2(-cos(a), sin(a))
		inner.append(Vector2(dir.x * half, high - rise + dir.y * rise))
		outer.append(inner[-1] + Vector2(dir.x / half, dir.y / rise).normalized() * BAND)
	if wall != null:
		var paint: Variant = wall.paint0 if wall is SupportGraph.WallNode else wall.paint
		var css: String = paint if paint is String else Catalog.materials[wall.mat].color
		var tile := BuilderCatalog.tile_for_color(css) if paint is String else BuilderCatalog.tile_for_material(wall.mat)
		var fill := [BuilderCatalog.color(css, Color.WHITE), Vector2(tile, BuilderCatalog.TILE_LUM[tile])]
		for i in ARCH_STEPS:
			_strip(m, o, u, n, [inner[i], inner[i + 1]], [Vector2(inner[i].x, high), Vector2(inner[i + 1].x, high)],
					deep, fill, false)
	inner.push_front(Vector2(-half, 0))
	outer.push_front(Vector2(-half - BAND, 0))
	inner.append(Vector2(half, 0))
	outer.append(Vector2(half + BAND, 0))
	_strip(m, o, u, n, inner, outer, deep + LIP, look, true)


## A band between two lines, `out` to both sides of the wall's middle. `inner` runs to
## the right with `outer` above it. `closed`: with its outer edge and ends too.
static func _strip(m: MeshData, o: Vector3, u: Vector3, n: Vector3, inner: Array, outer: Array, out: float, look: Array,
		closed: bool) -> void:
	var at := func(p: Vector2, side: float) -> Vector3: return o + u * p.x + Vector3.UP * p.y + n * side * out
	for i in inner.size() - 1:
		var a: Vector2 = inner[i]
		var b: Vector2 = inner[i + 1]
		var c: Vector2 = outer[i + 1]
		var d: Vector2 = outer[i]
		_quad(m, at.call(a, 1), at.call(b, 1), at.call(c, 1), at.call(d, 1), n, look)
		_quad(m, at.call(a, -1), at.call(b, -1), at.call(c, -1), at.call(d, -1), -n, look)
		_quad(m, at.call(a, 1), at.call(b, 1), at.call(b, -1), at.call(a, -1), _away(u, a, b, d), look)
		if closed:
			_quad(m, at.call(d, 1), at.call(c, 1), at.call(c, -1), at.call(d, -1), _away(u, d, c, a), look)
	if closed:
		for i: int in [0, -1]:
			var a: Vector2 = inner[i]
			var d: Vector2 = outer[i]
			_quad(m, at.call(a, 1), at.call(d, 1), at.call(d, -1), at.call(a, -1), _away(u, a, d, inner[1 if i == 0 else -2]), look)


## The normal of an edge, on the side away from a point.
static func _away(u: Vector3, a: Vector2, b: Vector2, from: Vector2) -> Vector3:
	var side := (b - a).orthogonal().normalized()
	if side.dot(from - a) > 0:
		side = -side
	return u * side.x + Vector3.UP * side.y


## A quad whose corners go round either way: turned to face along the normal. Where two
## corners meet it is a triangle.
static func _quad(m: MeshData, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, look: Array) -> void:
	var loop := PackedVector3Array()
	for p: Vector3 in [a, b, c, d]:
		if loop.is_empty() or not (p.is_equal_approx(loop[-1]) or p.is_equal_approx(loop[0])):
			loop.append(p)
	if loop.size() < 3:
		return
	if (loop[1] - loop[0]).cross(loop[2] - loop[0]).dot(normal) < 0:
		loop.reverse()
	m.face(loop, normal, look[0], look[1])


# ---------- corners and footing ----------
static func _corners_and_footing(m: MeshData, world: BuildWorld, chunk: int, hide_above: float) -> void:
	const X := NodeKey.DX
	const Z := NodeKey.DZ
	var masonry := PackedByteArray()
	for mat in Catalog.MATERIAL_ORDER:
		masonry.append(1 if mat in MASONRY else 0)
	var cells := world.cells
	var walls := world.walls
	var mats := world.mats
	var level := world.terrain.is_level()
	# Footing: runs of one-cell pieces, by [axis, side, line and level] and lane.
	var feet: Dictionary[Vector4i, Array] = {}
	for k: int in world.chunks.get(chunk, {}):
		if k >= NodeKey.PIECE:
			continue
		var b := (-k - 1) >> 1 if k < 0 else k
		var y := (b & 511) - 128
		if y * CELL >= hide_above:
			continue
		# Corner stones sit on every other row.
		if y & 1 == 0 and masonry[mats[k]] and (y * CELL + STONE_HIGH <= hide_above):
			if k >= 0:
				var px := cells.has(k + X)
				var pz := cells.has(k + Z)
				if px != cells.has(k - X) and pz != cells.has(k - Z) and (cells.has(k + 1) or cells.has(k - 1)) and not _hidden(walls, k):
					var at := NodeKey.cell_of(k)
					_corner(m, Vector3(at.x + (0 if px else 1), y, at.z + (0 if pz else 1)) * CELL,
							-1.0 if px else 1.0, -1.0 if pz else 1.0)
			elif k & 1:  # a wall along x: look at both its ends
				var w := NodeKey.wall_of(k)
				for end: int in [0, 1]:
					if walls.has(k + (-2 * X if end else 2 * X)):
						continue
					var post := NodeKey.wall(w.x + end, y, w.z, 1)
					var ahead := walls.has(post)
					if ahead == walls.has(post + 2 * Z):  # the one behind: a T or no corner
						continue
					var sx := 1.0 if end else -1.0
					var sz := -1.0 if ahead else 1.0
					_corner(m, Vector3((w.x + end) * CELL + sx * world.thin / 2, y * CELL, w.z * CELL + sz * world.thin / 2), sx, sz)
		if level and y != 0:
			continue
		if k >= 0 and cells.has(k + X) and cells.has(k - X) and cells.has(k + Z) and cells.has(k - Z):
			continue
		if not level and not world.grounded(k):
			continue
		if k >= 0:
			var wall_over := cells.has(k + 1)
			for side: Array in [[X, 1, 1], [-X, 1, -1], [Z, 0, 1], [-Z, 0, -1]]:
				if cells.has(k + side[0]) or not (wall_over or _wall_on(walls, k + 1, side[1], side[2])):
					continue
				var at := NodeKey.cell_of(k)
				var across: int = at.x if side[1] == 1 else at.z
				_foot(feet, side[1], side[2], y, across + (1 if side[2] > 0 else 0), at.z if side[1] == 1 else at.x, false)
		else:
			if walls.has(k + 2):  # goes on below
				continue
			var axis := 0 if k & 1 else 1
			var w := NodeKey.wall_of(k)
			var front := NodeKey.cell(w.x, y, w.z)
			var back := front - (Z if axis == 0 else X)
			for side: Array in [[front, 1], [back, -1]]:
				if not cells.has(side[0]) and not cells.has(side[0] - 1):
					_foot(feet, axis, side[1], y, w.z if axis == 0 else w.x, w.x if axis == 0 else w.z, true)
	var look := _look(STONE, "stone")
	for run in feet:
		var lanes: Array = feet[run]
		lanes.sort()
		var i := 0
		while i < lanes.size():
			var j := i
			while j + 1 < lanes.size() and lanes[j + 1] == lanes[j] + 1:
				j += 1
			_ledge(m, world.thin, run, lanes[i], lanes[j] + 1, look)
			i = j + 1


static func _hidden(walls: Dictionary, k: int) -> bool:
	return walls.has(-2 * k - 1) or walls.has(-2 * k - 2)


## Is there an edge wall on one side of a cell? Axis and side as for a footing.
static func _wall_on(walls: Dictionary, k: int, axis: int, side: int) -> bool:
	var at := k + (0 if side < 0 else NodeKey.DZ if axis == 0 else NodeKey.DX)
	return walls.has(-((at << 1) + axis + 1))


static func _foot(feet: Dictionary[Vector4i, Array], axis: int, side: int, y: int, line: int, lane: int, thin: bool) -> void:
	var run := Vector4i(axis, side * (2 if thin else 1), y, line)
	if feet.has(run):
		feet[run].append(lane)
	else:
		feet[run] = [lane]


## A strip of stone along the foot of a wall.
static func _ledge(m: MeshData, thin: float, run: Vector4i, from: int, to: int, look: Array) -> void:
	var u := Vector3.RIGHT if run.x == 0 else Vector3.BACK
	var n := (Vector3.BACK if run.x == 0 else Vector3.RIGHT) * signf(run.y)
	var face := thin / 2 if absi(run.y) == 2 else 0.0
	var across := absf(n.x + n.z) * run.w * CELL
	var o := (Vector3.BACK if run.x == 0 else Vector3.RIGHT) * across + n * face + Vector3.UP * run.z * CELL
	_slab(m, o + u * (from * CELL - face - FOOT_LIP), o + u * (to * CELL + face + FOOT_LIP), n, FOOT_HIGH, FOOT_LIP, look, true)


## One corner stone: a slab on each outer face. The long one changes sides row by row.
static func _corner(m: MeshData, at: Vector3, sx: float, sz: float) -> void:
	var look := _look(STONE, "stone")
	var long := posmod(roundi(at.y / CELL), 4) == 0
	var x := Vector3(sx, 0, 0)
	var z := Vector3(0, 0, sz)
	_slab(m, at - x * (LONG if long else SHORT), at + x * LIP, z, STONE_HIGH, LIP, look, false)
	_slab(m, at - z * (SHORT if long else LONG), at + z * LIP, x, STONE_HIGH, LIP, look, false)


## A slab on a wall's face, from a to b along its foot: front, top and ends. A corner
## stone's second end is the face of the other slab.
static func _slab(m: MeshData, a: Vector3, b: Vector3, n: Vector3, high: float, lip: float, look: Array, both_ends: bool) -> void:
	var up := Vector3.UP * high
	var f := n * lip
	var along := (b - a).normalized()
	_quad(m, a + f, b + f, b + f + up, a + f + up, n, look)
	_quad(m, a + up, b + up, b + f + up, a + f + up, Vector3.UP, look)
	_quad(m, a, a + f, a + f + up, a + up, -along, look)
	if both_ends:
		_quad(m, b, b + f, b + f + up, b + up, along, look)
