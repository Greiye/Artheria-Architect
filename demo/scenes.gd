## Built-in scenes. Each returns a building file; VIEWS says where the camera and the
## pawn start.
class_name Scenes

const FIXTURES := {
	"yard": "res://tests/fixtures/parkour-yard.building.json",
	"tavern": "res://tests/fixtures/tavern.building.json",
}
const VIEWS := {
	"seed": {target = Vector3(0, 1.2, 0), dist = 24.0},
	"roofkit": {target = Vector3(0, 0.8, 0), dist = 20.0, yaw = 0.55},
	"rotation": {target = Vector3(0, 1.2, 0), dist = 13.0, yaw = 0.55},
	"features": {target = Vector3(0, 1.5, -1), dist = 34.0, yaw = 0.35, pitch = 0.7},
	"mill": {target = Vector3(2, 2.4, 0), dist = 15.0, yaw = 0.95, pitch = 0.3},
	"traps": {target = Vector3(0, 2, 0), dist = 17.0, yaw = 0.25, pitch = 0.75},
	"watermill": {target = Vector3(-0.5, 2.8, 0), dist = 20.0, yaw = 0.25, pitch = 0.3},
	"works": {target = Vector3(-1, 2, 0), dist = 19.0, yaw = 0.3, pitch = 0.45},
	"vault": {target = Vector3(0, 1.2, 0), dist = 16.0, yaw = 0.3, pitch = 0.55},
	"arcane": {target = Vector3(-0.5, 0.8, 0), dist = 9.0, yaw = 0.3, pitch = 0.6},
	"bakery": {target = Vector3(-1, 1.6, 0), dist = 13.0, yaw = 0.35, pitch = 0.35},
	"steam": {target = Vector3(1.2, 1, -0.3), dist = 13.0, yaw = 0.4, pitch = 0.45},
	"workshop": {target = Vector3(0, 1.8, 0), dist = 13.0, yaw = 0.35, pitch = 0.35},
	"clocktower": {target = Vector3(1.8, 3.4, 0), dist = 21.0, yaw = 0.3, pitch = 0.32},
	"castle": {target = Vector3(1.5, 3.5, 1), dist = 24.0, yaw = 0.35, pitch = 0.3},
	"cranes": {target = Vector3(0.5, 1.8, 0.5), dist = 17.0, yaw = 0.35, pitch = 0.42},
	"hideout": {target = Vector3(0.5, 2, 1.5), dist = 24.0, yaw = 0.35, pitch = 0.75},
	"fourstory": {target = Vector3(0, 5.5, 0), dist = 27.0, yaw = 0.55, pitch = 0.45},
	"pools": {target = Vector3(0, 1, 0), dist = 21.0, yaw = 0.3, pitch = 0.75},
	"cistern": {target = Vector3(-0.5, 2, 0), dist = 19.0, yaw = 0.35, pitch = 0.5},
	"temple": {target = Vector3(0, 6, 2), dist = 46.0, yaw = PI, pitch = 0.2},
	"gatehouse": {target = Vector3(0.5, 2, 0), dist = 13.0, yaw = 0.35, pitch = 0.3},
	"garden": {target = Vector3(0, 1, 2.5), dist = 23.0, yaw = 0.45, pitch = 0.5},
	"gallery": {target = Vector3(0, 1, 1), dist = 33.0, yaw = 0.0, pitch = 0.7},
	"towers": {target = Vector3(1.5, 3, 0), dist = 24.0, yaw = 0.35, pitch = 0.45},
	"fortress": {target = Vector3(0, 5.5, 1), dist = 48.0, yaw = 0.5, pitch = 0.5},
	"glasshouse": {target = Vector3(0, 2.2, 0), dist = 25.0, yaw = 0.4, pitch = 0.42},
}


static func make(name: String) -> BuildingExport.BuildingFile:
	if FIXTURES.has(name):
		return BuildingExport.parse(FileAccess.get_file_as_string(FIXTURES[name]))
	var makers := {
		"roofkit": ["Roof kit", _roof_kit], "rotation": ["Rotation demo", _rotation],
		"features": ["Features", _features], "fourstory": ["Four-story house", _four_story],
		"gatehouse": ["Gatehouse", _gatehouse], "glasshouse": ["Glasshouse", _glasshouse], "towers": ["Round towers", _towers], "fortress": ["Fortress", _fortress],
		"mill": ["Mill", _mill], "traps": ["Trap hall", _traps],
		"works": ["Machine hall", _works], "vault": ["Vault", _vault], "arcane": ["Mana vault", _arcane], "castle": ["Castle", _castle],
		"cranes": ["Crane yard", _cranes], "watermill": ["Water mill", _watermill], "hideout": ["Hideout", _hideout],
		"pools": ["Pools", _pools], "temple": ["Drowned temple", _temple], "cistern": ["Cistern", _cistern], "workshop": ["Workshop", _workshop], "bakery": ["Bakery", _bakery], "steam": ["Engine house", _steam], "clocktower": ["Clock tower", _clocktower],
		"garden": ["Cottage garden", _garden], "gallery": ["Plants, stations and props", _gallery],
		"town": ["Town pieces", _town],
	}
	var maker: Array = makers.get(name, ["Seed house", _seed])
	var file := BuildingExport.BuildingFile.new()
	file.name = maker[0]
	file.front = "+z"
	maker[1].call(file.world)
	return file


## An 8 x 8 m house: roof45 tiles in two rows a side, gable45Wide prisms in both ends,
## ridge and eaves.
static func _seed(w: BuildWorld) -> void:
	w.place(BuilderOps.room_keys(-8, -8, 8, 8, 1, 6, true), "plaster")
	w.carve(BuilderOps.wall_run_keys(-1, 8, 1, 8, 1, 4, true))  # door hole
	for z: int in [-8, 8]:
		for x: int in [-6, 4]:
			w.carve(BuilderOps.wall_run_keys(x, z, x + 2, z, 3, 2, true))
	for x: int in [-3, -1, 1, 3]:
		# At yaw 0 a roof rises toward +z, so the front slope turns round.
		w.place_piece("roof45", "thatch", Vector3(x, 4.5, 3), PI)
		w.place_piece("roof45", "thatch", Vector3(x, 4.5, -3))
		w.place_piece("roof45", "thatch", Vector3(x, 6.5, 1), PI)
		w.place_piece("roof45", "thatch", Vector3(x, 6.5, -1))
		w.place_piece("ridge45", "thatch", Vector3(x, 7, 0))
		w.place_piece("eave45", "wood", Vector3(x, 3.42, 4.08), PI)
		w.place_piece("eave45", "wood", Vector3(x, 3.42, -4.08))
	for x: float in [-4, 4]:
		w.place_piece("gable45Wide", "plaster", Vector3(x, 5.5, 0), PI / 2)
	w.place_piece("doorFrame", "wood", Vector3(0, 1.5, 4))
	for z: float in [-4, 4]:
		for x: float in [-2.5, 2.5]:
			w.place_piece("windowFrame", "wood", Vector3(x, 2, z), 0.0 if z > 0 else PI)
	for d: Array in [
		["table", Vector3(-1.5, 0.5, 0), 0], ["chair", Vector3(-1.5, 0.5, 1.25), PI],
		["candle", Vector3(-1.75, 1.28, 0), 0], ["mug", Vector3(-1.25, 1.28, 0), 0],  # to pick up in Play
		["hearth", Vector3(-3, 0.5, -2.5), 0], ["bed", Vector3(2.5, 0.5, -2.5), 0],
		["barrel", Vector3(1.25, 0.5, 3.25), 0], ["bookshelf", Vector3(0.5, 0.5, -3.5), 0],
		["stove", Vector3(-3, 0.5, 2.5), PI / 2], ["storageShelf", Vector3(3.25, 0.5, 2.5), -PI / 2],
		["torch", Vector3(1.5, 2, 3.925), PI], ["doctorTable", Vector3(2.9, 0.5, 0.5), -PI / 2],
		["forge", Vector3(-6, 0, 0), -PI / 2],
	]:
		w.place_decor(BuilderOps.decor_json(d[0], d[1], d[2]))


## The roof kit, gables and openings on a stone platform.
## The seed house's shell with glazed windows, x metres along.
static func _cottage(w: BuildWorld, x0: float, wall: String, roof: String) -> void:
	var c := roundi(x0 * 2)
	w.place(BuilderOps.room_keys(c - 8, -8, c + 8, 8, 1, 6, true), wall)
	w.carve(BuilderOps.wall_run_keys(c - 1, 8, c + 1, 8, 1, 4, true))
	for z: int in [-8, 8]:
		for x: int in [-6, 4]:
			var hole := BuilderOps.wall_run_keys(c + x, z, c + x + 2, z, 3, 2, true)
			w.carve(hole)
			w.place(hole, "glass")
	for x: float in [-3, -1, 1, 3]:
		w.place_piece("roof45", roof, Vector3(x0 + x, 4.5, 3), PI)
		w.place_piece("roof45", roof, Vector3(x0 + x, 4.5, -3))
		w.place_piece("roof45", roof, Vector3(x0 + x, 6.5, 1), PI)
		w.place_piece("roof45", roof, Vector3(x0 + x, 6.5, -1))
		w.place_piece("ridge45", "copper", Vector3(x0 + x, 7, 0))
	for x: float in [-4, 4]:
		w.place_piece("gable45Wide", wall, Vector3(x0 + x, 5.5, 0), PI / 2)
	w.place_piece("doorFrame", "wood", Vector3(x0, 1.5, 4))
	for z: float in [-4, 4]:
		for x: float in [-2.5, 2.5]:
			w.place_piece("windowFrame", "wood", Vector3(x0 + x, 2, z), 0.0 if z > 0 else PI)


