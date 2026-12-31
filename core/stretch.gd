## Parts that can be made longer: which ones, along which of their own axes, and how far.
## One side moves, the opposite one stays. BuildWorld.stretch does it as an undo step.
##
## A stretched piece keeps its size in PieceNode.size and in the save row's extras. A
## stretched shaft only has longer bounds, which every reader of machine parts goes by.
class_name Stretch

const STEP := 0.25  ## metres
const MIN := 0.5
const MAX := 10.0

const X := 0
const Y := 1
const Z := 2
const PIECES := {
	"beam": [X], "balanceBeam": [X], "bar": [X], "pipe": [X], "handhold": [X], "log": [X],
	"pole": [Y], "poleS": [Y], "climbPole": [Y], "ladder": [Y], "ladder3": [Y],
	"floor": [X, Z], "floorS": [X, Z], "wall": [X, Y], "halfWall": [X, Y], "grate": [X, Y], "buttress": [Y], "chimney": [Y], "spire4": [Y], "spire6": [Y], "spire8": [Y],
	# Slopes only get wider: longer ones would miss the ridge or the floor they lead to.
	"roof30": [X], "roof45": [X], "stairs": [X], "stairs1": [X], "stairsHalf": [X],
	"round4": [Y], "round6": [Y], "round8": [Y],
	"ridge30": [X], "ridge45": [X], "valley30": [X], "valley45": [X], "eave30": [X], "eave45": [X],
}
## Machine parts, along their axle, on the grid the shafts join on.
const PARTS: Array[String] = ["mech_shaft"]


## "Beam 2m" is just a beam: it may not be 2 m any more.
static var _sizes := RegEx.create_from_string(" \\d\\S*$")


## Something that can be stretched. Its middle is `at`; `size` is along its own axes.
class Target:
	var key := 0  ## node key, or
	var decor_id := 0
	var name: String
	var at: Transform3D
	var size: Vector3
	var axes: Array
	var step := STEP

	## The outside of one side: axis, and 1 or -1.
	func side(axis: int, way: int) -> Vector3:
		return at * _along(axis, way * size[axis] / 2)

	func _along(axis: int, much: float) -> Vector3:
		var v := Vector3.ZERO
		v[axis] = much
		return v

	## The side nearest to a point on it: [axis, way].
	func grab(point: Vector3) -> Array:
		var p := at.affine_inverse() * point
		var best: int = axes[0]
		for axis: int in axes:
			if absf(p[axis]) - size[axis] / 2 > absf(p[best]) - size[best] / 2:
				best = axis
		return [best, 1 if p[best] >= 0 else -1]

	## A length it can have, nearest to this one.
	func fit(length: float) -> float:
		return clampf(snappedf(length, step), MIN, MAX)

	## The same part with one side moved.
	func to(axis: int, way: int, length: float) -> Target:
		var t := Target.new()
		t.key = key
		t.decor_id = decor_id
		t.name = name
		t.axes = axes
		t.step = step
		t.size = size
		t.size[axis] = length
		t.at = at.translated_local(_along(axis, way * (length - size[axis]) / 2))
		return t


## The part under a click, or null when it can't be stretched.
static func target(world: BuildWorld, key: int, decor_id := 0) -> Target:
	var t := Target.new()
	if decor_id > 0:
		var d: Variant = world.decor_by_id(decor_id)
		if not DecorShape.type_of(d) in PARTS:
			return null
		var s := RotationParts.shape_of(d)
		t.decor_id = decor_id
		t.name = RotationParts.PARTS[s.type].name
		t.at = Transform3D(Basis.IDENTITY, s.centre)
		t.size = s.size
		t.axes = [s.axis]
		t.step = RotationParts.CELL
		return t
	if not NodeKey.is_piece(key) or not world.has(key):
		return null
	var p := world.pieces[NodeKey.piece_id(key)]
	if not PIECES.has(p.def_id):
		return null
	t.key = key
	t.name = _sizes.sub(Catalog.pieces[p.def_id].name, "")
	t.at = p.at
	t.size = p.size
	t.axes = PIECES[p.def_id]
	return t


## The piece a target stands for.
static func piece(world: BuildWorld, t: Target) -> SupportGraph.PieceNode:
	var p := world.pieces[NodeKey.piece_id(t.key)]
	return SupportGraph.PieceNode.new(p.def_id, p.mat, t.at.origin, p.yaw, p.pitch_steps, p.roll_steps, t.size, p.paint)


## The decor entry a target stands for.
static func part(world: BuildWorld, t: Target) -> Dictionary:
	var d: Dictionary = world.decor_by_id(t.decor_id).duplicate()
	var half := t.size / 2
	var c := t.at.origin
	d.pos = JsonText.xyz(c - Vector3(0, half.y, 0))
	d.bounds = {"minx": JsonText.r4(c.x - half.x), "maxx": JsonText.r4(c.x + half.x),
		"minz": JsonText.r4(c.z - half.z), "maxz": JsonText.r4(c.z + half.z), "top": JsonText.r4(c.y + half.y)}
	return d


## Size of a piece as saved, or its usual one for anything it can't have.
static func size_from(def_id: String, saved: Variant) -> Vector3:
	var size := Catalog.pieces[def_id].size
	if saved is Array and saved.size() == 3:
		for axis: int in PIECES.get(def_id, []):
			if JsonText.is_num(saved[axis]) and absf(saved[axis] - size[axis]) > 0.001:
				size[axis] = clampf(saved[axis], MIN, MAX)
	return size


## How much more of it there is than of the usual size, for its price.
static func share(p: SupportGraph.PieceNode) -> float:
	var usual := Catalog.pieces[p.def_id].size
	return p.size.x / usual.x * (p.size.y / usual.y) * (p.size.z / usual.z)
