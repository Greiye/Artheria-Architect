## Saves and exports, support, placement, meshes, pieces, stations and decor models.
extends RefCounted


static func run(t: TestRun) -> void:
	_files(t)
	_support(t)
	_support_updates(t)
	_exports(t)
	_builder(t)
	_mesh_size(t)
	_rotation(t)
	_stations(t)
	_winding(t)
	_roof_kit(t)
	_tiles(t)
	_walls_down(t)
	_modules_and_pickups(t)
	_models(t)


static func _world(keys: Array, mat: String) -> BuildWorld:
	var w := BuildWorld.new()
	w.place(keys, mat)
	return w


static func _file(world: BuildWorld, name := "Test") -> BuildingExport.BuildingFile:
	var file := BuildingExport.BuildingFile.new()
	file.name = name
	file.world = world
	return file


static func _reloaded(w: BuildWorld) -> BuildWorld:
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	return copy


static func _files(t: TestRun) -> void:
	for name: String in ["parkour-yard", "tavern"]:
		var text := TestRun.fixture(name)
		var original := TestRun.canon(JsonText.parse(text))
		var file := BuildingExport.parse(text)
		t.check(file.error == "" and not file.world.cells.is_empty(), "%s: loads" % name)
		# "stations" and "rooms" are worked out; these older files lack them.
		var out := BuildingExport.to_json(file)
		out.world.erase("stations")
		out.erase("rooms")
		t.check(TestRun.canon(out) == original, "%s: exports what it read" % name)
		out = BuildingExport.to_json(BuildingExport.parse(BuildingExport.export_text(file)))
		out.world.erase("stations")
		out.erase("rooms")
		t.check(TestRun.canon(out) == original, "%s: a second round trip is stable" % name)
		# The games read whole numbers with a strict integer reader.
		t.check(not RegEx.create_from_string("[0-9]\\.0[,\\]}]").search(BuildingExport.export_text(file)),
				"%s: whole numbers are written as such" % name)
	for bad: Array in [["nope", "Not a building file"], ["{}", "Not a building file or a build-world save"],
			["{\"format\":\"iron-sparrow-building\"}", "Building file has no world"],
			["{\"format\":\"build-world\",\"version\":4}", "build-world version 4 is newer than this reader (3)"],
			["{\"format\":\"build-world\",\"version\":3,\"cells\":[[1,2]]}", "This save is damaged"]]:
		t.check(BuildingExport.parse(bad[0]).error == bad[1], "parse: refuses %s" % bad[0])


static func _support(t: TestRun) -> void:
	var w := BuildWorld.new()
	var fell := w.place(TestRun.block(0, 0, 0, 1, 6, 1), "wood")
	t.check(fell.is_empty() and w.cells.size() == 6, "support: a column on the ground stands")
	t.check(w.ratio(NodeKey.cell(0, 0, 0)) == 1, "support: on the ground is full support")
	var high := NodeKey.cell(10, 10, 10)
	t.check(w.place([high], "wood") == [high] and not w.has(high), "collapse: a floating block falls")
	t.check(w.undo() and not w.has(high) and w.cells.size() == 6, "undo: back to before the block")
	t.check(w.redo() and not w.has(high), "redo: it falls again")
	w.carve([NodeKey.cell(0, 0, 0)])
	t.check(w.cells.is_empty(), "collapse: carving the base drops the column")
	t.check(w.undo() and w.cells.size() == 6, "undo: carve and collapse are one step")

	w = _world([NodeKey.wall(0, 0, 0, 0), NodeKey.wall(0, 1, 0, 0), NodeKey.cell(0, 0, 0)], "plaster")
	t.check(w.place_piece("beam", "wood", Vector3(0.5, 0.1, 0.5)) > 0, "pieces: a beam on the ground")
	var copy := _reloaded(w)
	t.check(copy.walls.size() == 2 and copy.cells.size() == 1 and copy.pieces.size() == 1,
			"save: cells, walls and pieces come back")
	t.check(TestRun.canon(w.serialize()) == TestRun.canon(copy.serialize()), "save: the same again")