## The four later materials: a slate roof and a clay tile roof with copper ridges and
## glazed windows, and between them a glasshouse on a brick footing with a copper frame.
static func _glasshouse(w: BuildWorld) -> void:
	_cottage(w, -11, "stone", "slate")
	_cottage(w, 11, "marble", "tile")
	w.place(BuilderOps.room_keys(-6, -4, 6, 4, 1, 2, true), "brick")
	w.place(BuilderOps.room_keys(-6, -4, 6, 4, 3, 4, true), "glass")
	w.carve(BuilderOps.wall_run_keys(-1, 4, 1, 4, 1, 4, true))
	for x: float in [-3, 3]:
		for z: float in [-2, 2]:
			w.place_piece("pole", "copper", Vector3(x, 1.5, z))
			w.place_piece("poleS", "copper", Vector3(x, 3, z))
	for x: float in [-2, 0, 2]:
		w.place_piece("roof30", "glass", Vector3(x, 4.08, 1), PI)
		w.place_piece("roof30", "glass", Vector3(x, 4.08, -1))
	for x: float in [-3, 3]:
		w.place_piece("gable30", "glass", Vector3(x, 4.08, 0), PI / 2)
	w.place_piece("doorFrame", "wood", Vector3(0, 1.5, 2))
	w.place_decor(BuilderOps.decor_json("fern", Vector3(-1.5, 0.5, -1), 0))
	w.place_decor(BuilderOps.decor_json("copperStill", Vector3(-2, 0.5, 3.5), 0))
	w.place_decor(BuilderOps.decor_json("table", Vector3(2, 0.5, 3.5), 0))
	w.place_decor(BuilderOps.decor_json("hourglass", Vector3(2, 1.28, 3.5), 0))


## A round keep of three storeys, a smaller stair tower, and a wall between them that ends in a
## round corner.
static func _towers(w: BuildWorld) -> void:
	var build := func(width: int, x: float, z: float, storeys: int, doors: Array) -> void:
		for i in storeys:
			w.place_round(RoundTower.tower(width, "stone", Vector3(x, i * RoundTower.STOREY, z), RoundTower.STOREY, i == 0))
		for id: int in w.pieces.keys():
			var p := w.pieces[id]
			var foot := RoundTower.centre_of(p)
			if not Vector2(foot.x, foot.z).is_equal_approx(Vector2(x, z)):
				continue
			var step := roundi(p.yaw / TAU * RoundTower.sides(width))
			if foot.y == 0 and step in doors:
				w.swap_piece(id, p.def_id + "Door")
			elif foot.y > 0 and step % (RoundTower.sides(width) / 4) == 0:
				w.swap_piece(id, p.def_id + "Slit")
	build.call(8, -5, 0, 3, [0])
	build.call(4, 7, 0, 2, [0])
	w.place(_block_keys(Vector3i(-2, 0, -1), Vector3i(10, 6, 0)), "stone")  # between the towers
	w.place(_block_keys(Vector3i(18, 0, -1), Vector3i(22, 6, 0)), "stone")
	w.place_round(RoundTower.corner(4, "stone", Vector3(11, 0, 1.5), RoundTower.STOREY, 1))
	w.place(_block_keys(Vector3i(25, 0, 3), Vector3i(26, 6, 9)), "stone")


## Every castle piece in one: round towers and a round corner in the curtain wall, a hall held up by
## buttresses and flying arches under dormers and chimneys, a drawbridge that a counterweight
## raises, and a wide gate behind a grate on a piston.
static func _fortress(w: BuildWorld) -> void:
	var fill := func(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
		w.place(_block_keys(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1)), "stone")
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	# The yard, without the corner that the round wall cuts off.
	w.place(_block_keys(Vector3i(-28, 0, -20), Vector3i(28, 1, 20)).filter(func(k: int) -> bool:
		var c := NodeKey.cell_of(k)
		return c.x < 20 or c.z >= -12 or Vector2(c.x + 1 - 20, c.z + 12).length() < 7.5), "stone")
	for storey in 3:
		for x: float in [-14, 14]:
			w.place_round(RoundTower.tower(6, "stone", Vector3(x, storey * 3.0, 10), 3, storey == 0))
		w.place_round(RoundTower.tower(4, "stone", Vector3(-14, storey * 3.0, -10), 3, storey == 0))
	for id: int in w.pieces.keys():
		var p := w.pieces[id]
		var foot := RoundTower.centre_of(p)
		var way := roundi(rad_to_deg(p.yaw))
		if foot.y < 0.1 and way == (45 if p.def_id == "round4" else 150 if foot.x < 0 else 210):
			w.swap_piece(id, p.def_id + "Door")
		elif foot.y > 0.1 and way % 90 == 0:
			w.swap_piece(id, p.def_id + "Slit")
	w.place_round(RoundTower.corner(8, "stone", Vector3(10, 0, -6), 4.5, 1))
	# The curtain wall and its battlements.
	fill.call(-22, 22, 1, 9, 18, 20)
	fill.call(-28, -26, 1, 9, -16, 14)
	fill.call(26, 28, 1, 9, -12, 14)
	fill.call(-24, 20, 1, 9, -20, -18)
	for i in range(-22, 22, 4):
		fill.call(i, i + 2, 9, 11, 19, 20)
		if i < 18:
			fill.call(i, i + 2, 9, 11, -20, -19)
	for i in range(-14, 13, 4):
		fill.call(-28, -27, 9, 11, i, i + 2)
		if i > -12:
			fill.call(27, 28, 9, 11, i, i + 2)
	for y: float in [1.5, 3.5]:
		w.place_piece("ladder", "wood", Vector3(8, y, 8.95), PI)

	# The moat and the bank beyond it.
	fill.call(-24, 24, 0, 1, 28, 30)
	for x: int in [-24, 22]:
		fill.call(x, x + 2, 0, 1, 25, 28)
	fill.call(-22, 0, 0, 1, 20, 21)
	fill.call(4, 22, 0, 1, 20, 21)
	w.pour_liquid(_block_keys(Vector3i(-22, 0, 21), Vector3i(22, 1, 28)), 0)
	w.place_piece("stairsHalf", "stone", Vector3(0.25, 0.25, 15.25), PI)

	# The drawbridge. Its shaft goes through the wall and up to the counterweight by the wall walk.
	w.carve(_block_keys(Vector3i(-2, 1, 18), Vector3i(3, 7, 20)) + _block_keys(Vector3i(3, 0, 17), Vector3i(4, 1, 20)))
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))
	put.call("bridge", 0, 0, 20, X)
	for x in [1, 2]:
		put.call("shaft", x, 0, 20, X)
	put.call("gearbox", 3, 0, 20, Y)
	for z in [19, 18]:
		put.call("shaft", 3, 0, z, Z)
	put.call("gearbox", 3, 0, 17, X)
	for y in range(1, 9):
		put.call("shaft", 3, y, 17, Y)
	put.call("gearbox", 3, 9, 17, Z)
	put.call("shaft", 4, 9, 17, X)
	w.set_decor_field(put.call("weight", 5, 9, 17, X), "rise", 8.0)
	put.call("shaft", 6, 9, 17, X)
	w.set_decor_field(put.call("crank", 7, 9, 17, X), "inv", true)  # lowers the bridge, winds up the stone

	# The gate at the back. The lower crank opens the grate, the upper one faces the other way and shuts it.
	w.carve(_block_keys(Vector3i(6, 1, -20), Vector3i(12, 7, -18)))
	put.call("crank", 2, 2, -17, -X)
	put.call("cog", 3, 2, -17, X)
	put.call("large_cog", 3, 3, -18, X)
	put.call("cog", 3, 4, -17, X)
	put.call("crank", 4, 4, -17, X)
	var piston: int = put.call("piston", 4, 3, -18, X)
	w.set_decor_field(piston, "rise", 3.0)
	var grate := NodeKey.piece(w.place_piece("grate", "iron", Vector3(3.5, 1.5, -8.75)))
	w.stretch(Stretch.target(w, grate).to(1, 1, 3))
	w.stretch(Stretch.target(w, grate).to(0, 1, 3.5))
	var why := w.attach(piston, [grate])
	assert(why == "", why)

	# The hall.
	w.place(BuilderOps.room_keys(-20, -10, 4, 4, 1, 14, false), "stone")
	w.carve(_block_keys(Vector3i(-9, 1, 3), Vector3i(-5, 5, 4)))
	w.place_piece("doorOpenWide", "wood", Vector3(-3.5, 1.5, 1.75))
	for x: float in [-7, 0]:
		var at := int(x * 2)
		w.carve(_block_keys(Vector3i(at - 1, 6, 3), Vector3i(at + 1, 8, 4)))
		w.place_piece("windowFrame", "wood", Vector3(x, 3.5, 1.75))
	for x: float in [-9, -5.5, -1.5, 1.5]:
		w.place_piece("buttress", "stone", Vector3(x, 3.25, 2.75), 0, 0, 0, Vector3(1, 5.5, 1.5))
	for z: int in [-7, 0]:
		fill.call(11, 12, 1, 7, z, z + 1)
		w.place_piece("arch4", "stone", Vector3(4, 5, z * 0.5 + 0.25), PI)
	var roof := RoofDef.make(false, Rect2(-10, -5, 12, 7), 7.5, 45, "x")
	roof.color = RoofDef.color_for("slate")
	w.place_roof(roof)
	var add := func(p: SupportGraph.PieceNode) -> void: w.place_piece(p.def_id, p.mat, p.pos, p.yaw, 0, 0, p.size)
	for x: float in [-7.5, -4, -0.5]:
		var foot := Vector3(x, roof.top_at(x, 1.25), 1.25)
		add.call(Rooftops.dormer("slate", foot, roof.normal_at(foot)))
	for x: float in [-9, 1]:
		w.place_piece("chimney", "brick", Vector3(x, roof.top_at(x, -2.5) + 0.7, -2.5))
	for p: BuildWorld.PieceNode in w.pieces.values():
		if RoundTower.is_panel(p.def_id) and p.box.end.y > 8.9 and is_zero_approx(p.yaw):
			add.call(Rooftops.spire(w, p, "slate"))

	for d: Array in [["table", Vector3(-6, 0.5, -1.5), 0.0], ["chair", Vector3(-6, 0.5, -0.25), PI], ["chair", Vector3(-6, 0.5, -2.75), 0.0],
			["table", Vector3(-2, 0.5, -1.5), 0.0], ["chair", Vector3(-2, 0.5, -0.25), PI], ["chair", Vector3(-2, 0.5, -2.75), 0.0],
			["torch", Vector3(-8, 3, -4.5), 0.0], ["torch", Vector3(0, 3, -4.5), 0.0], ["barrel", Vector3(8, 0.5, 5), 0.0], ["barrel", Vector3(9, 0.5, 5), 0.0]]:
		w.place_decor(BuilderOps.decor_json(d[0], d[1], d[2]))


