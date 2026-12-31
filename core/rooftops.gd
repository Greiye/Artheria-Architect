## What goes on a roof: dormers for slopes of 30, 45 and 60 degrees, chimneys, and spires
## for round towers. A smooth roof carries them, as tiles and walls do.
class_name Rooftops

const PITCHES: Array[int] = [30, 45, 60]
# A dormer, measured from the foot of its front, which lies on the slope. Its back runs into the roof.
const WIDE := 1.5
const EAVE := 0.9  ## height of the front's sides
const FALL := 0.84  ## of its own little roof: 40 degrees
const LIP := 0.15  ## how far that sticks out
const COVER := 0.1  ## and how thick it is
const TOP := EAVE + WIDE / 2 * FALL + COVER
const SPIRE_LIP := 0.3  ## a spire over the tower's wall
const WALLS := "plaster"
const PANE := Color(0.08, 0.1, 0.13)


static func make() -> Dictionary[String, Catalog.PieceDef]:
	var all: Dictionary[String, Catalog.PieceDef] = {}
	for pitch in PITCHES:
		var size := Vector3(WIDE + 2 * LIP, TOP, TOP / tan(deg_to_rad(pitch)) + LIP)
		all["dormer%d" % pitch] = _def("Dormer %d" % pitch, "roof", 6, size, "dormer")
	all.chimney = _def("Chimney", "pole", 4, Vector3(0.8, 2.5, 0.8), "chimney")
	for width in RoundTower.WIDTHS:
		var wide := width + 2 * SPIRE_LIP
		all["spire%d" % width] = _def("Spire %d m" % width, "roof", width * 4, Vector3(wide, width * 1.25, wide), "spire")
	return all


static func _def(name: String, kind: String, cost: float, size: Vector3, shape: String) -> Catalog.PieceDef:
	var p := Catalog.PieceDef.new()
	p.name = name
	p.kind = kind
	p.cost = cost
	p.size = size
	p.shape = shape
	p.tags = ["rooftop"]
	return p


static func is_one(def_id: String) -> bool:
	return "rooftop" in Catalog.pieces[def_id].tags


## Does it stand on this smooth roof?
static func rests_on(roof: RoofDef, p: SupportGraph.PieceNode) -> bool:
	var y := roof.top_at(p.pos.x, p.pos.z)
	return y > p.box.position.y - 0.05 and y < p.box.end.y


# ---------- placing ----------
## Why a dormer can't go here, or "": its own ridge has to run into the roof below the top.
static func problem(p: SupportGraph.PieceNode, roofs: Array[RoofDef]) -> String:
	if Catalog.pieces[p.def_id].shape != "dormer":
		return ""
	var back := p.at * Vector3(0, 0, -p.size.z / 2)
	for roof in roofs:
		if rests_on(roof, p) and roof.top_at(back.x, back.z) < p.box.end.y - 0.15:
			return "The roof ends too close above it for a dormer. Click lower down, or on a bigger roof."
	return ""


## The pitch of a slope that was clicked, or 0 when it is none of a roof's.
static func pitch_of(normal: Vector3) -> int:
	var steep := rad_to_deg(acos(clampf(normal.y, -1, 1)))
	for pitch in PITCHES:
		if absf(steep - pitch) < 3:
			return pitch
	return 0


## A dormer with its foot here, looking down the slope.
static func dormer(mat: String, foot: Vector3, normal: Vector3) -> SupportGraph.PieceNode:
	var id := "dormer%d" % pitch_of(normal)
	var out := Vector3(normal.x, 0, normal.z)
	out = Vector3(signf(out.x), 0, 0) if absf(out.x) > absf(out.z) else Vector3(0, 0, signf(out.z))
	var middle := Catalog.pieces[id].size / 2 - Vector3(0, 0.05, LIP)  # a little into the roof
	return SupportGraph.PieceNode.new(id, mat, foot + Vector3(0, middle.y, 0) - out * middle.z, atan2(out.x, out.z))