## Support is brought up to date after each edit; it has to match working it all out.
static func _support_updates(t: TestRun) -> void:
	seed(7)
	var w := BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 8, 1, 8), "stone")
	var same := true
	for i in 300:
		var x := randi_range(-1, 8)
		var y := randi_range(0, 7)
		var z := randi_range(-1, 8)
		var mat: String = Catalog.MATERIAL_ORDER.pick_random()
		match i % 7:
			0, 1: w.place(TestRun.block(x, 0, z, x + 1, y + 1, z + 1), mat)
			2: w.place(BuilderOps.wall_run_keys(x, z, x + 4, z, y, 2, true), mat)
			3: w.carve(TestRun.block(x, y, z, x + 2, y + 2, z + 1))
			4: w.place_piece(["floor", "pole", "beam", "roof45"].pick_random(), mat, Vector3(x, y, z) * 0.5, x)
			5: w.undo() if i % 4 == 1 else w.replace_material(TestRun.block(x, 0, z, x + 1, 8, z + 1), mat)
			6:
				w.brush_terrain([Terrain.BrushOp.RAISE, Terrain.BrushOp.LOWER].pick_random(), x * 0.5, z * 0.5, 2, 1)
				w.end_terrain_stroke()
		var updated := w.support.duplicate()
		w.recompute()
		same = same and updated.size() == w.support.size()
		for k in w.support:
			same = same and absf(updated.get(k, -1.0) - w.support[k]) < 1e-4
	t.check(same and w.mats.size() > 100 and not w.pieces.is_empty(), "support: updates match a full pass")
	while w.undo():
		pass
	while w.can_redo():
		w.redo()
	var counts := PackedInt64Array()
	counts.resize(w.mat_count.size())
	var listed := 0
	for k in w.mats:
		if not NodeKey.is_piece(k):
			counts[w.mats[k]] += 1
	for chunk in w.chunks:
		listed += w.chunks[chunk].size()
	t.check(counts == w.mat_count and listed == w.mats.size(), "world: price counts and chunk lists keep up")


static func _exports(t: TestRun) -> void:
	var file := _file(_world([NodeKey.cell(0, 0, 0)], "stone"), "Test hut")
	file.vines = 2
	file.districts = ["residential"]
	var out := BuildingExport.to_json(file)
	t.check(BuildingExport.problem(file) == "" and out.format == "iron-sparrow-building"
			and out.districts == ["residential"] and out.vines == 2, "export: Iron Sparrow's fields")
	t.check(BuildingExport.file_name("Burgh tenement") == "burgh-tenement.building.json", "export: file name")
	t.check(BuildingExport.problem(_file(BuildWorld.new())) != "", "export: refuses an empty world")
	file.districts = ["nowhere"]
	t.check(BuildingExport.problem(file) != "", "export: refuses an unknown district")
	var bare := BuildingExport.parse(JsonText.stringify(file.world.serialize()))
	t.check(bare.error == "" and bare.world.cells.size() == 1, "parse: a bare save")