static func _roof_kit(w: BuildWorld) -> void:
	w.place(BuilderOps.room_keys(-16, -10, 16, 10, 0, 1, false), "stone")
	var rest := func(id: String, mat: String, x: float, z: float, yaw := 0.0) -> void:
		var low := BuildWorld.PieceNode.new(id, mat, Vector3(x, 0, z), yaw).box.position.y
		w.place_piece(id, mat, Vector3(x, -low, z), yaw)
	for x: int in [-6, -4]:
		rest.call("roof30", "thatch", x, 1, PI)
		rest.call("roof30", "thatch", x, -1)
		rest.call("ridge30", "thatch", x, 0)
		rest.call("eave30", "wood", x, 2.6, PI)
	rest.call("gable30", "plaster", -7.5, 0, PI / 2)
	rest.call("gable45", "plaster", -1.5, 0, PI / 2)
	rest.call("hip45", "thatch", 2, 0)
	rest.call("hip30", "thatch", 5, 0)
	rest.call("valley45", "thatch", 2, 3)
	rest.call("valley30", "thatch", 5, 3)
	rest.call("doorFrame", "wood", 2, -3)
	rest.call("windowFrame", "wood", 4, -3)


## Pieces turned about every axis in 15-degree steps.
static func _rotation(w: BuildWorld) -> void:
	w.place(BuilderOps.room_keys(-14, -8, 14, 8, 0, 1, false), "stone")
	w.place_piece("roof30", "thatch", Vector3(-4.5, 0.65, 0), 0, 12)  # flipped: a slanted floor
	w.place_piece("roof30", "thatch", Vector3(-1, 1.15, -1), 0, 8)  # upright: a slanted wall
	w.place_piece("pipe", "iron", Vector3(2, 2, -1), 0, 0, 6)  # upright by its roll, climbable by its tag
	w.place_piece("climbPole", "iron", Vector3(3.5, 1.5, -1))
	w.place_piece("beam", "wood", Vector3(2.75, 0.35, 2), 0, 0, 1)
	w.place_piece("floor", "wood", Vector3(-3.5, 0.1, 3), 2 * BuildWorld.STEP_RAD)


## A cottage and turned copies of it, a hill with a house on a foundation, painted
## paths and an open cellar.
static func _features(w: BuildWorld) -> void:
	for i in 12:
		w.brush_terrain(Terrain.BrushOp.RAISE, 11, -11, 11, 0.3)
	for i in 44:
		var x := -14 + i * 0.5
		w.brush_terrain(Terrain.BrushOp.PAINT, x, 2.5 + sin(x * 0.4), 1.2, 1, 0, 4)
	w.end_terrain_stroke()

	w.place(BuilderOps.room_keys(-28, -6, -16, 2, 1, 5, true), "plaster")
	w.carve(BuilderOps.wall_run_keys(-23, 2, -21, 2, 1, 4, true))
	w.place_decor(BuilderOps.decor_json("bed", Vector3(-13, 0.5, -2), 0))
	var home := w.structure_at(NodeKey.cell(-20, 0, 0)).keys()
	w.place_roof(w.roof_over(home, false, 45, "thatch"))
	var cottage := Blueprint.make(w, home, "Cottage")
	for spot: Array in [[1, -10, -10], [2, -28, 12], [3, -8, 10]]:
		var t := cottage.turn(spot[0])
		w.stamp(t, Vector3i(spot[1] - t.footprint.position.x, -t.ground, spot[2] - t.footprint.position.y))

	w.place(w.foundation_keys(16, -30, 30, -18), "stone")
	var top := 0
	for k in w.cells:
		var c := NodeKey.cell_of(k)
		if Rect2i(16, -30, 14, 12).has_point(Vector2i(c.x, c.z)):
			top = maxi(top, c.y + 1)
	w.place(BuilderOps.room_keys(17, -29, 29, -19, top, 6, true), "wood")
	w.place_roof(w.roof_over(w.nodes_in_rect(17, -29, 29, -19).keys().filter(NodeKey.is_wall), true, 45, "brick"))
	w.dig_cellar(8, 6, 20, 16, 6, "stone")


## The four-story template, on its own.
static func _four_story(w: BuildWorld) -> void:
	var part := BlueprintFolder.new().find("Four-story house").turn(0)
	w.stamp(part, Vector3i(-part.footprint.size.x / 2, 0, -part.footprint.size.y / 2))


## The house templates in a row, and in front of them the ruin, town and yard pieces: all of it
## boxes and 8-sided cylinders (PieceRule), the houses ordinary walls, floors and roofs.
static func _town(w: BuildWorld) -> void:
	var folder := BlueprintFolder.new()
	var x := -22
	for name: String in ["Town house", "Tall town house", "Blacksmith", "Watch tower"]:
		var part := folder.find(name).turn(0)
		w.stamp(part, Vector3i(x * 2, 0, -24 - part.footprint.size.y / 2))
		x += 12
	var rows := [
		["ruinArch", "ruinColumn", "ruinColumnBroken", "ruinPedestal", "ruinDais", "ruinTealPool", "goldPile", "goldHoard", "grappleHook", "ropeCoil"],
		["townFence", "townStoneFence", "townGoods", "townLongCrate", "townLumber", "townStones", "townWheelbarrow", "townTent", "targetTree", "townLilyPad"],
		["townRockC", "townRockA", "townRockB", "townWall", "stoneArch"],
	]
	for i in rows.size():
		var at := -22.0
		for id: String in rows[i]:
			var def: BuilderCatalog.DecorDef = BuilderCatalog.decor[id]
			at += def.fp_w * 0.25 + 0.6
			w.place_decor(BuilderOps.decor_json(id, Vector3(at, 0, -4.0 + i * 5.5 + (2.0 if i == 2 else 0.0)), 0))
			at += def.fp_w * 0.25 + 0.6


## A stone wall with a portcullis two levers raise, a side door on a button, and
## torches that light themselves at night.
static func _gatehouse(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-10, 0, 12, 0, 0, 12, false), "stone")
	w.carve(BuilderOps.wall_run_keys(-2, 0, 2, 0, 0, 6, false))
	w.carve(BuilderOps.wall_run_keys(6, 0, 8, 0, 0, 4, false))
	var on_wall := func(type: String, x: float, y: float) -> int:
		return w.place_decor(MachineCatalog.part_json(type,
				Vector3(x, y - MachineCatalog.parts[type].size.y / 2, 0.5), 0, true))
	var on_floor := func(type: String, x: float, z: float) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, 0, z), 0))
	var left: int = on_wall.call("logic_lever", -1.5, 1.25)
	var right: int = on_wall.call("logic_lever", 1.5, 1.25)
	var both: int = on_wall.call("logic_and", -1.5, 2.25)
	var either: int = on_wall.call("logic_or", -1.5, 3.25)
	var plate: int = on_floor.call("logic_plate", 0, -1.5)  # lets anyone out
	var gate: int = on_floor.call("mech_portcullis", 0, 0.25)
	var press: int = on_wall.call("logic_button", 4.25, 1.25)
	w.set_decor_field(press, "time", 5)
	var door: int = on_floor.call("mech_door", 3.5, 0.25)
	var night: int = on_wall.call("logic_night", 2.25, 3.5)
	var torches := [-2.25, 2.25].map(func(x: float) -> int:
		return w.place_decor(BuilderOps.decor_json("torch", Vector3(x, 2, 0.5), 0)))
	for l: Array in [[left, both], [right, both], [both, either], [plate, either], [either, gate], [press, door],
			[night, torches[0]], [night, torches[1]]]:
		w.cycle_link(l[0], l[1])


## A dungeon hall with a basin each of water, lava and acid, stepping stones over the
## lava, and a pond outside.
static func _pools(w: BuildWorld) -> void:
	var solid := []
	for x in range(-20, 21):
		var along := posmod(x + 19, 13)  # 10 cells of basin, then 3 of walkway
		var walkway := along >= 10 or x == -20 or x == 20
		for z in range(-8, 8):
			for y in 4:
				var stone := absi(x) < 6 and z >= -2 and z < 1 and along % 4 != 0
				if walkway or z < -5 or z > 4 or y == 0 or (along < 4 and y == 1) or stone:
					solid.append(NodeKey.cell(x, y, z))
	w.place(solid, "stone")
	w.place(BuilderOps.wall_run_keys(-20, -8, 21, -8, 4, 6, false), "stone")
	for i in 3:
		w.pour_liquid(w.liquid_fill(Vector3i(-17 + 13 * i, 3, 3)), i)
	for x: float in [-3.75, 2.75]:
		w.place_decor(BuilderOps.decor_json("torch", Vector3(x, 3.25, -3.5), 0))
	for i in 3:
		w.brush_terrain(Terrain.BrushOp.LOWER, 0, 8.5, 4, 0.5)
	w.end_terrain_stroke()
	w.pour_liquid(w.liquid_fill(Vector3i(0, -2, 17)), 0)


## A windmill turns a millstone through a gearbox, with a clutch on a lever and a
## torch that burns while the stone turns. Outside, a treadwheel for the pawn drives
## a second stone.
static func _mill(w: BuildWorld) -> void:
	w.place(BuilderOps.room_keys(-6, -6, 6, 6, 1, 11, true), "plaster")
	w.carve(BuilderOps.wall_run_keys(6, -4, 6, 5, 1, 9, true))  # open side, to see in
	w.place_roof(w.roof_over(w.nodes_in_rect(-6, -6, 6, 6).keys().filter(NodeKey.is_wall), false, 45, "thatch"))
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json(type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))
	w.place_decor(RotationParts.place("mech_windmill", Vector3(0.25, 4.25, 3.075), Z))
	for z: int in [4, 3, 2]:
		put.call("mech_shaft", 0, 8, z, Z)
	put.call("mech_gearbox", 0, 8, 1, X)
	var clutch: int = put.call("mech_clutch", 0, 7, 1, Y)
	for y: int in [6, 5]:
		put.call("mech_shaft", 0, y, 1, Y)
	var sensor: int = put.call("mech_sensor", 0, 4, 1, Y)
	put.call("mech_shaft", 0, 3, 1, Y)
	w.place_decor(RotationParts.json("mech_millstone", Vector3(0.25, 1, 0.75), Y))

	w.place_decor(RotationParts.json("mech_treadwheel", Vector3(6.25, 1.25, 1), Z))
	for z: int in [0, -1]:
		put.call("mech_shaft", 12, 2, z, Z)
	put.call("mech_gearbox", 12, 2, -2, X)
	w.place_decor(RotationParts.json("mech_millstone", Vector3(6.25, 0.5, -0.75), Y))

	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(3.075, 1.5, 2.75), PI / 2, true))
	var torch := w.place_decor(BuilderOps.decor_json("torch", Vector3(3.075, 2, -2.5), PI / 2))
	w.cycle_link(lever, clutch)
	w.cycle_link(sensor, torch)


