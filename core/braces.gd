## Buttresses and flying arches: pieces that pass on more support than plain building does.
##
## Support is a reach here, not a weight: it starts at the ground and loses a share per
## step. A buttress loses next to nothing on the way up, so a wall beside one counts from
## the buttress's top instead of from the ground. An arch loses a fifth of what a flat
## span of its material would. SupportGraph asks loss_in and loss_out.
class_name Braces

const SPANS: Array[int] = [2, 4, 6]  ## metres, of an arch with its foot
const RISE := 0.75  ## of the span
const WIDE := 0.5  ## an arch, across
const THICK := 0.4  ## an arch's ring
const FOOT := 0.5  ## how much of the span stands on the pier
const ARCH_SHARE := 0.2  ## of the sideways loss of its material

enum { NONE, BUTTRESS, ARCH }


## A buttress is 1.5 m deep at the bottom, in three steps, its back along -z.
static func make() -> Dictionary[String, Catalog.PieceDef]:
	var all: Dictionary[String, Catalog.PieceDef] = {}
	var b := Catalog.PieceDef.new()
	b.name = "Buttress"
	b.kind = "wall"
	b.cost = 8
	b.size = Vector3(1, 4, 1.5)
	b.tags = ["buttress"]
	b.shape = "buttress"
	all.buttress = b
	for span in SPANS:
		var p := Catalog.PieceDef.new()
		p.name = "Flying arch %d m" % span
		p.kind = "beam"
		p.cost = span * 2
		p.size = Vector3(span, span * RISE, WIDE)
		p.tags = ["arch"]
		p.shape = "compound"
		p.parts = _ring(p.size)
		p.solids = p.parts.map(_upright)
		all["arch%d" % span] = p
	return all


static func kind_of(def: Catalog.PieceDef) -> int:
	return BUTTRESS if "buttress" in def.tags else ARCH if "arch" in def.tags else NONE


## Three steps, each with a slab on it that throws off the rain.
static func buttress_boxes(size: Vector3) -> Array[AABB]:
	const LIP := 0.06
	var boxes: Array[AABB] = []
	var low := 0.0
	for step: Array in [[0.45, 1.0], [0.8, 0.7], [1.0, 0.4]]:
		var top: float = step[0] * size.y
		var deep: float = step[1] * size.z
		var slab := minf(0.12, (top - low) / 3)
		boxes.append(AABB(Vector3(-size.x / 2, top - slab - size.y / 2, -size.z / 2), Vector3(size.x, slab, deep)))
		boxes.append(AABB(Vector3(-size.x / 2 + LIP, low - size.y / 2, -size.z / 2), Vector3(size.x - 2 * LIP, top - low - slab, deep - LIP)))
		low = top
	return boxes


## A quarter of a ring: from a foot at -x straight up, level where it meets the wall at +x.
static func _ring(size: Vector3) -> Array:
	var many := 5 if size.x < 3 else 8
	var from := Vector2(-size.x / 2 + FOOT / 2, -size.y / 2)
	var over := Vector2(size.x - FOOT / 2, size.y - THICK / 2)
	var points := PackedVector2Array()
	for i in many + 1:
		var a := PI / 2 * i / many
		points.append(from + over * Vector2(1 - cos(a), sin(a)))
	var parts := []
	for i in many:
		var way := points[i + 1] - points[i]
		var middle := (points[i] + points[i + 1]) / 2
		var long := way.length() + (0.1 if i > 0 and i < many - 1 else 0.0)
		parts.append([Vector3(middle.x, middle.y, 0), Vector3(long, THICK, size.z), way.angle()])
	return parts


## The upright box round a turned one: what it is solid with.
static func _upright(part: Array) -> Array:
	var box := Transform3D(Basis(Vector3.BACK, part[2]), part[0]) * AABB(-part[1] / 2, part[1])
	return [box.get_center(), box.size]


## Does an arch reach this box, or only the empty corner under its curve? What lies on top
## counts along its whole length.
static func arch_meets(p: SupportGraph.PieceNode, box: AABB, gap: float) -> bool:
	if box.position.y >= p.box.end.y - gap:
		return true
	var at := Transform3D(Basis.IDENTITY, box.get_center())
	return Catalog.pieces[p.def_id].solids.any(func(solid: Array) -> bool:
		return SupportGraph.boxes_meet(p.at.translated_local(solid[0]), solid[1], at, box.size, gap))


## Support lost by the time it is in the piece. up, side: what its material loses a step.
## A buttress only works from under its foot: held from the side, it is no better than the
## wall it leans on, all the way up.
static func loss_in(p: SupportGraph.PieceNode, from: AABB, up: float, side: float) -> float:
	if p.brace == BUTTRESS:
		var under := from.end.y <= p.box.position.y + SupportGraph.PAD and _plan(from).grow(-0.05).intersects(_plan(p.box))
		return up if under else up * maxf(1, (p.box.end.y - from.get_center().y) / Catalog.CELL)
	return maxf(up, loss_out(p, side))


static func _plan(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## And on the way out to whatever it touches.
static func loss_out(p: SupportGraph.PieceNode, side: float) -> float:
	return side * ARCH_SHARE * p.size.x / 2 / Catalog.CELL if p.brace == ARCH else 0.0