static func _builder(t: TestRun) -> void:
	var w := BuildWorld.new()
	var line := BuilderOps.wall_run_keys(0, 0, 6, 0, 0, 6, true)
	t.check(line.size() == 36 and line.all(NodeKey.is_wall), "builder: a 3 x 3 m thin wall is 36 edge walls")
	w.place(line, "plaster")
	t.check(w.walls.size() == 36, "builder: it stands")
	w.place(BuilderOps.room_keys(10, 10, 18, 16, 1, 6, true), "wood")
	t.check(w.cells.size() == 48, "builder: a room's floor")
	t.check(BuilderOps.stamp_keys(BuilderCatalog.stamps["stairsStamp"], Vector3i(30, 0, 30), 1).size() == 40,
			"builder: turned stairs stamp")
	t.check(BuilderOps.cost(w) == 48 * 4 + (28 * 6) * 4 + 36 * 3, "builder: price (%d)" % BuilderOps.cost(w))
	t.check(not BuilderOps.placement_valid(w, [NodeKey.cell(10, 0, 10)]), "ghost: not on a block")
	t.check(BuilderOps.placement_valid(w, [NodeKey.cell(40, 0, 40)]), "ghost: on the ground")
	t.check(not BuilderOps.placement_valid(w, [NodeKey.cell(40, 9, 40)]), "ghost: not in the air")

	var id := w.place_decor(BuilderOps.decor_json("table", Vector3(7, 0.5, 6.5), 0))
	t.check(w.decor.size() == 1 and id > 0, "decor: placed")
	t.check(w.undo() and w.decor.is_empty(), "decor: undo")
	t.check(w.redo() and w.decor.size() == 1, "decor: redo")
	t.check(w.remove_decor(id) and w.decor.is_empty(), "decor: removed")
	var wall := NodeKey.wall(0, 0, 0, 0)
	w.paint([wall], "#ff0000")
	t.check(w.walls[wall].paint0 == "#ff0000", "paint: applied")
	w.undo()
	t.check(w.walls[wall].paint0 == null, "paint: undo")


static func _mesh_size(t: TestRun) -> void:
	for name: String in ["parkour-yard", "tavern"]:
		var w := BuildingExport.parse(TestRun.fixture(name)).world
		var found: Array[MeshData] = []
		var worst := 0.0
		var total := 0.0
		for chunk in w.chunks:
			var ms := TestRun.time(func() -> void: found.append(MeshBuilder.build_chunk(w, chunk)))
			worst = maxf(worst, ms)
			total += ms
		var tris := TestRun.triangles(found)
		print("PERF %s: chunks=%d tris=%d build %.1f ms, worst chunk %.1f ms" % [name, found.size(), tris, total, worst])
		t.check(found.size() <= 8, "mesh: %s in 8 chunks or fewer" % name)
		t.check(tris > 0 and tris < 10000, "mesh: %s triangles (%d)" % [name, tris])
		var down := TestRun.triangles(TestRun.meshes(w, 1.5))
		t.check(down < tris, "mesh: %s has less with the walls down" % name)
		t.check(found[0].colors.size() == found[0].vertices.size() and found[0].uvs.size() == found[0].vertices.size(),
				"mesh: %s has a colour and tile per vertex" % name)