## A fall from a trough turns a large wheel with two millstones, a stream turns a small one
## with a saw, and a windmill on the wall waits for more sails.
static func _watermill(w: BuildWorld) -> void:
	var fill := func(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> Array:
		var keys := []
		for x in range(x0, x1):
			for y in range(y0, y1):
				for z in range(z0, z1):
					keys.append(NodeKey.cell(x, y, z))
		return keys
	w.place(fill.call(-21, 20, 0, 14, -1, 0), "stone")
	w.place(fill.call(-20, -13, 9, 10, 0, 2) + fill.call(-20, -13, 9, 11, 2, 3) + fill.call(-21, -20, 0, 11, 0, 3), "wood")
	for basin: Array in [[-15, -4], [8, 17]]:  # under the fall, and for the stream
		w.place(fill.call(basin[0], basin[1], 0, 1, 2, 3) + fill.call(basin[0], basin[0] + 1, 0, 1, 0, 2)
				+ fill.call(basin[1] - 1, basin[1], 0, 1, 0, 2), "stone")
		w.pour_liquid(fill.call(basin[0] + 1, basin[1] - 1, 0, 1, 0, 2), 0)
	w.pour_liquid(fill.call(-20, -12, 10, 11, 0, 2) + fill.call(-13, -12, 1, 10, 0, 2), 0)
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir := X) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))
	w.place_decor(RotationParts.json("mech_large_water_wheel", Vector3(-4.75, 2.25, 0.5), Z))
	put.call("gearbox", -10, 4, 2, Y)
	var line := {-7: "load_gauge", -5: "speed_gauge", -2: "gearbox", 4: "gearbox"}
	for x in range(-9, 5):
		var type: String = line.get(x, "shaft")
		put.call(type, x, 4, 2, Z if type == "gearbox" else X)
	for x: int in [-2, 4]:
		for y: int in [3, 2]:
			put.call("shaft", x, y, 2, Y)
		w.place_decor(RotationParts.json("mech_millstone", Vector3(x * 0.5 + 0.25, 0.5, 1.25), Y))
	w.place_decor(RotationParts.json("mech_water_wheel", Vector3(6.25, 0.75, 0.25), Z))
	put.call("shaft", 12, 1, 1, Z)
	put.call("gearbox", 12, 1, 2, Y)
	for x: int in [13, 14, 16]:
		put.call("shaft", x, 1, 2)
	put.call("speed_gauge", 15, 1, 2)
	put.call("saw", 17, 1, 2)
	var hub := RotationParts.json("mech_hub", Vector3(2.75, 5.75, 0.25), Z)
	for i in 6:
		hub = RotationParts.with_sail(hub, i > 3)
	w.place_decor(hub)
	put.call("shaft", 5, 11, -2, Z)
	put.call("load_gauge", 5, 11, -3, Z)
	put.call("dynamo", 5, 11, -4, -Z)


## One windmill turns a mixer, a press and, geared up to twice the speed, a saw bench.
## That takes all of its power. A lever on the wall stops each of them.
static func _workshop(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-10, -4, 11, -4, 0, 8, true), "stone")
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))
	put.call("windmill", -11, 6, 0, -X)
	for x in range(-9, 5):
		put.call("gearbox" if x in [-5, 0] else "shaft", x, 6, 0, Z if x in [-5, 0] else X)
	put.call("large_cog", 5, 6, 0, X)
	put.call("cog", 5, 5, 1, X)
	put.call("gearbox", 6, 5, 1, Z)
	put.call("shaft", 6, 2, 1, Y)
	put.call("shaft", 6, 3, 1, Y)
	put.call("gearbox", 6, 1, 1, Z)
	put.call("shaft", 0, 4, 0, Y)
	put.call("shaft", -5, 3, 0, Y)
	put.call("shaft", -5, 4, 0, Y)
	w.place_decor(RotationParts.json("mech_mixer", Vector3(-2.25, 0.75, 0.25), Y))
	w.place_decor(RotationParts.json("mech_press", Vector3(0.25, 1, 0.25), Y))
	w.place_decor(RotationParts.json("mech_sawmill", Vector3(4, 0.75, 0.75), X))
	for row: Array in [[put.call("clutch", -5, 5, 0, Y), -4.5], [put.call("clutch", 0, 5, 0, Y), -2.0],
			[put.call("clutch", 6, 4, 1, Y), 1.5]]:
		w.cycle_link(w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(row[1], 1, -1.925), 0, true)), row[0])


## Grain goes by belt to a millstone, the flour to a mixer that a pipe gives water, and
## the dough to a cask. The three belts turn together, joined by pulleys at the back.
static func _bakery(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-12, -4, 6, -4, 0, 8, true), "stone")
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, FlowParts.middle(Vector3i(x, y, z)), dir))
	var cask := func(centre: Vector3, holds: String) -> void:
		var id := w.place_decor(FlowParts.json("flow_cask", centre))
		if holds != "":
			w.set_decor_field(id, "holds", holds)
	put.call("windmill", -13, 6, 0, -X)
	for x in range(-11, 1):
		put.call("gearbox" if x in [-6, -1] else "shaft", x, 6, 0, Z if x in [-6, -1] else X)
	for y in range(2, 6):
		put.call("shaft", -6, y, 0, Y)
	for y in range(3, 6):
		put.call("shaft", -1, y, 0, Y)
	# To the back and down, for the belts.
	put.call("gearbox", 1, 6, 0, Y)
	put.call("shaft", 1, 6, -1, Z)
	put.call("shaft", 1, 6, -2, Z)
	put.call("gearbox", 1, 6, -3, X)
	for y in range(1, 6):
		put.call("shaft", 1, y, -3, Y)
	put.call("gearbox", 1, 0, -3, X)
	var last := 0
	for x: int in [1, -4, -9]:
		for i in 2:
			put.call("conveyor", x + i, 0, 0, Z)
		put.call("shaft", x, 0, -1, Z)
		var pulley: int = put.call("pulley", x, 0, -2, Z)
		if last != 0:
			w.cycle_link(last, pulley)
		last = pulley
	w.place_decor(RotationParts.json("mech_millstone", Vector3(-2.75, 0.5, 0.25), Y))
	w.place_decor(RotationParts.json("mech_mixer", Vector3(-0.25, 0.75, 0.25), Y))
	cask.call(Vector3(-5, 0.5, 0), "grain")
	cask.call(Vector3(2, 0.5, 0), "")
	cask.call(Vector3(0.5, 2.5, 1), "water")
	w.place_decor(FlowParts.json("flow_pipe", FlowParts.middle(Vector3i(0, 3, 1))))


## A corridor one storey up, to be walked from -x to +x: a portcullis falls behind you,
## then spikes, darts and a trapdoor, and a rigged chest at the end.
static func _traps(w: BuildWorld) -> void:
	var stone := []
	for x in range(-20, 20):
		for z in range(-3, 3):
			stone.append(NodeKey.cell(x, 4, z))
			if z in [-3, 2] or x in [-20, 19, 4, 11]:
				for y in 4:
					stone.append(NodeKey.cell(x, y, z))
	w.place(stone, "stone")
	w.place(BuilderOps.room_keys(-20, -3, 20, 3, 5, 5, true).filter(NodeKey.is_wall), "stone")
	w.carve(BuilderOps.wall_run_keys(-20, 3, 20, 3, 7, 3, true))  # low in front, to see in
	w.carve([NodeKey.cell(7, 0, 2), NodeKey.cell(8, 0, 2), NodeKey.cell(7, 1, 2), NodeKey.cell(8, 1, 2),
			NodeKey.cell(7, 2, 2), NodeKey.cell(8, 2, 2), NodeKey.cell(7, 3, 2), NodeKey.cell(8, 3, 2)])  # out of the pit
	w.place(BuilderOps.wall_run_keys(-13, -3, -13, -2, 5, 5, true) + BuilderOps.wall_run_keys(-13, 2, -13, 3, 5, 5, true), "stone")
	const TOP := 2.5
	var on_floor := func(type: String, x: float, z: float, turns := 0) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, TOP, z), turns * PI / 2))
	var on_wall := func(type: String, x: float, y: float, z: float, turns := 0) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, TOP + y, z), turns * PI / 2, true))
	var gate: int = on_floor.call("mech_portcullis", -6.5, 0, 1)
	w.set_decor_field(gate, "inv", true)
	var behind: int = on_floor.call("logic_hidden_plate", -5, 0)
	var latch: int = on_wall.call("logic_latch", -5, 1.25, -1.425)
	var hidden: int = on_floor.call("logic_hidden_plate", -2.5, 0)
	var links := [[behind, latch], [latch, gate]]
	for z: int in [-1, 0, 1]:
		links.append([hidden, on_floor.call("trap_spikes", -1.5, z)])
	var wire: int = on_wall.call("logic_tripwire", 0.75, 0.25, -1.425)
	for y: float in [0.6, 1.1]:
		links.append([wire, on_wall.call("trap_darts", 9.925, y, 0, 3)])
	var step: int = on_floor.call("logic_hidden_plate", 2.75, 0)
	for x: int in [4, 5]:
		links.append([step, w.place_trapdoor(MachineCatalog.part_json("trap_trapdoor", Vector3(x, TOP - 0.1, 0), 0))])
	var chest: int = on_floor.call("logic_chest", 9.5, -0.75, 3)
	links.append([chest, on_wall.call("trap_flame", 8.5, 0.75, -1.425)])
	var lever: int = on_wall.call("logic_lever", 6.5, 1, -1.425)
	for l: Array in links + [[lever, latch], [lever, latch]]:  # twice: reset
		w.cycle_link(l[0], l[1])


