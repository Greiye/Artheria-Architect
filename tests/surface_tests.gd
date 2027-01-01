## Textures of machine parts and furniture: that nothing is left plain by accident.
extends RefCounted

const Tile := Surfaces.Tile


static func run(t: TestRun) -> void:
	t.check(Surfaces.SHEET.get_layers() == Tile.size(), "surfaces: the sheet has a layer per tile")
	t.check(preload("res://assets/textures/painted.webp").get_layers() == 11, "surfaces: a painted layer for each look, and grass")
	_meshes(t)
	_parts(t)
	_models(t)


## The tiles of a mesh, from its vertex colours.
static func _tiles(mesh: Mesh) -> Array:
	var found := {}
	for c: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		found[roundi(c.a * 255) / 2] = true
	return found.keys()


static func _meshes(t: TestRun) -> void:
	var a := Surfaces.block(Vector3(0.2, 1, 0.1), MachineWorks.WOOD, Tile.WOOD)
	t.check(a == Surfaces.block(Vector3(0.2, 1, 0.1), MachineWorks.WOOD, Tile.WOOD), "surfaces: equal blocks share a mesh")
	t.check(_tiles(a) == [Tile.WOOD], "surfaces: a block carries its tile")
	var arrays := a.surface_get_arrays(0)
	var along := true
	for i: int in arrays[Mesh.ARRAY_VERTEX].size():
		if absf(arrays[Mesh.ARRAY_NORMAL][i].y) < 0.5:
			along = along and is_equal_approx(arrays[Mesh.ARRAY_TEX_UV][i].y, arrays[Mesh.ARRAY_VERTEX][i].y + arrays[Mesh.ARRAY_TEX_UV][0].y - arrays[Mesh.ARRAY_VERTEX][0].y)
	t.check(along, "surfaces: the grain runs along the longest side")
	var face := Surfaces.block(Vector3(0.2, 0.2, 0.02), Color.WHITE, Tile.XOR).surface_get_arrays(0)
	for i: int in face[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = face[Mesh.ARRAY_VERTEX][i]
		if face[Mesh.ARRAY_NORMAL][i].z > 0.5 and p.x < 0 and p.y > 0:
			t.check(face[Mesh.ARRAY_TEX_UV][i].is_equal_approx(Vector2.ZERO), "surfaces: a symbol stands upright on its face")
	var turning := 0
	var cog := RotationView.mesh_of("gearbox").surface_get_arrays(0)
	for c: Color in cog[Mesh.ARRAY_COLOR]:
		turning += roundi(c.a * 255) % 2
	t.check(turning == 0, "surfaces: a housing doesn't turn")


static func _parts(t: TestRun) -> void:
	var plain := []
	for piece in ["shaft", "cog", "pulley", "gearshift", "gearbox", "sensor", "crank", "treadwheel", "windmill", "millstone",
			"saw", "blade", "crusher", "ram", "dynamo", "winch", "jack", "boulder", "worker_crank", "crane", "crane_axle", "pump", "pump_spout", "conveyor",
			"sawmill", "press", "mixer"]:
		var tiles := _tiles(RotationView.mesh_of(piece))
		if Tile.GRIT in tiles or Tile.FLAT in tiles:
			plain.append(piece)
	t.check(plain.is_empty(), "surfaces: every rotating piece is textured %s" % [plain])
	var symbols := {}
	for kind in [MachineCatalog.Kind.AND, MachineCatalog.Kind.OR, MachineCatalog.Kind.XOR, MachineCatalog.Kind.NOT,
			MachineCatalog.Kind.LATCH, MachineCatalog.Kind.TOGGLE, MachineCatalog.Kind.DELAY, MachineCatalog.Kind.PULSE,
			MachineCatalog.Kind.NIGHT_SENSOR]:
		symbols[MachineWorks.PLATES[kind][1]] = true
	t.check(symbols.size() == 9, "surfaces: every gate has a symbol of its own")


static func _models(t: TestRun) -> void:
	var plain := []
	for id in BuilderCatalog.decor:
		if BuilderCatalog.decor[id].theme in ["Dungeon", "Town"]:
			continue  # coloured by its palette, tiled in the shader
		var textured := false
		for part: PropRenderer.Part in PropRenderer.parts_of(id):
			for tile: int in _tiles(part.mesh):
				textured = textured or tile != Tile.FLAT and tile < Tile.AND
		if not textured:
			plain.append(id)
	t.check(plain.is_empty(), "surfaces: every model wears tiles %s" % [plain])