## The roof surface near a point that was clicked, at another place.
static func along(point: Vector3, normal: Vector3, x: float, z: float) -> Vector3:
	return Vector3(x, point.y - (normal.x * (x - point.x) + normal.z * (z - point.z)) / normal.y, z)


## The spire for a round tower: on top of its highest ring.
static func spire(world: SupportGraph, on: SupportGraph.PieceNode, mat: String) -> SupportGraph.PieceNode:
	var foot := RoundTower.centre_of(on)
	var top := on.box.end.y
	for p: SupportGraph.PieceNode in world.pieces.values():
		if RoundTower.is_panel(p.def_id) and Vector2(foot.x, foot.z).distance_to(Vector2(p.pos.x, p.pos.z)) < 5 \
				and RoundTower.centre_of(p).distance_to(Vector3(foot.x, RoundTower.centre_of(p).y, foot.z)) < 0.05:
			top = maxf(top, p.box.end.y)
	var id := "spire%d" % RoundTower.width_of(on.def_id)
	return SupportGraph.PieceNode.new(id, mat, Vector3(foot.x, top + Catalog.pieces[id].size.y / 2, foot.z))


# ---------- shapes, each round the middle of its box ----------
static func _sides(size: Vector3) -> int:
	return RoundTower.sides(roundi(size.x - 2 * SPIRE_LIP))


## Faces of the solid, for PieceShape.Part: [normal, offset].
static func spire_slopes(size: Vector3) -> Array:
	var slopes := []
	for i in _sides(size):
		var out := Vector3(sin(i * TAU / _sides(size)), 0, cos(i * TAU / _sides(size)))
		slopes.append([out * size.y + Vector3(0, size.x / 2, 0), size.x / 2 * size.y / 2])
	return slopes


static func dormer_slopes(size: Vector3) -> Array:
	var foot := Vector3(0, -size.y / 2, size.z / 2 - LIP)
	var fall := size.y / (size.z - LIP)
	return [[Vector3(FALL, 1, 0), size.y / 2], [Vector3(-FALL, 1, 0), size.y / 2],
		[Vector3(0, -1, -fall), -foot.y - fall * foot.z]]


## The shaft under its rim, and two pots.
static func chimney_boxes(size: Vector3) -> Array[AABB]:
	var h := size / 2
	var rim := minf(0.15, size.y / 5)
	var pot := minf(0.3, size.y / 4)
	var high := h.y - pot
	return [
		AABB(Vector3(-h.x, high - rim, -h.z), Vector3(size.x, rim, size.z)),
		AABB(Vector3(-h.x + 0.08, -h.y, -h.z + 0.08), Vector3(size.x - 0.16, size.y - pot - rim, size.z - 0.16)),
		AABB(Vector3(-0.27, high, -0.11), Vector3(0.22, pot, 0.22)),
		AABB(Vector3(0.05, high, -0.11), Vector3(0.22, pot * 0.8, 0.22)),
	]


static func draw(m: MeshData, p: SupportGraph.PieceNode, color: Color, uv: Vector2) -> void:
	if Catalog.pieces[p.def_id].shape == "dormer":
		_draw_dormer(m, p, color, uv)
		return
	var h := p.size / 2
	var n := _sides(p.size)
	var corners := PackedVector3Array()
	for i in n:
		var a := (i + 0.5) * TAU / n
		corners.append(Vector3(sin(a) * h.x, 0, cos(a) * h.x) / cos(PI / n) - Vector3(0, h.y, 0))
	corners.append(Vector3(0, h.y, 0))
	var faces := [range(n)]
	for i in n:
		faces.append([n, i, (i + 1) % n])
	m.polyhedron(p.at * corners, faces, p.at * Vector3(0, -h.y / 2, 0), color, uv)