## One windmill drives a line shaft under the roof: a boulder held back at the start,
## two blades, a crusher, three saws, and a wall that a hidden plate sets going.
static func _works(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-20, -4, 20, -4, 0, 10, true), "stone")
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var at := func(x: int, y: int, z: int) -> Vector3: return Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25
	var put := func(type: String, centre: Vector3, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, centre, dir))
	put.call("windmill", at.call(-22, 8, 0), -X)
	put.call("shaft", at.call(-20, 8, 0), X)
	var line := {-19: "gearbox", -8: "blade", -4: "blade", 1: "gearbox", 8: "gearbox", 16: "gearbox"}
	for x in range(-19, 17):
		var type: String = line.get(x, "shaft")
		put.call(type, at.call(x, 8, 0), Y if x == 8 else Z if type == "gearbox" else X)
	# The boulder, let go by a clutch.
	for y: int in [7, 6, 5, 4, 3]:
		put.call("shaft", at.call(-19, y, 0), Y)
	var hold: int = put.call("clutch", at.call(-19, 2, 0), Y)
	put.call("gearbox", at.call(-19, 1, 0), Z)
	put.call("boulder", Vector3(-8.25, 0.75, 0.25), X)
	put.call("crusher", Vector3(0.75, 3.5, 0.25), Y)
	# Down the back wall to the saws.
	put.call("shaft", at.call(8, 8, -1), Z)
	put.call("shaft", at.call(8, 8, -2), Z)
	put.call("gearbox", at.call(8, 8, -3), X)
	for y: int in [7, 6, 5, 4, 3, 2]:
		put.call("shaft", at.call(8, y, -3), Y)
	put.call("gearbox", at.call(8, 1, -3), X)
	for z: int in [-2, -1, 0, 1, 2]:
		put.call("shaft" if z % 2 else "saw", at.call(8, 1, z), Z)
	# The closing wall.
	for y: int in [7, 6, 5, 3]:
		put.call("shaft", at.call(16, y, 0), Y)
	var push: int = put.call("clutch", at.call(16, 4, 0), Y)
	put.call("gearbox", at.call(16, 2, 0), Z)
	put.call("ram", Vector3(7.75, 1.25, 0.25), -X)

	var plate := w.place_decor(MachineCatalog.part_json("logic_hidden_plate", Vector3(-3.5, 0, 0.25), 0))
	var far := w.place_decor(MachineCatalog.part_json("logic_hidden_plate", Vector3(3, 0, 0.25), 0))
	var latch := w.place_decor(MachineCatalog.part_json("logic_latch", Vector3(3, 1.25, -1.925), 0, true))
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-6.5, 1, -1.925), 0, true))
	w.set_decor_field(latch, "inv", true)  # a clutch lets go on a signal
	for l: Array in [[plate, hold], [far, latch], [latch, push], [lever, latch], [lever, latch]]:
		w.cycle_link(l[0], l[1])


## A windmill's dynamo and a battery behind the wall run a shock floor and two turrets.
## A lever by the entrance opens the relay and cuts the power.
static func _vault(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-14, -4, 14, -4, 0, 8, true), "brick")
	w.place(BuilderOps.wall_run_keys(14, -4, 14, 4, 0, 8, true), "brick")
	w.place(BuilderOps.wall_run_keys(4, -4, 4, -1, 0, 5, true), "stone")  # cover
	var hub := Vector3(-3.75, 4.75, -3.25)
	w.place_decor(RotationParts.json("mech_windmill", hub, Vector3.LEFT))
	var dynamo := w.place_decor(RotationParts.json("mech_dynamo", hub + Vector3.RIGHT, Vector3.RIGHT))
	var on_floor := func(type: String, at: Vector3, turns := 0) -> int:
		return w.place_decor(MachineCatalog.part_json(type, at, turns * PI / 2))
	var on_wall := func(type: String, x: float, y: float) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, y, -1.925), 0, true))
	var top: int = on_floor.call("elec_insulator", Vector3(-1.5, 4, -2))
	var battery: int = on_floor.call("elec_battery", Vector3(-1.5, 0, -1.7))
	var relay: int = on_wall.call("elec_relay", 0, 1.5)
	var cables := [[dynamo, top], [top, battery], [battery, relay]]
	var last := relay
	for x: int in [-1, 0, 1]:
		for z: int in [0, 1]:
			if x != 0 and z == 1:
				continue
			var plate: int = on_floor.call("trap_shock", Vector3(x + 0.5, 0, z + 0.5))
			cables.append([last, plate])
			last = plate
	for z: float in [-0.5, 1.25]:
		var gun: int = on_floor.call("trap_turret", Vector3(6.5, 0, z), 3)
		cables.append([last, gun])
		last = gun
	var lever: int = on_wall.call("logic_lever", -5, 1)
	w.set_decor_field(relay, "inv", true)
	for l: Array in cables + [[lever, relay]]:
		w.cycle_link(l[0], l[1])


## A crank fills a mana crystal, which keeps its power until someone steps on the glyph
## plate in front of the chest: then a rune line carries it to two shock floors. The plate switches those
## too, or the crank would run them while it fills the crystal.
static func _arcane(w: BuildWorld) -> void:
	w.place(BuilderOps.wall_run_keys(-10, -4, 8, -4, 0, 6, true), "stone")
	w.place(BuilderOps.wall_run_keys(8, -4, 8, 4, 0, 6, true), "stone")
	var hub := Vector3(-3.75, 0.75, -1.25)
	w.place_decor(RotationParts.json("mech_crank", hub, Vector3.LEFT))
	var dynamo := w.place_decor(RotationParts.json("mech_dynamo", hub + Vector3.RIGHT * 0.5, Vector3.RIGHT))
	var on_floor := func(type: String, x: float, z: float) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, 0, z), 0))
	var crystal: int = on_floor.call("elec_crystal", -1.5, -1.25)
	var glyph: int = on_floor.call("logic_glyph", 1.5, 0.5)
	var near: int = on_floor.call("trap_shock", 0.5, 0.5)
	var far: int = on_floor.call("trap_shock", 2.5, 0.5)
	w.place_decor(MachineCatalog.part_json("logic_chest", Vector3(1.5, 0, -1.2), 0))
	var runes: Array[Dictionary] = [Wires.entry(Vector3(-1.25, 0, -0.75), Vector3.UP, Wires.RUNE)]
	for x in range(-3, 5):  # from the crystal past both floors
		runes.append(Wires.entry(Vector3(x * 0.5 + 0.25, 0, -0.25), Vector3.UP, Wires.RUNE))
	w.place_all_decor(runes)
	for l: Array in [[dynamo, crystal], [glyph, crystal], [glyph, near], [glyph, far]]:
		w.cycle_link(l[0], l[1])


## A windmill drives two lines. One passes a gearshift on a night sensor to the winch of
## the gate and to the drawbridge, so both shut at night. The other turns a lift up the
## tower, whose own gearshift follows two levers, one at each end.
static func _castle(w: BuildWorld) -> void:
	var fill := func(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
		var keys := []
		for x in range(x0, x1):
			for y in range(y0, y1):
				for z in range(z0, z1):
					keys.append(NodeKey.cell(x, y, z))
		w.place(keys, "stone")
	fill.call(-12, 13, 0, 3, -4, 2)  # the castle's side of the ditch
	fill.call(-6, 7, 0, 3, 10, 16)  # and the far side
	fill.call(-12, 13, 3, 14, 1, 2)
	w.carve(BuilderOps.wall_run_keys(-2, 1, 2, 1, 3, 6, false))
	fill.call(13, 17, 0, 14, -4, 7)  # the tower the lift goes up
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, dir := X) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, 2) * 0.5 + Vector3.ONE * 0.25, dir))
	var shafts := func(x0: int, x1: int, y0: int, y1: int) -> void:
		for x in range(x0, x1 + 1):
			for y in range(y0, y1 + 1):
				put.call("shaft", x, y, X if y0 == y1 else Y)
	put.call("windmill", -14, 13, -X)
	shafts.call(-12, -11, 13, 13)
	put.call("gearbox", -10, 13, Z)
	var night_shift: int = put.call("gearshift", -10, 12, Y)
	put.call("gearbox", -10, 11, Z)
	shafts.call(-9, -1, 11, 11)
	var winch: int = put.call("winch", 0, 11)
	w.set_decor_field(winch, "inv", true)
	shafts.call(-10, -10, 3, 10)
	put.call("gearbox", -10, 2, Z)
	shafts.call(-9, -1, 2, 2)
	w.set_decor_field(put.call("bridge", 0, 2), "inv", true)
	shafts.call(-9, 2, 13, 13)
	var lift_shift: int = put.call("gearshift", 3, 13)
	shafts.call(4, 8, 13, 13)
	put.call("gearbox", 9, 13, Z)
	shafts.call(9, 9, 1, 12)
	put.call("gearbox", 9, 0, Z)
	var lift: int = put.call("lift", 10, 0)
	w.set_decor_field(lift, "rise", 7.0)
	var gate := w.place_decor(MachineCatalog.part_json("mech_portcullis", Vector3(0, 1.5, 0.75), 0))
	var night := w.place_decor(MachineCatalog.part_json("logic_night", Vector3(-3.5, 6.05, 1), 0, true))
	var low := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(6.5, 0.9, 3), -PI / 2, true))
	var high := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(7, 7, 3), -PI / 2))
	var either := w.place_decor(MachineCatalog.part_json("logic_xor", Vector3(3, 6, 1), 0, true))
	for l: Array in [[winch, gate], [night, night_shift], [low, either], [high, either], [either, lift_shift]]:
		w.cycle_link(l[0], l[1])


