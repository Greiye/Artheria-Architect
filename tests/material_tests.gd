## The four later materials: slate, clay tile, copper and glass. That they have a look,
## that files without them stay as they were, and that glass is see-through and cheap.
extends RefCounted


static func run(t: TestRun) -> void:
	for mat: String in Catalog.MATERIAL_ORDER:
		t.check(BuilderCatalog.LOOK_TILE.has(Catalog.materials[mat].look), "materials: %s has a tile" % mat)
	t.check(Catalog.materials.size() == Catalog.MATERIAL_ORDER.size(), "materials: every one has its place in saves")
	var layers := RegEx.create_from_string("LAYER\\[(\\d+)\\]").search(
			FileAccess.get_file_as_string("res://demo/shaders/painted.gdshaderinc"))
	t.check(BuilderCatalog.TILES.size() == BuilderCatalog.TILE_LUM.size()
			and int(layers.get_string(1)) == BuilderCatalog.TILES.size(), "materials: a painted layer for every tile")
	var colors := {}
	for mat: String in Catalog.MATERIAL_ORDER:
		colors[Catalog.materials[mat].color] = true
	t.check(colors.size() == Catalog.MATERIAL_ORDER.size(), "materials: no two share a colour, which paint tells them by")

	# Files
	var w := BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 2, 1, 1), "stone")
	t.check(w.serialize().mats.size() == Catalog.SHARED_MATERIALS, "files: without the later materials, the eight names as before")
	w.place(TestRun.block(2, 0, 0, 3, 1, 1), "copper")
	w.place([NodeKey.wall(0, 0, 0, 0)], "glass")
	var saved := w.serialize()
	t.check(saved.mats == Array(Catalog.MATERIAL_ORDER), "files: with them, their names too")
	var again := BuildWorld.new()
	again.load_save(JsonText.parse(JsonText.stringify(saved)))
	t.check(again.cells[NodeKey.cell(2, 0, 0)].mat == "copper" and again.walls[NodeKey.wall(0, 0, 0, 0)].mat == "glass"
			and JsonText.stringify(again.serialize()) == JsonText.stringify(saved), "files: they come back")

	# Strength
	w = BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 1, 4, 1), "stone")
	t.check(w.place(TestRun.block(1, 3, 0, 17, 4, 1), "copper").is_empty(), "strength: copper reaches 8 m out from a stone wall")
	t.check(w.place(TestRun.block(0, 3, 1, 1, 4, 5), "glass").size() > 0, "strength: glass does not reach 2 m sideways")
	t.check(w.place(TestRun.block(5, 0, 5, 6, 16, 6), "glass").is_empty(), "strength: glass stands 8 m tall")

	# Glass is drawn apart, hides nothing, and is solid
	var one := func(world: BuildWorld) -> MeshData:
		return MeshBuilder.build_chunk(world, world.chunks.keys()[0])
	w = BuildWorld.new()
	w.place([NodeKey.cell(0, 0, 0)], "stone")
	var plain: MeshData = one.call(w)
	t.check(plain.glass == null and plain.to_mesh().get_surface_count() == 1, "glass: a building without it is one surface, as before")
	w.place([NodeKey.cell(1, 0, 0)], "glass")
	var both: MeshData = one.call(w)
	t.check(both.indices.size() / 3 == 12 and both.glass.triangles() == 10,
			"glass: the stone behind it is drawn, its own face against the stone is not (%d, %d)" % [both.indices.size() / 3, both.glass.triangles()])
	t.check(TestRun.faces_out(both.glass), "glass: faces wind outward")
	var mesh := both.to_mesh()
	t.check(mesh.get_surface_count() == 2 and mesh.surface_get_name(1) == "glass", "glass: a surface of its own, by name")
	t.check(both.solid_faces().size() == 22 * 3 and both.triangles() == 22, "glass: solid, and counted")
	w.place([NodeKey.cell(2, 0, 0)], "glass")
	t.check((one.call(w) as MeshData).glass.triangles() == 10, "glass: two blocks of it join into one")
	w = BuildWorld.new()
	w.place([NodeKey.wall(0, 0, 0, 0)], "glass")
	w.place_piece("floor", "glass", Vector3(3, 0.1, 3))
	w.paint([NodeKey.wall(0, 0, 0, 0)], "#b8322a")
	var thin: MeshData = one.call(w)
	t.check(thin.indices.is_empty() and thin.glass.triangles() == 24 and not thin.is_empty()
			and thin.to_mesh().surface_get_name(0) == "glass", "glass: walls and pieces, painted too")

	var file := Scenes.make("glasshouse")
	var glazed := 0
	for chunk in file.world.chunks:
		glazed += MeshBuilder.build_chunk(file.world, chunk).glass.triangles()
	t.check(file.world.pieces.size() == 71 and glazed > 0, "glasshouse: every piece holds (%d)" % file.world.pieces.size())

	# Marmor props made since the rule are a few plain boxes, like Valheim's pieces.
	for id: String in ["hourglass", "copperStill"]:
		var model: String = BuilderCatalog.decor[id].model
		var triangles: int = PropModels.ALL[model][2]
		t.check(triangles <= 240 and triangles % 12 == 0, "props: %s is at most 20 boxes (%d triangles)" % [id, triangles])