static func _draw_dormer(m: MeshData, p: SupportGraph.PieceNode, color: Color, uv: Vector2) -> void:
	var w := WIDE / 2
	var peak := EAVE + w * FALL
	var fall := p.size.y / (p.size.z - LIP)
	var at := p.at.translated_local(Vector3(0, -p.size.y / 2, p.size.z / 2 - LIP))  # the foot of the front
	var back := func(x: float, y: float) -> Vector3: return Vector3(x, y, -y / fall)
	var tile := BuilderCatalog.tile_for_material(WALLS)
	var wall_uv := Vector2(tile, BuilderCatalog.TILE_LUM[tile])
	m.polyhedron(at * PackedVector3Array([Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, EAVE, 0), Vector3(0, peak, 0), Vector3(-w, EAVE, 0),
			back.call(w, EAVE), back.call(0, peak), back.call(-w, EAVE)]),
			[[0, 1, 2, 3, 4], [1, 5, 2], [0, 4, 7], [0, 1, 5, 6, 7]], at * Vector3(0, EAVE / 2, -0.1), Color.html(Catalog.materials[WALLS].color), wall_uv)
	for side: float in [-1, 1]:
		var far := w + LIP
		var low := EAVE - LIP * FALL
		var profile := [Vector2(0, peak), Vector2(far * side, low), Vector2(far * side, low + COVER), Vector2(0, peak + COVER)]
		var corners := PackedVector3Array()
		for q: Vector2 in profile:
			corners.append(Vector3(q.x, q.y, LIP))
		for q: Vector2 in profile:
			corners.append(back.call(q.x, q.y))
		m.polyhedron(at * corners, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6]],
				at * Vector3(far * side / 2, (peak + low + COVER) / 2, 0), color, uv)
	var wood := BuilderCatalog.tile_for_material("core")
	var frame := Color.html(Catalog.materials["core"].color)
	m.hexahedron(AABB(Vector3(-0.32, 0.27, 0), Vector3(0.64, 0.66, 0.02)), at, PANE, wall_uv)
	for bar: AABB in [AABB(Vector3(-0.4, 0.2, 0), Vector3(0.8, 0.08, 0.08)), AABB(Vector3(-0.4, 0.92, 0), Vector3(0.8, 0.08, 0.06)),
			AABB(Vector3(-0.4, 0.28, 0), Vector3(0.08, 0.64, 0.06)), AABB(Vector3(0.32, 0.28, 0), Vector3(0.08, 0.64, 0.06)),
			AABB(Vector3(-0.025, 0.28, 0), Vector3(0.05, 0.64, 0.05))]:
		m.hexahedron(bar, at, frame, Vector2(wood, BuilderCatalog.TILE_LUM[wood]))


## Boxes for readers that only draw boxes: [parts, solids], as RuinPieces has them.
static func rows(p: SupportGraph.PieceNode) -> Array:
	var size := p.size
	var parts := []
	match Catalog.pieces[p.def_id].shape:
		"chimney":
			parts = chimney_boxes(size).map(func(b: AABB) -> Array: return [b.get_center(), b.size])
		"spire":
			const STEPS := 8
			for i in STEPS:
				var wide := size.x * (1 - (i + 0.5) / STEPS)
				parts.append([Vector3(0, size.y * ((i + 0.5) / STEPS - 0.5), 0), Vector3(wide, size.y / STEPS, wide)])
		"dormer":
			var foot := Vector3(0, -size.y / 2, size.z / 2 - LIP)
			var deep := EAVE * (size.z - LIP) / size.y
			var body := [foot + Vector3(0, EAVE / 2, -deep / 2), Vector3(WIDE, EAVE, deep)]
			var far := WIDE / 2 + LIP
			for side: float in [-1, 1]:
				parts.append([Vector3(far / 2 * side, size.y / 2 - COVER / 2 - far / 2 * FALL, 0),
						Vector3(far * sqrt(1 + FALL * FALL), COVER, size.z), -atan(FALL) * side])
			parts.append(body)
			parts.append([foot + Vector3(0, 0.6, 0.01), Vector3(0.64, 0.66, 0.02), 0.0, true])
			return [parts, [body]]
	return [parts, parts]