## Three things made of ordinary blocks that a windmill moves: a wall with a bookcase
## that slides aside and shows a hidden room, a round floor that turns, and a drawbridge.
## The shafts run through the walls and round the outside.
static func _hideout(w: BuildWorld) -> void:
	var fill := func(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int, mat: String) -> void:
		w.place(_block_keys(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1)), mat)
	fill.call(-8, 12, 0, 3, -8, 8, "stone")  # what it all stands on
	fill.call(-6, 6, 0, 3, 16, 22, "stone")  # and the far side of the ditch
	for x: int in [-8, 5, 11]:
		fill.call(x, x + 1, 3, 8, -8, 8, "brick")
	for z: int in [-8, 7]:
		fill.call(-7, 11, 3, 8, z, z + 1, "brick")
	fill.call(-8, 12, 8, 9, -8, 8, "wood")
	w.carve(_block_keys(Vector3i(-2, 3, 7), Vector3i(2, 7, 8)))
	var disc := _block_keys(Vector3i(-3, 2, -3), Vector3i(4, 3, 4)).filter(func(k: int) -> bool:
		var c := NodeKey.cell_of(k)
		return c.x * c.x + c.z * c.z <= 10)
	w.carve(disc)
	w.place(disc, "wood")
	var deck := _block_keys(Vector3i(-2, 2, 8), Vector3i(2, 3, 16))
	w.place(deck, "wood")
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))
	put.call("windmill", -12, 7, -9, -X)
	put.call("shaft", -10, 7, -9, X)
	put.call("gearbox", -9, 7, -9, Z)
	# Along the back, down to the floor that turns and through the wall to the bookcase.
	for x in range(-8, 5):
		if x != 0:
			put.call("shaft", x, 7, -9, X)
	put.call("gearbox", 0, 7, -9, Z)
	for y in range(1, 7):
		put.call("clutch" if y == 4 else "shaft", 0, y, -9, Y)
	put.call("gearbox", 0, 0, -9, X)
	for z in range(-8, 0):
		put.call("shaft", 0, 0, z, Z)
	put.call("gearbox", 0, 0, 0, X)
	var floor_: int = put.call("bearing", 0, 1, 0, Y)
	put.call("gearbox", 5, 7, -9, Y)
	var shelf_shift: int = put.call("gearshift", 5, 7, -8, Z)
	for z in range(-7, -3):
		put.call("shaft", 5, 7, z, Z)
	var piston: int = put.call("piston", 5, 7, -3, Z)
	# Round the side to the bridge.
	for y in range(3, 7):
		put.call("shaft", -9, y, -9, Y)
	put.call("gearbox", -9, 2, -9, X)
	var bridge_shift: int = put.call("gearshift", -9, 2, -8, Z)
	for z in range(-7, 8):
		put.call("shaft", -9, 2, z, Z)
	put.call("gearbox", -9, 2, 8, Y)
	for x in range(-8, -3):
		put.call("shaft", x, 2, 8, X)
	var hinge: int = put.call("bearing", -3, 2, 8, X)

	for d: Array in [["table", Vector3(0, 1.5, 0), 0.0], ["chair", Vector3(0, 1.5, 1.25), PI], ["chair", Vector3(0, 1.5, -1), 0.0],
			["barrel", Vector3(-3, 1.5, -3), 0.0], ["bed", Vector3(4.25, 1.5, -2.5), 0.0], ["storageShelf", Vector3(5, 1.5, 0), -PI / 2],
			["torch", Vector3(-3.5, 3, 0), PI / 2], ["torch", Vector3(5.5, 3, 1), -PI / 2]]:
		w.place_decor(BuilderOps.decor_json(d[0], d[1], d[2]))
	var shelf := w.place_decor(BuilderOps.decor_json("bookshelf", Vector3(2.25, 1.5, 0), -PI / 2))
	var why := [w.attach(floor_, disc), w.attach(hinge, deck),
			w.attach(piston, _block_keys(Vector3i(5, 3, -2), Vector3i(6, 8, 2)), [shelf])]
	assert(why == ["", "", ""], str(why))
	w.set_decor_field(floor_, "arc", 360.0)
	w.set_decor_field(hinge, "arc", -90.0)  # up, not down into the ditch
	w.set_decor_field(hinge, "inv", true)
	var by_shelf := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(2.5, 2.4, 2.75), -PI / 2, true))
	var by_door := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-1.75, 2.4, 3.5), PI, true))
	w.cycle_link(by_shelf, shelf_shift)
	w.cycle_link(by_door, bridge_shift)
	w.room_settings = [{"at": [8, 3, 0], "hidden": true}]


static func _block_keys(from: Vector3i, to: Vector3i) -> Array[int]:
	var keys: Array[int] = []
	for x in range(from.x, to.x):
		for y in range(from.y, to.y):
			for z in range(from.z, to.z):
				keys.append(NodeKey.cell(x, y, z))
	return keys


## Four workers on a crane, each with a lever: two wind the rope down and up, two swing
## the boom. One crate stands ready under the boom, a stone deck takes the crates. Behind,
## a worker in a treadwheel grinds grain.
static func _cranes(w: BuildWorld) -> void:
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var fill := func(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
		var keys := []
		for x in range(x0, x1):
			for y in range(y0, y1):
				for z in range(z0, z1):
					keys.append(NodeKey.cell(x, y, z))
		w.place(keys, "stone")
	fill.call(-3, 4, 0, 2, -9, -5)  # the deck
	fill.call(-4, 5, 0, 3, 9, 10)  # the wall with the levers
	var crane := RotationParts.json("mech_crane", Vector3(0.25, 0.75, 0.25), X)
	w.place_decor(crane)
	var workers := []
	for n: Vector3 in [-X, X, -Z, Z]:
		workers.append(w.place_decor(RotationParts.place("mech_worker", Vector3(0.25, 1.25, 0.25) + n * 0.75, n, 0, crane)))
	for i in 4:
		var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-1.25 + i, 0.9, 5), 0, true))
		w.cycle_link(lever, workers[i])
	for at: Vector3 in [Vector3(3.25, 0, 0.25), Vector3(2.75, 0, 2.75), Vector3(4.5, 0, 1.5)]:
		w.place_decor(MachineCatalog.part_json("mech_crate", at, 0))

	const WHEEL := Vector3(-5.75, 1.25, 0.5)
	var wheel := RotationParts.json("mech_treadwheel", WHEEL, Z)
	w.place_decor(wheel)
	w.place_decor(RotationParts.place("mech_worker", WHEEL, X, 0, wheel))
	for z: float in [0.25, 0.75]:
		w.place_decor(RotationParts.json("mech_shaft", WHEEL - Z * (z + 0.5), Z))
	w.place_decor(RotationParts.json("mech_gearbox", WHEEL - Z * 1.75, X))
	w.place_decor(RotationParts.json("mech_millstone", WHEEL - Z * 1.75 - Y * 0.75, Y))


## A windmill's bucket pump lifts a well into a raised cistern. A lever opens the valve
## that lets it run down into a pit. A second pump, on a hand crank, fills one cask with
## grain from another, whose signal lights a torch when it is full. A second
## windmill turns a belt that carries ore along the front.
static func _cistern(w: BuildWorld) -> void:
	var solid := []
	for x in range(-14, 14):
		for z in range(-5, 5):
			var well := x >= -10 and x < -4 and z >= -3 and z < 3
			var pit := x >= 6 and x < 12 and z >= -3 and z < 3
			for y in 5:
				if y == 0 or not well and not pit:
					solid.append(NodeKey.cell(x, y, z))
	for x in range(-2, 5):  # the cistern on its plinth
		for z in range(-5, 2):
			for y in range(5, 12):
				if y < 9 or x in [-2, 4] or z in [-5, 1]:
					solid.append(NodeKey.cell(x, y, z))
	w.place(solid, "stone")
	w.pour_liquid(w.liquid_fill(Vector3i(-7, 4, 0)), 0)
	var pipe := func(from: Vector3i, to: Vector3i) -> void:
		var step := (to - from).sign()
		var cell := from
		while true:
			w.place_decor(FlowParts.json("flow_pipe", FlowParts.middle(cell)))
			if cell == to:
				break
			cell += step
	var turn := func(type: String, cell: Vector3i, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, FlowParts.middle(cell), dir))
	const Y := 12
	turn.call("windmill", Vector3i(-7, Y, 7), Vector3.BACK)
	for z in range(0, 6):
		turn.call("shaft", Vector3i(-7, Y, z), Vector3.BACK)
	turn.call("pump", Vector3i(-7, Y, -1), Vector3.BACK)
	for y in range(5, 12, 3):  # a post, so the train hangs on something
		w.place([NodeKey.cell(-7, y, 5), NodeKey.cell(-7, y + 1, 5), NodeKey.cell(-7, y + 2, 5)], "wood")
	pipe.call(Vector3i(-7, 1, -1), Vector3i(-7, Y - 1, -1))
	pipe.call(Vector3i(-7, Y + 1, -1), Vector3i(0, Y + 1, -1))
	# Out through the cistern's wall, and down over the pit.
	pipe.call(Vector3i(3, 9, -1), Vector3i(3, 9, -1))
	pipe.call(Vector3i(5, 9, -1), Vector3i(6, 9, -1))
	var valve := w.place_decor(FlowParts.json("flow_valve", FlowParts.middle(Vector3i(7, 9, -1))))
	pipe.call(Vector3i(8, 9, -1), Vector3i(9, 9, -1))
	pipe.call(Vector3i(9, 8, -1), Vector3i(9, 7, -1))
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1.25, 3.4, 1), 0, true))
	w.cycle_link(lever, valve)
	# Grain, by hand.
	var full := w.place_decor(FlowParts.json("flow_cask", Vector3(-1, 3, 1.5)))
	w.set_decor_field(full, "holds", "grain")
	turn.call("pump", Vector3i(-2, 7, 2), Vector3.BACK)
	turn.call("crank", Vector3i(-2, 7, 3), Vector3.BACK)
	pipe.call(Vector3i(-2, 8, 2), Vector3i(1, 8, 2))
	var empty := w.place_decor(FlowParts.json("flow_cask", Vector3(1, 3, 1.5)))
	pipe.call(Vector3i(1, 7, 2), Vector3i(1, 7, 2))
	var torch := w.place_decor(BuilderOps.decor_json("torch", Vector3(-0.4, 3.6, 1), 0))
	var ore := w.place_decor(FlowParts.json("flow_cask", Vector3(-4.5, 0.5, 4.5)))
	w.set_decor_field(ore, "holds", "ore")
	for x in range(-8, 2):
		turn.call("conveyor", Vector3i(x, 0, 8), Vector3.BACK)
	w.place_decor(FlowParts.json("flow_cask", Vector3(1.5, 0.5, 4.5)))
	var mill: int = turn.call("windmill", Vector3i(-10, 6, 11), Vector3.LEFT)
	w.set_decor_field(mill, "inv", true)
	turn.call("gearbox", Vector3i(-8, 6, 11), Vector3.BACK)
	for y in range(1, 6):
		turn.call("shaft", Vector3i(-8, y, 11), Vector3.UP)
	turn.call("gearbox", Vector3i(-8, 0, 11), Vector3.RIGHT)
	for z in range(9, 11):
		turn.call("shaft", Vector3i(-8, 0, z), Vector3.BACK)
	w.cycle_link(empty, torch)


