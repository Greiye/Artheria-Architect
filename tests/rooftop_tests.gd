## Dormers, chimneys and spires: they fit their slope, stand on a roof and go with it.
extends RefCounted


static func run(t: TestRun) -> void:
	_dormers(t)
	_stands(t)
	_spires(t)
	_shapes(t)
	_saves(t)


## A house with a gable roof along x.
static func _house(pitch := 45.0) -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(-8, -8, 8, 8, 0, 6, false), "stone")
	var r := RoofDef.make(false, Rect2(-4, -4, 8, 8), 3, pitch, "x")
	w.place_roof(r)
	return w


static func _on(w: BuildWorld, x: float, z: float, pitch: float) -> Array:
	var up := Vector3(0, cos(deg_to_rad(pitch)), sin(deg_to_rad(pitch)) * signf(z))
	return [Vector3(x, w.roof_defs()[0].top_at(x, z), z), up]


static func _add(w: BuildWorld, p: SupportGraph.PieceNode) -> int:
	return w.place_piece(p.def_id, p.mat, p.pos, p.yaw, 0, 0, p.size)


static func _dormers(t: TestRun) -> void:
	for pitch in Rooftops.PITCHES:
		for z: float in [3, -3]:
			var w := _house(pitch)
			var on := _on(w, 1, z, pitch)
			var p := Rooftops.dormer("slate", on[0], on[1])
			t.check(p.def_id == "dormer%d" % pitch and (p.at.basis.z - Vector3(0, 0, signf(z))).length() < 1e-6, "dormer: takes the pitch of the slope and looks down it, %d" % pitch)
			t.check(_add(w, p) > 0, "dormer %d: the roof carries it" % pitch)
			# Its solid part starts at the roof's surface all the way back.
			var part: PieceShape.Part = PieceShape.of(p)[0]
			var worst := 0.0
			for back: float in [0.1, 0.4, 0.7]:
				var at := z - signf(z) * back
				worst = maxf(worst, absf(PieceShape.column(p.at, part, 1.2, at).x - w.roof_defs()[0].top_at(1.2, at)))
			t.check(worst < 0.06, "dormer %d: follows the slope (%.2f)" % [pitch, worst])
	var hip := RoofDef.make(true, Rect2(-4, -3, 8, 6), 3, 30)
	for out: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var at := out * Vector3(3.5, 0, 2.5)
		at.y = hip.top_at(at.x, at.z)
		var n := hip.normal_at(at)
		t.check(Rooftops.pitch_of(n) == 30 and n.dot(out) > 0.4 and hip.normal_at(at + Vector3.UP) == Vector3.UP, "dormer: any side of a hip roof")
	var low := _house()
	for z: float in [3.5, 1]:
		var on := _on(low, 0, z, 45)
		t.check((Rooftops.problem(Rooftops.dormer("slate", on[0], on[1]), low.roof_defs()) == "") == (z > 2), "dormer: needs roof above it (%.1f)" % z)
	t.check(Rooftops.pitch_of(Vector3.UP) == 0 and Rooftops.pitch_of(Vector3.RIGHT) == 0, "dormer: not on a flat roof or a wall")


static func _stands(t: TestRun) -> void:
	var w := _house()
	var on := _on(w, 1, 2, 45)
	var dormer := _add(w, Rooftops.dormer("tile", on[0], on[1]))
	var chimney := w.place_piece("chimney", "brick", Vector3(-2, w.roof_defs()[0].top_at(-2, 1) + 0.7, 1))
	t.check(dormer > 0 and chimney > 0, "rooftop: stand on a smooth roof")
	t.check(w.place_piece("chimney", "brick", Vector3(-2, 12, 1)) == -1, "rooftop: not in the air")
	t.check(w.place_piece("pole", "wood", Vector3(3, w.roof_defs()[0].top_at(3, 1) + 0.7, 1)) == -1, "rooftop: other pieces still find no hold there")
	var there := BuildWorld.new()
	there.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	there.place([NodeKey.cell(30, 0, 30)], "stone")
	t.check(there.pieces.size() == 2, "rooftop: still there after loading")
	for r in 4:
		var copy := BuildWorld.new()
		var fell := copy.stamp(Blueprint.make(w, w.all_nodes(), "x").turn(r), Vector3i(3, -1, 3))
		t.check(fell.is_empty() and copy.pieces.size() == 2 and copy.roof_defs().size() == 1, "rooftop: kept in a blueprint, turned %d (%d fell, %d, %d)" % [r, fell.size(), copy.pieces.size(), copy.roof_defs().size()])
	w.remove_roof(0)
	t.check(w.pieces.is_empty(), "rooftop: go with the roof")
	w.undo()
	t.check(w.pieces.size() == 2 and w.support.has(NodeKey.piece(dormer)), "rooftop: and come back with it")
	w.redo()
	w.undo()
	var other := RoofDef.make(false, Rect2(-4, -4, 8, 8), 3, 30, "x")
	w.place_roof(other)
	t.check(not w.pieces.has(dormer), "rooftop: a new roof takes the dormers of the old one with it")
	var tiles := BuildWorld.new()
	tiles.place(BuilderOps.room_keys(-4, -4, 4, 4, 0, 4, false), "stone")
	tiles.place_piece("roof45", "wood", Vector3(0, 3, 1))
	var p := Rooftops.dormer("wood", Vector3(0, 2.5, 1.6), Vector3(0, 1, 1).normalized())
	t.check(tiles.pieces.size() == 1 and _add(tiles, p) > 0, "rooftop: stand on roof tiles too")