static func _rotation(t: TestRun) -> void:
	var w := _world([NodeKey.cell(0, 0, 0), NodeKey.cell(1, 0, 0)], "stone")
	t.check(w.place_piece("roof30", "thatch", Vector3(0.5, 1.2, 0.5), PI / 4, 4, -2) > 0, "rotation: tilted roof placed")
	var copy := _reloaded(w)
	var p: BuildWorld.PieceNode = copy.pieces.values()[0]
	t.check(p.pitch_steps == 4 and p.roll_steps == -2 and absf(p.yaw - PI / 4) < 1e-4, "rotation: saved")
	t.check(TestRun.canon(w.serialize()) == TestRun.canon(copy.serialize()), "rotation: save is stable")

	copy.load_save({"mats": ["wood", "core", "stone", "brick", "plaster", "thatch"],
			"pieces": [[1, "roof26", 5, 0, 2, 0, 0], [2, "beam", 0, 0, 0.1, 3, 0]]})
	t.check(copy.pieces.size() == 2 and copy.pieces[1].def_id == "roof30" and copy.pieces[1].pitch_steps == 0,
			"rotation: older rows load level, roof26 as roof30")
	var roof := Catalog.pieces["roof30"]
	t.check(absf(roof.pitch + PI / 6) < 1e-6 and absf(sin(-roof.pitch) * roof.size.z - 2 * tan(PI / 6)) < 1e-6,
			"rotation: roof30 rises 2 tan 30 over 2 m")

	var size := func(def_id: String, pitch: int, roll: int) -> Vector3:
		return BuildWorld.PieceNode.new(def_id, "wood", Vector3.ZERO, 0, pitch, roll).box.size
	var a := PI / 12
	var b: Vector3 = size.call("beam", 0, 1)
	t.check(absf(b.x - (2 * cos(a) + 0.2 * sin(a))) < 1e-5 and absf(b.y - (2 * sin(a) + 0.2 * cos(a))) < 1e-5,
			"rotation: box of a beam rolled 15 degrees")
	b = size.call("wall", 3, 0)
	t.check(absf(b.y - 2.2 * cos(PI / 4)) < 1e-5 and absf(b.z - 2.2 * cos(PI / 4)) < 1e-5,
			"rotation: box of a wall pitched 45 degrees")
	b = size.call("wall", 6, 0)
	t.check(b.is_equal_approx(Vector3(2, 0.2, 2)), "rotation: a wall pitched 90 degrees lies flat")
	b = size.call("beam", 12, 0)
	t.check(b.is_equal_approx(size.call("beam", 0, 0)), "rotation: half a turn keeps the size")

	w = BuildWorld.new()
	w.place_piece("climbPole", "iron", Vector3(0, 1.5, 0))
	w.place_piece("pipe", "iron", Vector3(2, 2, 0), 0, 0, 6)  # a pipe runs along x: roll 90 stands it up
	w.place_piece("beam", "wood", Vector3(0, 0.1, 4))
	var rows := {}
	for row: Array in w.serialize().pieces:
		rows[row[1]] = row
	t.check(rows.climbPole.size() == 10 and rows.climbPole[9].tags == ["climbable"] and rows.climbPole[9].grip == 0.04,
			"tags: a climbing pole and its grip")
	t.check(rows.pipe[8] == 6 and rows.pipe[9].tags == ["climbable"], "tags: a standing pipe")
	t.check(rows.beam.size() == 7, "tags: a plain piece stays 7 fields")
	t.check("climbable" in BuildingExport.export_text(_file(w)), "tags: in the export")