## Two boilers on a firebox run a saw bench and the belt that brings their timber on one
## side, and the pump that brings their water on the other. A third, over lava, has no pump.
static func _steam(w: BuildWorld) -> void:
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, FlowParts.middle(Vector3i(x, y, z)), dir))
	var pipes := func(cells: Array) -> void:
		for cell: Vector3i in cells:
			w.place_decor(FlowParts.json("flow_pipe", FlowParts.middle(cell)))
	var block := func(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> Array:
		var keys := []
		for x in range(x0, x1):
			for y in range(y0, y1):
				for z in range(z0, z1):
					keys.append(NodeKey.cell(x, y, z))
		return keys
	w.place_decor(FlowParts.json("steam_firebox", Vector3(0, 0.25, 0)))
	w.place_decor(FlowParts.json("steam_boiler", Vector3(0, 1, 0)))
	w.place_decor(FlowParts.json("steam_boiler", Vector3(0, 2, 0)))
	# Water, out of a trough at the back.
	w.place(block.call(-8, 0, -11, 1, 3, -3), "stone")
	w.carve(block.call(-7, 0, -10, 0, 3, -4))
	w.pour_liquid(block.call(-7, 0, -10, 0, 2, -4), 0)
	put.call("engine", -3, 1, -1, -Z)
	put.call("pump", -3, 1, -2, Z)
	pipes.call([Vector3i(-3, 0, -2), Vector3i(-3, 0, -3), Vector3i(-3, 0, -5), Vector3i(-3, 2, -2), Vector3i(-2, 2, -2), Vector3i(-1, 2, -2)])
	# Timber, and the saw bench.
	var engine: int = put.call("engine", 2, 1, 0, Z)
	put.call("gearbox", 2, 1, 1, Y)
	w.place_decor(RotationParts.json("mech_sawmill", Vector3(1.25, 0.75, 1.5), Z))
	put.call("cog", 1, 1, 1, X)
	put.call("cog", 1, 0, 1, X)
	put.call("shaft", 0, 0, 1, X)
	w.set_decor_field(engine, "inv", true)  # so that the belt runs to the fire
	for z in range(1, 5):
		put.call("conveyor", -1, 0, z, X)
	var cask := w.place_decor(FlowParts.json("flow_cask", Vector3(-0.5, 0.5, 3)))
	w.set_decor_field(cask, "holds", "timber")
	w.place(block.call(5, 0, 4, 6, 3, 5), "wood")
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(2.75, 0.9, 2.5), 0, true))
	w.set_decor_field(lever, "on", true)
	w.cycle_link(lever, engine)
	# Over lava, and nobody brings it water.
	w.place(block.call(7, 0, -3, 13, 1, 2), "stone")
	w.carve(block.call(8, 0, -2, 10, 1, 0))
	w.pour_liquid(block.call(8, 0, -2, 10, 1, 0), 1)
	w.place_decor(FlowParts.json("steam_boiler", Vector3(4.5, 1, -0.5)))
	put.call("engine", 11, 2, -1, Z)
	put.call("speed_gauge", 11, 2, 0, Z)


## Clockwork, and hardly a signal in it. Left: whoever steps on the treadle opens the gate.
## Middle: a windmill, held at one speed by a governor, drives an escapement that rings the
## bell, and a tripwire lets a weight fall that raises the gate. Right: an hourglass opens
## the door, and a sluice fills a channel until the wheel in it turns.
static func _clocktower(w: BuildWorld) -> void:
	const X := Vector3.RIGHT
	const Y := Vector3.UP
	const Z := Vector3.BACK
	var put := func(type: String, x: int, y: int, z: int, dir := X, fields := {}) -> int:
		var part := RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir)
		part.merge(fields)
		return w.place_decor(part)
	var on_floor := func(type: String, x: float, z: float) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, 0, z), 0))
	w.place(_block_keys(Vector3i(-22, 0, -1), Vector3i(-8, 9, 0)) + _block_keys(Vector3i(-8, 0, -1), Vector3i(6, 13, 0))
			+ _block_keys(Vector3i(-8, 13, -1), Vector3i(-1, 18, 0)) + _block_keys(Vector3i(1, 13, -1), Vector3i(6, 18, 0))
			+ _block_keys(Vector3i(6, 0, -1), Vector3i(14, 7, 0)), "stone")
	w.carve(_block_keys(Vector3i(-14, 0, -1), Vector3i(-10, 6, 0)) + _block_keys(Vector3i(-2, 0, -1), Vector3i(2, 6, 0))
			+ _block_keys(Vector3i(8, 0, -1), Vector3i(10, 4, 0)))

	# The treadle and its gate.
	put.call("treadle", -9, 0, 1)
	put.call("gearbox", -10, 0, 1, Z)
	for y in range(1, 7):
		put.call("shaft", -10, y, 1, Y)
	put.call("gearbox", -10, 7, 1, Z)
	put.call("counterweight", -11, 7, 1)
	var winch: int = put.call("winch", -12, 7, 1)
	w.cycle_link(winch, on_floor.call("mech_portcullis", -6, -0.25))
	w.place(_block_keys(Vector3i(-20, 0, 0), Vector3i(-18, 1, 3)), "wood")
	put.call("water_clock", -19, 2, 1)
	put.call("shaft", -17, 2, 1)
	put.call("large_cog", -16, 2, 1)

	# The clock.
	put.call("windmill", 6, 12, 1)
	put.call("governor", 4, 12, 1, X, {"rpm": 12.0})
	var cam: int = put.call("cam", 3, 12, 1, X, {"lobes": 2.0})
	put.call("escapement", 2, 12, 1, -X)
	put.call("shaft", 1, 12, 1)
	put.call("bell", 0, 12, 1)
	put.call("cog", -1, 12, 1)
	for x: float in [-1.5, 1.5]:
		w.cycle_link(cam, w.place_decor(BuilderOps.decor_json("torch", Vector3(x, 2, 0), 0)))

	# The weight. A crank with a ratchet winds it up.
	put.call("crank", -8, 2, 1, -X)
	put.call("ratchet", -7, 2, 1)
	put.call("gearbox", -6, 2, 1, Z)
	for y in range(3, 15):
		put.call("shaft", -6, y, 1, Y)
	put.call("gearbox", -6, 15, 1, Z)
	var weight: int = put.call("weight", -5, 15, 1, X, {"rise": 8.0})
	put.call("shaft", -4, 15, 1)
	winch = put.call("winch", -3, 15, 1)
	var pulley: int = put.call("block", -2, 14, 0)
	w.cycle_link(winch, pulley)
	w.cycle_link(pulley, on_floor.call("mech_portcullis", 0, -0.25))
	w.place(_block_keys(Vector3i(3, 0, 4), Vector3i(4, 2, 5)) + _block_keys(Vector3i(-4, 0, 4), Vector3i(-3, 2, 5)), "stone")
	var wire := w.place_decor(MachineCatalog.part_json("logic_tripwire", Vector3(1.5, 0.25, 2.25), -PI / 2, true))
	w.cycle_link(wire, weight)

	# The hourglass and its door.
	w.place(_block_keys(Vector3i(11, 0, 1), Vector3i(13, 1, 2)), "wood")
	w.cycle_link(put.call("hourglass", 12, 2, 1), on_floor.call("mech_door", 4.5, -0.25))

	# The sluice. The wheel in the lower basin works a hammer.
	w.place(_block_keys(Vector3i(15, 0, -3), Vector3i(21, 7, 3)) + _block_keys(Vector3i(21, 0, -3), Vector3i(29, 3, 3)), "stone")
	w.carve(_block_keys(Vector3i(16, 1, -2), Vector3i(20, 7, 2)) + _block_keys(Vector3i(21, 1, -2), Vector3i(28, 3, 2)))
	w.pour_liquid(_block_keys(Vector3i(16, 1, -2), Vector3i(20, 6, 2)), 0)
	var sluice := RotationParts.place("mech_sluice", Vector3(10.5, 0.75, -0.25), X)
	w.place_decor(sluice)
	for z in range(0, 3):
		put.call("shaft", 21, 3, z, Z)
	put.call("crank", 21, 3, 3, Z, {"rpm": 12.0})
	put.call("water_wheel", 25, 3, 0, Z)
	for z: int in [1, 2]:
		put.call("shaft", 25, 3, z, Z)
	var rod: int = put.call("rod", 25, 3, 3, Z)
	w.place(_block_keys(Vector3i(24, 0, 3), Vector3i(25, 3, 4)), "stone")
	w.place(_block_keys(Vector3i(24, 3, 3), Vector3i(25, 5, 4)), "wood")
	w.attach(rod, _block_keys(Vector3i(24, 3, 3), Vector3i(25, 5, 4)))