static func _spires(t: TestRun) -> void:
	for width in RoundTower.WIDTHS:
		var w := BuildWorld.new()
		for i in 2:
			w.place_round(RoundTower.tower(width, "stone", Vector3(1, i * 3.0, 2), 3.0, i == 0))
		var p := Rooftops.spire(w, w.pieces[1], "slate")
		t.check(p.def_id == "spire%d" % width and absf(p.box.position.y - 6) < 0.01 and absf(p.pos.x - 1) < 0.01 and absf(p.pos.z - 2) < 0.01,
				"spire %d m: on top of the highest ring" % width)
		t.check(_add(w, p) > 0, "spire %d m: the tower holds it" % width)
		var part: PieceShape.Part = PieceShape.of(p)[0]
		var out := width / 2.0 + Rooftops.SPIRE_LIP / 2
		var covers := range(RoundTower.sides(width)).all(func(i: int) -> bool:
			var a := i * TAU / RoundTower.sides(width)
			return PieceShape.column(p.at, part, 1 + sin(a) * out, 2 + cos(a) * out) != PieceShape.MISS)
		t.check(covers, "spire %d m: reaches over the wall all round" % width)
		t.check(absf(PieceShape.column(p.at, part, 1, 2).y - p.box.end.y) < 0.01, "spire %d m: comes to a point" % width)


static func _shapes(t: TestRun) -> void:
	for id: String in Catalog.pieces:
		if not Rooftops.is_one(id):
			continue
		var w := BuildWorld.new()
		w.raw_set(NodeKey.piece(1), SupportGraph.PieceNode.new(id, "slate", Vector3(0, 10, 0)))
		var mesh := MeshBuilder.build_chunk(w, w.chunks.keys()[0])
		var box := w.pieces[1].box
		var all := AABB(mesh.vertices[0], Vector3.ZERO)
		for v in mesh.vertices:
			all = all.expand(v)
		t.check(all.size.distance_to(box.size) < 0.45 and box.grow(0.2).encloses(all), "%s: is drawn in its box (%s, %s)" % [id, all, box])
		t.check(mesh.indices.size() / 3 <= 100, "%s: is cheap to draw (%d triangles)" % [id, mesh.indices.size() / 3])


static func _saves(t: TestRun) -> void:
	for mat in Catalog.MATERIAL_ORDER:  # one that only a piece is made of
		var one := BuildWorld.new()
		one.place_piece("floor", mat, Vector3(0, 0.1, 0))
		var back := BuildWorld.new()
		back.load_save(JsonText.parse(JsonText.stringify(one.serialize())))
		t.check(back.pieces.size() == 1 and back.pieces[1].mat == mat, "saves: a lone piece of %s is not lost" % mat)
	for id: String in Catalog.pieces:
		if Rooftops.is_one(id):
			var w := BuildWorld.new()
			w.raw_set(NodeKey.piece(1), SupportGraph.PieceNode.new(id, "slate", Vector3(0, 10, 0)))
			var row: Array = w.serialize().pieces[0]
			t.check(row[-1].parts.size() >= 4 and row[-1].solids.size() >= 1, "%s: carries boxes for the games" % id)