static func _stations(t: TestRun) -> void:
	var w := _world([NodeKey.cell(0, 0, 0)], "wood")
	w.place_decor(BuilderOps.decor_json("bed", Vector3(2, 0.5, -1), 0))
	w.place_decor(BuilderOps.decor_json("stove", Vector3(-3, 0.5, 0), PI / 2))
	w.place_decor(BuilderOps.decor_json("table", Vector3(0, 0.5, 1), 0))
	w.place_decor(BuilderOps.decor_json("storageShelf", Vector3(3, 0.5, 2), PI))
	w.place_decor(BuilderOps.decor_json("chair", Vector3(0, 0.5, 2), 0))  # no station
	var found := Stations.derive(w)
	var by_tag := {}
	for s in found:
		by_tag[s.tag] = s
	t.check(found.size() == 4 and by_tag.has_all(["sleep", "cook", "eat", "storage"]), "stations: from the decor")
	var ok := true
	for turn: Array in [[0.0, Vector3(0, 0, 1)], [PI / 2, Vector3(1, 0, 0)], [PI, Vector3(0, 0, -1)],
			[3 * PI / 2, Vector3(-1, 0, 0)]]:
		ok = ok and Stations.approach_point(Vector3.ZERO, turn[0], 1).is_equal_approx(turn[1])
	t.check(ok, "stations: approach at four yaws")
	var stove: Stations.Station = by_tag.cook
	t.check(stove.is_open(0) and stove.is_open(6) and not stove.is_open(3) and not stove.is_open(8),
			"stations: the stove's hours")
	t.check(by_tag.sleep.is_open(8) and not by_tag.sleep.is_open(0), "stations: beds are for the night")
	t.check(Stations.nearest_open(found, "cook", 0, Vector3.ZERO) == stove
			and Stations.nearest_open(found, "cook", 3, Vector3.ZERO) == null
			and Stations.nearest_open(found, "sleep", 0, Vector3.ZERO) == null, "stations: nearest open one")
	t.check(Stations.missing_tags(found).is_empty(), "stations: a home with all four")
	var empty := BuildWorld.new()
	empty.place_decor(BuilderOps.decor_json("bed", Vector3.ZERO, 0))
	t.check(Stations.missing_tags(Stations.derive(empty)) == ["cook", "eat", "storage"], "stations: what a home lacks")
	t.check([0, 1, 3, 7, 8, 15, 16].map(func(s: int) -> String: return Stations.pawn_tag(s))
			== ["cook", "eat", "storage", "eat", "sleep", "sleep", "cook"], "stations: the pawn's day")
	var save := w.serialize()
	t.check(save.stations.size() == 4 and save.stations[0].has_all(["tag", "approach", "open"]), "stations: saved")
	t.check(TestRun.canon(save) == TestRun.canon(_reloaded(w).serialize()), "stations: stable")
	t.check("\"stations\"" in BuildingExport.export_text(_file(w)), "stations: in the export")

	w = BuildWorld.new()
	w.place_decor(BuilderOps.decor_json("storageShelf", Vector3.ZERO, 0))
	t.check(Stations.pawn_tag(3, Stations.derive(w)) == "storage", "work: without a forge the pawn tidies")
	w.place_decor(BuilderOps.decor_json("forge", Vector3(4, 0, 0), 0))
	w.place_decor(BuilderOps.decor_json("doctorTable", Vector3(-4, 0, 0), 0))
	found = Stations.derive(w)
	t.check([2, 3, 4, 9].map(func(s: int) -> String: return Stations.pawn_tag(s, found))
			== ["storage", "blacksmith", "doctor", "sleep"], "work: forge and doctor's cot at mid-day")
	w.place_decor(BuilderOps.decor_json("loom", Vector3(0, 0, 4), 0))
	w.place_decor(BuilderOps.decor_json("bakeOven", Vector3(0, 0, -4), 0))
	found = Stations.derive(w)
	t.check([2, 3, 4, 5, 6].map(func(s: int) -> String: return Stations.pawn_tag(s, found))
			== ["weave", "blacksmith", "doctor", "bake", "cook"], "work: crafts fill the free hours of mid-day")
	for id: String in BuilderCatalog.decor:
		var def := BuilderCatalog.decor[id]
		if def.theme == "Stations" and not def.station in ["blacksmith", "doctor"]:
			t.check(def.station in Stations.CRAFT_TAGS and def.rule == "floor", "work: the pawn knows the trade of %s" % id)
	t.check(BuilderCatalog.decor.values().all(func(def: BuilderCatalog.DecorDef) -> bool: return def.group in BuilderUi.GROUPS.Furnish),
			"furnish: everything is in a group of the palette")
	t.check(BuilderCatalog.fit("barrel", "barrel") > BuilderCatalog.fit("tavernBarrelStack", "Barrel")
			and BuilderCatalog.fit("propKeg", "dungeon") > BuilderCatalog.fit("cage", "dungeon")
			and BuilderCatalog.fit("cage", "dungeon") > 0 and BuilderCatalog.fit("torch", "wall fire") > 0
			and BuilderCatalog.fit("cage", "dungeon oak") == 0, "furnish: the search takes sets and kinds, names first")
	for id: String in ["tallGrass", "flowers", "wheat", "ritualCircle"]:
		t.check(DecorShape.solid_boxes(BuilderOps.decor_json(id, Vector3.ZERO, 0)).is_empty(), "plants: %s can be walked through" % id)
	t.check(DecorShape.solid_boxes(BuilderOps.decor_json("oak", Vector3.ZERO, 0))[0].size.x < 1, "plants: only a tree's trunk is solid")
	w.place([NodeKey.cell(0, 0, 0)], "stone")
	var text := BuildingExport.export_text(_file(w))
	t.check("\"tag\":\"blacksmith\"" in text and "\"tag\":\"doctor\"" in text, "work: both in the export")