## The drowned temple of Artheria: Delver's first room, from its landing to its front.
## Same x and z as in the game; the walkway is 1.3 m up, over a flooded floor at 0.
static func _temple(w: BuildWorld) -> void:
	const WALK := 1.3
	const ROCK := 3
	# Solid masses, as corners in half metres. Only their skin is built,
	# on the cliff it is carved from.
	var masses: Array[AABB] = []
	for m: Array in [
		[-32, 0, 13, 32, 5, 28],  # plinth
		[-25, 5, 16, 25, 20, 28], [-18, 20, 18, 18, 29, 27], [-11, 29, 20, 11, 36, 26],  # three tiers
		[-6, 36, 22, 6, 41, 27], [-3, 41, 23, 3, 44, 27],
		[-32, 5, 17, -25, 15, 27], [25, 5, 17, 32, 15, 27],  # wings
		[-35, 0, 18, -32, 11, 27], [32, 0, 18, 35, 11, 27],
	]:
		masses.append(AABB(Vector3(m[0], m[1], m[2]), Vector3(m[3] - m[0], m[4] - m[1], m[5] - m[2])))
	var doorway := AABB(Vector3(-4, 5, 16), Vector3(8, 10, 5))
	var cliff := w.terrain
	for m in masses:
		for x in range(int(m.position.x) + 2, int(m.end.x) - 1):
			for z in range(int(m.position.z) + 2, int(m.end.z) + 4):
				var in_door := absi(x) < 6 and z < int(doorway.end.z) + 2 and m.end.y > doorway.position.y
				var top := (doorway.position.y if in_door else m.end.y) / 2 - 0.04
				var id := cliff.index(x + 80, z + 80)
				cliff.edit(id, maxf(cliff.h[id], top), ROCK, {})
	var full := func(at: Vector3) -> bool:
		return not doorway.has_point(at) and masses.any(func(m: AABB) -> bool: return m.has_point(at))
	var stone := []
	var dark := []
	for m in masses:
		for x in range(int(m.position.x), int(m.end.x)):
			for y in range(int(m.position.y), int(m.end.y)):
				for z in range(int(m.position.z), int(m.end.z)):
					var at := Vector3(x, y, z) + Vector3.ONE / 2
					if not full.call(at):
						continue
					var skin := false
					for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]:
						skin = skin or not full.call(at + side)
					if skin:
						stone.append(NodeKey.cell(x, y, z))
						if doorway.has_point(at + Vector3.FORWARD) and z == int(doorway.end.z):
							dark.append(NodeKey.cell(x, y, z))
	# Stone spans no more than three cells, so hidden iron bars carry the walls over the door.
	var bar := []
	for x in range(-8, 8):
		for yz: Vector2i in [Vector2i(7, 22), Vector2i(10, 22), Vector2i(13, 22), Vector2i(16, 17), Vector2i(16, 18),
				Vector2i(21, 19), Vector2i(25, 19), Vector2i(28, 19), Vector2i(30, 21), Vector2i(34, 21)]:
			bar.append(NodeKey.cell(x, yz.x, yz.y))
	w.place(bar, "iron")
	w.place(stone, "stone")
	w.paint(dark, "#16181a")

	var put := func(id: String, x: float, middle: float, z: float, yaw := 0.0, pitch := 0, roll := 0) -> void:
		w.place_piece(id, "stone", Vector3(x, WALK + middle, z), yaw, pitch, roll)
	# Landing, the broken pier beside the bridge, the walk from the disc, the left bank.
	for x in 7:
		for z in 5:
			put.call("ruinPaving", x * 2 - 6, -0.85, z * 2 - 32)
	for x in 3:
		for z in 3:
			put.call("ruinPavingS", x * 1.5 - 5.8, -0.85, z * 1.5 - 21)
	for x in 4:
		for z in 3:
			put.call("ruinPavingS", x * 1.5 - 2.25, -0.85, z * 1.5 - 0.25)
	for x in 4:
		for z in 5:
			put.call("ruinPaving", x * 2 - 19.5, -0.45, z * 2 - 8)

	for x: float in [-1.5, 1.5]:
		put.call("ruinSteps", x, 0.6, 5)
	for x: float in [-4.1, 4.1]:
		put.call("ruinColumn", x, -0.5, 4.2)

	# Fallen causeway either side, and the gate still standing on the left bank.
	for c: Array in [[-10.5, -13, 1.9], [-10.5, -8.5, 1.9], [10.5, -20, 1.5], [10.5, -15.5, 1.5], [-14, -20, 2.8]]:
		put.call("ruinColumn", c[0], c[2] - 2.4, c[1])
	for c: Array in [[13, -25, 2.4], [-14, -25, 1.2]]:
		put.call("ruinColumnBroken", c[0], c[2] - 1.9, c[1])
	for z: float in [-6.6, -1.4]:
		put.call("ruinColumn", -13.8, 2.8, z)
	var across := PI / 2
	for l: Array in [[-10.5, 2.15, -12.5], [-10.5, 2.15, -8.8], [10.5, 1.75, -19.2],
			[-13.8, 5.45, -5.85], [-13.8, 5.45, -2.15], [-13.8, 5.95, -4.9]]:
		put.call("ruinLintel", l[0], l[1], l[2], across)
	put.call("ruinLintel", 10.8, -0.2, -13.6, across + 0.15, 0, 2)

	# Courses along the top of the plinth and of each tier.
	for x in range(-15, 16, 2):
		if absi(x) > 3:
			put.call("ruinCornice", x, 0.8, 6.75)
	for x in range(-12, 13, 2):
		put.call("ruinCornice", x, 8.805, 8.05)
	for x in range(-8, 9, 2):
		put.call("ruinCornice", x, 13.305, 9.05)
	for x in range(-5, 6, 2):
		put.call("ruinCornice", x, 16.805, 10.05)

	put.call("ruinDoor", 0, 4.8, 7.6)
	for side: int in [-1, 1]:
		for x: float in [4.1, 5.6, 8.4, 11.6]:
			put.call("ruinPilaster", side * x, 4.6, 7.65)
		for at: Array in [[7, 4.6, 7.75], [10, 4.2, 7.75], [3.25, 10.9, 8.75], [6.8, 11.1, 8.75]]:
			put.call("ruinWindow", side * at[0], at[1], at[2])
		for x: float in [1.7, 4.9, 8.4]:
			put.call("ruinPilasterS", side * x, 10.85, 8.7)
	put.call("ruinWindow", 0, 10.9, 8.75)


## The seed house in a hedged garden: every plant, the yard props and a few stations.
static func _garden(w: BuildWorld) -> void:
	_seed(w)
	var put := func(id: String, x: float, z: float, yaw := 0.0, y := 0.0) -> void:
		w.place_decor(BuilderOps.decor_json(id, Vector3(x, y, z), yaw))
	for i in 10:  # the hedge, with an arch before the door
		var x := -9.0 + i * 2
		put.call("hedgeLong", x, -8)
		if absf(x) > 1.5:
			put.call("hedgeLong", x, 11)
		if i < 9:
			for side: float in [-10.25, 10.25]:
				put.call("hedgeLong", side, -6.75 + i * 2, PI / 2)
	for x: float in [-10.25, 10.25]:
		put.call("hedgeCorner", x, -8)
		put.call("hedgeCorner", x, 11)
		put.call("hedge", x, 10.5, PI / 2)
	for x: float in [-1.5, 1.5]:
		put.call("hedge", x, 11)
	put.call("hedgeArch", 0, 11)
	put.call("streetLamp", 1.5, 11.75, PI)
	put.call("signpost", -1.75, 12.25, 0.4)
	for i in 6:  # the path
		for side: float in [-1, 1]:
			put.call("flowers" if i % 2 == 0 else "tallGrass", side, 4.75 + i * 1.1, i * 1.3)
	for x: float in [-2.5, 2.5]:
		put.call("planter", x, 4.35)
	put.call("ivy", 3.5, 3.925 + 0.15, 0, 2.6)
	for i in 4:  # the field
		for j in 3:
			put.call("wheat", -8.5 + i, 6 + j)
	for i in 4:
		put.call("cabbages", -8.5 + i, 9.25)
	put.call("pumpkins", -4, 9.25, 0.6)
	put.call("scarecrow", -7, 5.25, 0.3)
	for d: Array in [
		["flowerBed", 3.5, 6], ["flowerBed", 4.5, 6], ["bushFlower", 6, 5.25], ["bushRound", 3, 8.5], ["bushBerry", 7.25, 8.5],
		["beehive", 8.75, 6.5, -PI / 2], ["beehive", 8.75, 5.25, -PI / 2], ["sapling", 5.25, 9.75], ["bushLarge", -9, 3],
		["oak", 7.5, -4.5], ["cart", 7.5, 1, 0.3], ["hayBale", 9, -1, 0.2], ["hayBale", 9.1, -1.9, 1.4], ["hayStack", 6.25, -1.5],
		["waterTrough", 5.25, 2.75, PI / 2], ["woodpile", 4.4, -2.5, PI / 2], ["basket", 5.4, 0.9], ["sackPile", 9.2, 2.5],
		["grindstone", -6.25, 2.5, PI], ["coalPile", -7.5, -1.5], ["quenchBucket", -5.25, -1.75], ["tanningRack", -8.5, 0.75, PI / 2],
		["carpenterBench", -6.5, -5.5, PI], ["stump", -8.75, -5.5], ["log", -7, -3.5, 0.5], ["mushrooms", -8.5, -4.5],
		["trainingDummy", 2, -6.25], ["archeryTarget", 4.5, -6.75], ["birch", -3, -6.5], ["bushRound", 0.25, -6.5],
		["willow", -13.5, 6], ["reeds", -12, 4.5], ["reeds", -12.5, 7.5, 1.0], ["pine", 12.5, -9], ["pine", 14, -6.5],
		["pine", -12.5, -10], ["deadTree", 13, 8], ["birch", 12.5, 2], ["glowMushrooms", 12.5, 8.5], ["oak", -14, -3],
	]:
		put.call(d[0], d[1], d[2], d[3] if d.size() > 3 else 0.0)


## Every plant, station and prop of tools/gen-kits.mjs in rows, to look them over.
static func _gallery(w: BuildWorld) -> void:
	var z := -9.0
	for group: String in ["Plants", "Stations", "Yard", "Dungeon", "Props", "Loot"]:
		var x := -15.0
		var deep := 0.0
		for id: String in BuilderCatalog.decor:
			var def := BuilderCatalog.decor[id]
			if def.group != group or not def.model.get_slice("/", 0) in ["plants", "stations", "props"]:
				continue
			var wide := maxf(def.fp_w * 0.5, 1.0)
			if x + wide > 15:
				x = -15.0
				z += deep + 1.0
				deep = 0.0
			var at := Vector3(x + wide / 2, 0, z + def.fp_d * 0.25)
			match def.rule:
				"wall":  # on a wall of its own
					var cell := Vector3i(roundi(x * 2), 0, roundi(z * 2))
					w.place(BuilderOps.wall_run_keys(cell.x, cell.z, cell.x + roundi(wide * 2), cell.z, 0, 6, true), "plaster")
					at = Vector3(x + wide / 2, 1.8, z + 0.075)
				"ceiling":
					at.y = 2.4
				"surface":
					w.place_decor(BuilderOps.decor_json("table", Vector3(at.x, 0, z + 0.5), 0))
					at = Vector3(at.x, 0.78, z + 0.5)
			w.place_decor(BuilderOps.decor_json(id, at, 0))
			deep = maxf(deep, maxf(def.fp_d * 0.5, 1.0))
			x += wide + 0.75
		z += deep + 1.5

