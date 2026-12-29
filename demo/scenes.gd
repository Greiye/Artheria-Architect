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
	"gatehouse": {target = Vector3(0.5, 2, 0), dist = 13.0, yaw = 0.35, pitch = 0.3},
}


static func make(name: String) -> BuildingExport.BuildingFile:
	if FIXTURES.has(name):
		return BuildingExport.parse(FileAccess.get_file_as_string(FIXTURES[name]))
	var makers := {
		"roofkit": ["Roof kit", _roof_kit], "rotation": ["Rotation demo", _rotation],
		"features": ["Features", _features], "gatehouse": ["Gatehouse", _gatehouse],
		"mill": ["Mill", _mill],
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
