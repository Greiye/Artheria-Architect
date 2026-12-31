## Round towers and curved walls on the square grid. A circle is twelve flat panels, each
## turned 30 degrees on from the last; the smallest has eight, or a door would not fit in one.
## Four of them lie along the grid, half the width from a grid point, so straight walls meet them flush. Floors stay blocks: the panels are thick
## enough to hide their stepped edge.
class_name RoundTower

const THICK := 0.66  ## the least that hides the floor's steps in the widest tower
const STOREY := 3.0  ## the height doors and slits are made for
const WIDTHS: Array[int] = [4, 6, 8]  ## metres across
const SILL := 0.5  ## a floor lies inside the foot of its ring, so openings start on top of it
const DOOR := Vector2(1, 2)
const SLIT := Vector2(0.25, 1)


## A ring or a part of one, ready to place.
class Plan:
	var centre: Vector3  ## at the foot
	var width: int
	var panels: Array[SupportGraph.PieceNode] = []
	var floor_keys: Array[int] = []
	var floor_mat: String


static func sides(width: int) -> int:
	return 8 if width == 4 else 12


static func make() -> Dictionary[String, Catalog.PieceDef]:
	var all: Dictionary[String, Catalog.PieceDef] = {}
	for width in WIDTHS:
		for opening: String in ["", "Door", "Slit"]:
			var p := Catalog.PieceDef.new()
			p.name = {"": "Round wall %d m", "Door": "Round wall door %d m", "Slit": "Arrow slit %d m"}[opening] % width
			p.kind = "wall"
			p.size = Vector3(width * tan(PI / sides(width)), STOREY, THICK)
			p.cost = snappedf(p.size.x * STOREY / 4, 0.5) * 2
			p.tags = ["round"]
			if opening != "":
				p.shape = "compound"
				p.parts = _round_opening(p.size, width, DOOR if opening == "Door" else SLIT, SILL if opening == "Door" else SILL + 1)
				p.solids = p.parts
			all["round%d%s" % [width, opening]] = p
	return all


## The panel's boxes round a hole: both sides, what is under it and what is over it.
static func _round_opening(size: Vector3, width: int, hole: Vector2, sill: float) -> Array:
	# The panels beside it reach in at the back, so a narrow one has less than its width free.
	var free := size.x - 2 * THICK * sin(TAU / sides(width))
	var w := minf(hole.x, free)
	var side := (size.x - w) / 2
	var over := size.y - sill - hole.y
	return [
		[Vector3((side - size.x) / 2, 0, 0), Vector3(side, size.y, size.z)],
		[Vector3((size.x - side) / 2, 0, 0), Vector3(side, size.y, size.z)],
		[Vector3(0, (sill - size.y) / 2, 0), Vector3(w, sill, size.z)],
		[Vector3(0, (size.y - over) / 2, 0), Vector3(w, over, size.z)]]


static func is_panel(def_id: String) -> bool:
	return "round" in Catalog.pieces[def_id].tags


static func width_of(def_id: String) -> int:
	return def_id.trim_prefix("round").to_int()


## The middle of the ring a panel belongs to, at the panel's foot.
static func centre_of(p: SupportGraph.PieceNode) -> Vector3:
	var out := Vector3(sin(p.yaw), 0, cos(p.yaw))
	return p.pos - out * (width_of(p.def_id) - THICK) / 2 - Vector3(0, p.size.y / 2, 0)


static func panel(width: int, mat: String, centre: Vector3, step: int, height: float) -> SupportGraph.PieceNode:
	var yaw := step * TAU / sides(width)
	var id := "round%d" % width
	var size := Catalog.pieces[id].size
	size.y = height
	var pos := centre + Vector3(sin(yaw), 0, cos(yaw)) * (width - THICK) / 2 + Vector3(0, height / 2, 0)
	return SupportGraph.PieceNode.new(id, mat, pos, yaw, 0, 0, size)


## A whole ring with its floor.
static func tower(width: int, mat: String, centre: Vector3, height: float, on_ground: bool) -> Plan:
	var plan := _plan(width, centre)
	for i in sides(width):
		plan.panels.append(panel(width, mat, centre, i, height))
	plan.floor_keys = floor_keys(width, centre)
	# Stone can't reach the middle of a wide tower from its walls, wood can.
	plan.floor_mat = mat if on_ground else "wood"
	return plan


## A quarter of a ring that ends flush with a straight wall on either side.
static func corner(width: int, mat: String, centre: Vector3, height: float, turns: int) -> Plan:
	var plan := _plan(width, centre)
	var quarter := sides(width) / 4
	for i in quarter + 1:
		plan.panels.append(panel(width, mat, centre, posmod(turns, 4) * quarter + i, height))
	return plan


static func _plan(width: int, centre: Vector3) -> Plan:
	var plan := Plan.new()
	plan.width = width
	plan.centre = centre
	return plan


## The blocks that fit inside the outer faces.
static func floor_keys(width: int, centre: Vector3) -> Array[int]:
	const C := Catalog.CELL
	var keys: Array[int] = []
	var mid := Vector3i((centre / C).round())
	for x in range(-width, width):
		for z in range(-width, width):
			var fits := true
			for i in sides(width):
				var out := Vector2.from_angle(i * TAU / sides(width))
				var far := Vector2(x + int(out.x > 0), z + int(out.y > 0)) * C
				fits = fits and far.dot(out) < width / 2.0 - 0.01
			if fits:
				keys.append(NodeKey.cell(mid.x + x, mid.y, mid.z + z))
	return keys


## Why it can't go there, or "".
static func problem(world: BuildWorld, plan: Plan) -> String:
	for p: SupportGraph.PieceNode in world.pieces.values():
		if is_panel(p.def_id) and plan.panels.any(func(q: SupportGraph.PieceNode) -> bool:
				return q.pos.distance_to(p.pos) < minf(p.size.y, q.size.y) / 2):
			return "There is a round wall here already. Click it to build the next storey on top."
	var foot := plan.centre.y
	var under := world.terrain
	if not under.is_level() and plan.panels.any(func(q: SupportGraph.PieceNode) -> bool:
			return under.height_at(q.pos.x, q.pos.z) > foot + 0.5):
		return "The ground is too uneven here. Flatten it first."
	return ""