static func _winding(t: TestRun) -> void:
	var cell := TestRun.meshes(_world([NodeKey.cell(0, 0, 0)], "stone"))
	t.check(cell[0].triangles() == 12 and TestRun.faces_out(cell[0]), "winding: a block")
	t.check(absf(TestRun.volume(cell[0]) - 0.125) < 1e-6, "winding: a block is a closed solid")
	t.check(TestRun.faces_out(TestRun.meshes(_world([NodeKey.wall(0, 0, 0, 0)], "plaster"))[0]), "winding: an edge wall")
	var w := BuildWorld.new()
	w.place_piece("roof45", "thatch", Vector3(0, 1, 0), 0.4, 1, 1)
	t.check(TestRun.faces_out(TestRun.meshes(w)[0]), "winding: a turned piece")
	w = BuildWorld.new()
	w.decor = [{"id": 1, "type": "unknown", "bounds": {"minx": 0, "maxx": 1, "minz": 0, "maxz": 1, "top": 1}}]
	t.check(TestRun.faces_out(TestRun.meshes(w)[0]), "winding: decor without a model")
	# Large flat solids: joined faces must still close up.
	w = _world(TestRun.block(0, 0, 0, 5, 3, 4) + TestRun.block(1, 3, 1, 2, 5, 3), "stone")
	var m := TestRun.meshes(w)[0]
	t.check(TestRun.faces_out(m) and absf(TestRun.volume(m) - 64 * 0.125) < 1e-4, "winding: a stepped solid closes up")


static func _roof_kit(t: TestRun) -> void:
	t.check(absf(Catalog.pieces["gable30"].size.y - 2 * tan(PI / 6)) < 1e-6 and Catalog.pieces["gable45"].size.y == 2
			and Catalog.pieces["gable45Wide"].size.y == 4 and Catalog.pieces["gable30Block"].size.z == 0.5,
			"gable: rise is half the span times the slope")
	for id: String in ["gable30", "gable45Wide", "ridge30", "ridge45", "hip30", "hip45", "valley30", "valley45",
			"eave30", "eave45", "doorFrame", "windowFrame"]:
		var w := _world(BuilderOps.room_keys(-8, -8, 8, 8, 0, 1, false), "stone")
		var rest := -BuildWorld.PieceNode.new(id, "thatch", Vector3.ZERO, 0.3).box.position.y
		var placed := w.place_piece(id, "thatch", Vector3(0, rest, 0), 0.3)
		t.check(placed > 0 and TestRun.meshes(w).all(TestRun.faces_out), "roof kit: %s" % id)
	var w := _world(BuilderOps.room_keys(-8, -8, 8, 8, 1, 6, true), "plaster")
	var gable := w.place_piece("gable45Wide", "plaster", Vector3(4, 5.5, 0), PI / 2)
	t.check(gable > 0 and absf(TestRun.heights(TestRun.meshes(w)).y - 7.5) < 0.01, "gable: peak at wall top plus rise")
	var row: Array = w.serialize().pieces[0]
	t.check(row.size() == 10 and row[9].shape == "gable" and row[9].tags == ["gable"], "gable: shape and tags saved")
	t.check(TestRun.canon(w.serialize()) == TestRun.canon(_reloaded(w).serialize()), "gable: stable")
	t.check("gable45Wide" in BuildingExport.export_text(_file(w)), "gable: in the export")


## uv.x is the atlas tile and uv.y its brightness: a wrong pair samples another texture.
static func _tiles(t: TestRun) -> void:
	var all_on := func(w: BuildWorld, tile: int) -> bool:
		return TestRun.meshes(w).all(func(m: MeshData) -> bool:
			return Array(m.uvs).all(func(uv: Vector2) -> bool:
				return uv.is_equal_approx(Vector2(tile, BuilderCatalog.TILE_LUM[tile]))))
	var plaster := BuilderCatalog.tile_index("plaster")
	t.check(all_on.call(_world([NodeKey.cell(0, 0, 0)], "plaster"), plaster), "texture: block")
	t.check(all_on.call(_world([NodeKey.wall(0, 0, 0, 0)], "plaster"), plaster), "texture: edge wall")
	for e: Array in [["roof45", "thatch", "thatch"], ["gable45Wide", "plaster", "plaster"],
			["ridge45", "thatch", "thatch"], ["hip45", "thatch", "thatch"], ["valley45", "thatch", "thatch"],
			["eave45", "wood", "wood_planks"], ["doorFrame", "wood", "wood_planks"],
			["windowFrame", "wood", "wood_planks"]]:
		var w := BuildWorld.new()
		var rest := -BuildWorld.PieceNode.new(e[0], e[1], Vector3.ZERO, 0.3).box.position.y
		w.place_piece(e[0], e[1], Vector3(0, rest, 0), 0.3)
		t.check(w.pieces.size() == 1 and all_on.call(w, BuilderCatalog.tile_index(e[2])), "texture: %s" % e[0])


