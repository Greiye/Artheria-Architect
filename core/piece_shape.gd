## The solid volume of a piece, as convex parts in its own space: a box, optionally
## cut by slopes (gables, ridges, hips). A door frame is two jambs and a lintel, so
## the way through is open; everything else is its box, a grate too: nobody fits between its bars.
class_name PieceShape

## No span: the line misses the part.
const MISS := Vector2(INF, -INF)


## Faces of a convex part: inside means normal . p <= offset for each.
class Part:
	var normals := PackedVector3Array()
	var offsets := PackedFloat64Array()

	func _init(box: AABB, slopes := []) -> void:
		var hi := box.end
		var lo := box.position
		for face: Array in [[Vector3.RIGHT, hi.x], [Vector3.LEFT, -lo.x], [Vector3.UP, hi.y],
				[Vector3.DOWN, -lo.y], [Vector3.BACK, hi.z], [Vector3.FORWARD, -lo.z]] + slopes:
			normals.append(face[0])
			offsets.append(face[1])


# All made at once: NavGrid reads them on another thread.
static var _parts := _make_all()


static func parts(def_id: String) -> Array:
	return _parts[def_id]


## Those of a placed piece, which may have been stretched.
static func of(p: SupportGraph.PieceNode) -> Array:
	return _make(Catalog.pieces[p.def_id], p.size) if p.stretched() else _parts[p.def_id]


static func _make_all() -> Dictionary[String, Array]:
	var all: Dictionary[String, Array] = {}
	for id in Catalog.pieces:
		all[id] = _make(Catalog.pieces[id], Catalog.pieces[id].size)
	return all


static func _make(d: Catalog.PieceDef, size: Vector3) -> Array:
	var h := size / 2
	var box := AABB(-h, size)
	match d.shape:
		"gable":
			return [Part.new(box, [[Vector3(2 * h.y, h.x, 0), h.x * h.y], [Vector3(-2 * h.y, h.x, 0), h.x * h.y]])]
		"ridge":
			return [Part.new(box, [[Vector3(0, h.z, 2 * h.y), h.z * h.y], [Vector3(0, h.z, -2 * h.y), h.z * h.y]])]
		"hip":
			return [Part.new(box, [[Vector3(h.y, h.x, 0), 0.0], [Vector3(0, h.z, h.y), 0.0]])]
		"door", "doorOpen":
			const JAMB := 0.1  # as MeshBuilder draws it
			var frame := [
				Part.new(AABB(-h, Vector3(JAMB, size.y, size.z))),
				Part.new(AABB(Vector3(h.x - JAMB, -h.y, -h.z), Vector3(JAMB, size.y, size.z))),
				Part.new(AABB(Vector3(-h.x, h.y - JAMB, -h.z), Vector3(size.x, JAMB, size.z))),
			]
			if d.shape == "doorOpen":
				for leaf in open_leaves(size):
					frame.append(Part.new(leaf))
			return frame
		"buttress":
			return Braces.buttress_boxes(size).map(func(b: AABB) -> Part: return Part.new(b))
		"spire":
			return [Part.new(box, Rooftops.spire_slopes(size))]
		"dormer":
			return [Part.new(box, Rooftops.dormer_slopes(size))]
		"chimney":
			return Rooftops.chimney_boxes(size).map(func(b: AABB) -> Part: return Part.new(b))
		"compound":
			return d.solids.map(_solid)
	return [Part.new(box)]


## A box turned about x, cut out of the upright box round it.
static func _solid(row: Array) -> Part:
	var at := Transform3D(Basis(Vector3.RIGHT, RuinPieces.turn_of(row)), row[0])
	var half: Vector3 = row[1] / 2
	var slopes := []
	if RuinPieces.turn_of(row) != 0:
		for axis: int in [1, 2]:
			for way: float in [1, -1]:
				var n := at.basis[axis] * way
				slopes.append([n, n.dot(at.origin) + half[axis]])
	return Part.new(at * AABB(-half, 2 * half), slopes)


## Door leaves swung right open towards +z, flush with the jambs, so they take nothing
## from the way through. One leaf up to 1 m, otherwise two.
static func open_leaves(size: Vector3) -> Array[AABB]:
	const THICK := 0.06
	var h := size / 2
	var two := size.x > 1
	var leaf := Vector3(THICK, size.y - 0.1, (size.x - 0.2) / (2 if two else 1))
	var found: Array[AABB] = [AABB(Vector3(-h.x + 0.1 - THICK, -h.y, h.z), leaf)]
	if two:
		found.append(AABB(Vector3(h.x - 0.1, -h.y, h.z), leaf))
	return found


## What a piece is drawn from whose boxes go by its size.
static func built(def_id: String, size: Vector3) -> Array[AABB]:
	match Catalog.pieces[def_id].shape:
		"grate": return grate_bars(size)
		"chimney": return Rooftops.chimney_boxes(size)
	return Braces.buttress_boxes(size)


## The bars of a grate: upright ones about 0.35 m apart, with crossbars about 0.5 m apart
## that are as deep as the grate.
static func grate_bars(size: Vector3) -> Array[AABB]:
	const BAR := 0.07
	var h := size / 2
	var bars: Array[AABB] = []
	var many := maxi(roundi(size.x / 0.35), 1)
	for i in many + 1:
		bars.append(AABB(Vector3(-h.x + i * (size.x - BAR) / many, -h.y, -BAR / 2), Vector3(BAR, size.y, BAR)))
	many = maxi(roundi(size.y / 0.5), 1)
	for i in many + 1:
		bars.append(AABB(Vector3(-h.x, -h.y + i * (size.y - BAR) / many, -h.z), Vector3(size.x, BAR, size.z)))
	return bars


## Heights (low, high) where the vertical line through (x, z) enters and leaves a
## part placed by a transform, or MISS.
static func column(at: Transform3D, part: Part, x: float, z: float) -> Vector2:
	var dx := x - at.origin.x
	var dz := z - at.origin.z
	var lo := -INF
	var hi := INF
	for i in part.offsets.size():
		var n := at.basis * part.normals[i]
		var left := part.offsets[i] - n.x * dx - n.z * dz
		if absf(n.y) < 1e-6:
			if left < 0:
				return MISS
		elif n.y > 0:
			hi = minf(hi, left / n.y)
		else:
			lo = maxf(lo, left / n.y)
		if lo >= hi:
			return MISS
	return Vector2(at.origin.y + lo, at.origin.y + hi)