## The shader slices at the cut, so whatever straddles it must still be there, and
## what lies wholly above must not.
static func _walls_down(t: TestRun) -> void:
	var w := _world(BuilderOps.room_keys(-8, -8, 8, 8, 1, 6, true), "plaster")
	w.place_piece("doorFrame", "wood", Vector3(0, 1, 4))  # 0 to 2 m
	w.place_piece("roof45", "thatch", Vector3(0, 4.5, 0))
	var down := TestRun.heights(TestRun.meshes(w, 1.6))
	t.check(down.x < 1.6 and down.y > 1.6 and down.y < 3, "walls down: what straddles the cut stays, the roof goes")
	t.check(TestRun.heights(TestRun.meshes(w)).y > down.y, "walls up: all of it")


static func _modules_and_pickups(t: TestRun) -> void:
	var landing: BuilderCatalog.StampDef = BuilderCatalog.stamps["moduleLanding"]
	var w := _world(BuilderOps.stamp_keys(landing, Vector3i.ZERO, 0)
			+ BuilderOps.stamp_keys(landing, Vector3i(4, 0, 0), 0), "iron")
	t.check(w.cells.size() == 32 and TestRun.triangles(TestRun.meshes(w)) == 12, "modules: two landings are one box")
	var tile: BuilderCatalog.StampDef = BuilderCatalog.stamps["moduleTile"]
	var deck: BuilderCatalog.StampDef = BuilderCatalog.stamps["moduleDeck"]
	t.check(BuilderOps.stamp_keys(BuilderCatalog.stamps["moduleCorner"], Vector3i.ZERO, 0).size() == 12
			and tile.size.x == tile.size.z and deck.size.x == deck.size.z, "modules: square on the grid")

	w = _world([NodeKey.cell(0, 0, 0)], "stone")
	var mug := BuilderOps.decor_json("mug", Vector3(1, 0.5, 0), 0)
	t.check(mug.pickupable == true, "pickups: marked")
	var id := w.place_decor(mug)
	w.place_decor(BuilderOps.decor_json("table", Vector3(0, 0.5, 0), 0))
	w.place_decor(BuilderOps.decor_json("candle", Vector3(10, 0.5, 0), 0))
	var at := Vector3(0, 0.5, 0)
	var near: Variant = BuilderOps.nearest_pickup(w.decor, at, 2)
	t.check(near != null and near.type == "mug" and near.id == id
			and BuilderOps.nearest_pickup(w.decor, at, 0.5) == null, "pickups: the nearest in reach, never furniture")
	t.check(_reloaded(w).decor[0].pickupable == true, "pickups: saved")
	var before := w.serialize()
	w.remove_decor(id)
	w.place_decor(BuilderOps.decor_json("mug", Vector3(2, 0.5, 0), 0))
	t.check(BuilderOps.nearest_pickup(w.decor, Vector3(2, 0.5, 0), 0.5) != null, "pickups: dropped elsewhere")
	w.load_save(before)
	t.check(BuilderOps.nearest_pickup(w.decor, Vector3(1, 0.5, 0), 0.5) != null
			and BuilderOps.nearest_pickup(w.decor, Vector3(2, 0.5, 0), 0.5) == null, "pickups: leaving play puts them back")
	t.check("\"pickupable\":true" in BuildingExport.export_text(_file(w)), "pickups: in the export")


static func _glb_files(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_glb_files(dir.path_join(sub)))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".glb"):
			found.append(dir.path_join(file))
	return found


static func _models(t: TestRun) -> void:
	# The size table is generated from the models; read them again so it can't go stale.
	var stale := []
	var files := _glb_files("res://assets/props")
	for path in files:
		var bytes := FileAccess.get_file_as_bytes(path)
		var g: Dictionary = JsonText.parse(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8())
		var top := -INF
		var tris := 0
		for node: Dictionary in g.nodes:
			if not node.has("mesh"):
				continue
			var lift: float = node.get("translation", [0, 0, 0])[1]
			for prim: Dictionary in g.meshes[node.mesh].primitives:
				top = maxf(top, lift + g.accessors[prim.attributes.POSITION].max[1])
				tris += int(g.accessors[prim.indices].count) / 3
		var key := path.trim_prefix("res://assets/props/").trim_suffix(".glb")
		var row: Array = PropModels.ALL.get(key, [Vector3.ZERO, Vector3.ZERO, 0])
		if row[2] != tris or absf(row[1].y - top) > 0.002:
			stale.append(key)
	t.check(files.size() == PropModels.ALL.size() and stale.is_empty(), "models: size table is current %s" % [stale])
	var missing := []
	var spills := []
	for id in BuilderCatalog.decor:
		var def := BuilderCatalog.decor[id]
		if not PropModels.ALL.has(def.model):
			missing.append(id)
		elif def.model.begins_with("furniture/") and def.rule == "floor":
			var box := DecorShape.extent(def)
			if maxf(-box.position.x, box.end.x) > def.fp_w * 0.25 + 0.01 \
					or maxf(-box.position.z, box.end.z) > def.fp_d * 0.25 + 0.02:
				spills.append(id)
	t.check(missing.is_empty(), "models: every decor has one %s" % [missing])
	t.check(spills.is_empty(), "models: house pieces stay inside their footprint %s" % [spills])

	var box := DecorShape.bounds({"type": "bed", "pos": {"x": 1, "y": 0.5, "z": 2}, "yaw": PI / 2})
	t.check(box.size.x > 1.9 and box.size.z < 1.1 and absf(box.position.y - 0.5) < 1e-6, "models: bounds turn")
	box = DecorShape.bounds({"id": 1, "type": "torch", "pos": {"x": 0, "y": 2, "z": 0}, "yaw": 0, "bounds": null})
	t.check(box.end.z > 0.2 and box.position.y < 2, "models: web decor without bounds has a size")
	t.check(["rug", "mug", "bed", "tavernStairs"].map(func(id: String) -> int:
			return DecorShape.solid_boxes({"type": id}).size()) == [0, 0, 1, 6],
			"models: rugs and pickups aren't solid, stairs are six treads")

	var w := _world(BuilderOps.room_keys(-4, -4, 4, 4, 0, 5, true), "wood")
	t.check(BuilderOps.ceiling_above(w, Vector3(0, 0.5, 0)) == INF, "ceiling: none under open sky")
	w.place_piece("floor", "wood", Vector3(0, 2.6, 1))
	t.check(absf(BuilderOps.ceiling_above(w, Vector3(0, 0.5, 1)) - 2.5) < 1e-5
			and BuilderOps.ceiling_above(w, Vector3(0, 0.5, -1)) == INF, "ceiling: under a floor piece, only where it is")
	var stairs := BuildWorld.PieceNode.new("stairs", "wood", Vector3(0, 1.5, -1))
	var part: PieceShape.Part = PieceShape.parts("stairs")[0]
	var span := PieceShape.column(stairs.at, part, 0, -1)
	t.check(absf((span.x + span.y) / 2 - 1.5) < 1e-5 and absf(span.y - span.x - 0.2 * sqrt(2)) < 1e-5
			and PieceShape.column(stairs.at, part, 3, 0) == PieceShape.MISS, "pieces: a vertical line through a slope")
