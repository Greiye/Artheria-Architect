## Parts made longer or shorter: what holds, what is saved, and machines that follow.


static func run(t: TestRun) -> void:
	_pieces(t)
	_support(t)
	_slanted(t)
	_saves(t)
	_grate(t)
	_shafts(t)
	_exports(t)
	_painted(t)


static func _to(w: BuildWorld, id: int, axis: int, way: int, length: float) -> String:
	return w.stretch(Stretch.target(w, NodeKey.piece(id)).to(axis, way, length))


static func _pieces(t: TestRun) -> void:
	for id: String in Stretch.PIECES:
		for axis: int in Stretch.PIECES[id]:
			var usual := Catalog.pieces[id].size[axis]
			t.check(usual >= Stretch.MIN and usual <= Stretch.MAX, "stretch: %s starts within the limits" % id)
	var w := BuildWorld.new()
	var beam := w.place_piece("beam", "wood", Vector3(0, 0.1, 0), PI / 2)
	t.check(_to(w, beam, 0, 1, 5) == "" and w.pieces[beam].size == Vector3(5, 0.2, 0.2), "stretch: longer")
	var box := w.pieces[beam].box
	t.check(absf(box.end.z - 1) < 1e-4 and absf(box.position.z + 4) < 1e-4, "stretch: turned, the far end stays")
	var before := BuilderOps.cost(w)
	w.undo()
	t.check(w.pieces[beam].size.x == 2 and before == BuilderOps.cost(w) * 5 / 2, "stretch: undone; the price goes by length")
	w.redo()
	w.replace_material([NodeKey.piece(beam)], "iron")
	t.check(w.pieces[beam].size.x == 5, "stretch: a new material keeps the length")
	var pole := w.place_piece("pole", "wood", Vector3(3, 1, 0))
	t.check(_to(w, pole, 1, -1, 3) != "" and w.pieces[pole].size.y == 2, "stretch: not into the ground")
	t.check(_to(w, pole, 1, 1, 3) == "" and absf(w.pieces[pole].box.end.y - 3) < 1e-4, "stretch: a pole upwards")
	var s := Stretch.target(w, NodeKey.piece(pole))
	t.check(s.fit(99) == Stretch.MAX and s.fit(0) == Stretch.MIN and s.fit(1.3) == 1.25, "stretch: limits and steps")
	t.check(s.grab(Vector3(3, 2.8, 0.1)) == [1, 1] and s.grab(Vector3(3, 0.1, 0.1)) == [1, -1], "stretch: the nearest end")
	var tower := w.place_piece("roundTower", "stone", Vector3(9, 1.5, 9))
	t.check(Stretch.target(w, NodeKey.piece(tower)) == null, "stretch: not a tower")
	for id: String in Stretch.PIECES:  # drawn at its size, and walked on at its size
		var p := SupportGraph.PieceNode.new(id, "wood", Vector3(0, 20, 0), 0, 0, 0, Stretch.size_from(id, [4, 4, 4]))
		var one := BuildWorld.new()
		one.raw_set(NodeKey.piece(1), p)
		var mesh := MeshBuilder.build_chunk(one, one.chunks.keys()[0])
		var all := AABB(mesh.vertices[0], Vector3.ZERO)
		for v in mesh.vertices:
			all = all.expand(v)
		t.check(TestRun.faces_out(mesh) and absf(all.size.x - p.box.size.x) < 0.01, "stretch: %s is drawn at its size" % id)
		var span := PieceShape.column(p.at, PieceShape.of(p)[0], p.box.end.x - 0.02, 0)
		t.check(span != PieceShape.MISS, "stretch: %s is solid to its end" % id)


static func _support(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 1, 4, 1), "stone")
	var stone := w.place_piece("beam", "stone", Vector3(1, 2.1, 0.25))
	t.check(stone > 0, "stretch: a stone beam on a post")
	var why := _to(w, stone, 0, 1, 10)
	t.check(why != "" and w.pieces[stone].size.x == 2, "stretch: refused where it would fall, nothing changed")
	w.undo()
	t.check(w.pieces.is_empty(), "stretch: a refused one is no undo step")
	var post := BuildWorld.new()
	for x in [0, 9]:
		post.place_piece("pole", "core", Vector3(x, 1, 0))
	post.place_piece("pole", "core", Vector3(0, 3, 0))
	_to(post, 2, 1, 1, 4)
	var over := [post.place_piece("beam", "wood", Vector3(0, 4.1, 0)), post.place_piece("beam", "wood", Vector3(9, 4.1, 0))]
	t.check(over.min() > 0 and post.support[NodeKey.piece(over[1])] >= post.support[NodeKey.piece(over[0])],
			"stretch: a long post holds as much as two short ones")
	var wood := w.place_piece("beam", "wood", Vector3(1, 2.1, 0.25))
	t.check(_to(w, wood, 0, 1, 5) == "", "stretch: wood reaches further")
	var on := w.place_piece("floorS", "wood", Vector3(4.4, 2.3, 0.25))
	t.check(on > 0, "stretch: it carries things at its new end")
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(4.6, 1.75, 0.35), 0, true))
	_to(w, wood, 0, 1, 2)
	t.check(not w.pieces.has(on) and w.decor_by_id(lever) == null, "stretch: shorter again, they fall")
	w.undo()
	t.check(w.pieces.has(on) and w.decor_by_id(lever) != null and w.pieces[wood].size.x == 5, "stretch: undo brings all back")


static func _slanted(t: TestRun) -> void:
	var w := BuildWorld.new()
	var brace := w.place_piece("beam", "wood", Vector3(0, 0.8, 0), 0, 0, 3)
	t.check(_to(w, brace, 0, 1, 6) == "", "stretch: a brace at 45 degrees")
	t.check(w.pieces[brace].slanted, "stretch: its box is mostly air")
	var high := w.pieces[brace].box.end
	t.check(w.place_piece("floorS", "wood", Vector3(high.x - 0.4, 0.8, 0)) == -1, "stretch: under a brace nothing hangs in the air")
	t.check(w.place_piece("floorS", "wood", high + Vector3(-0.2, 0.05, -0.1)) > 0, "stretch: at its top it does")
	var picker := Picker.new()
	picker.sync(w)
	var hit := picker.cast(Vector3(high.x - 0.4, 0.8, 9), Vector3.FORWARD)
	t.check(hit == null or hit.key == Picker.NOTHING, "stretch: clicks go past a brace")
	var mid := w.pieces[brace].pos
	t.check(picker.cast(mid + Vector3(0, 0, 9), Vector3.FORWARD).key == NodeKey.piece(brace), "stretch: and hit it where it is")


static func _saves(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place_piece("beam", "wood", Vector3(0, 0.1, 0))
	t.check(w.serialize().pieces[0].size() == 7, "stretch: an ordinary beam is saved as before")
	_to(w, 1, 0, 1, 3.25)
	w.place_piece("ridge30", "thatch", Vector3(9, 0.3, 0))
	var row: Array = w.serialize().pieces[0]
	t.check(row.size() == 10 and row[9].size[0] == 3.25, "stretch: the size is in the save")
	var back := BuildWorld.new()
	back.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(back.pieces[1].size == w.pieces[1].size and not back.pieces[2].stretched(), "stretch: and comes back")
	for bad: Variant in [null, "x", [1, 2], ["a", 0, 0], [500, 9, 9]]:
		var size := Stretch.size_from("beam", bad)
		t.check(absf(size.y - 0.2) < 1e-6 and size.x in [2.0, Stretch.MAX], "stretch: a bad size does no harm")
	for r in 4:
		var part := Blueprint.make(w, w.all_nodes(), "x").turn(r)
		t.check(part.world.pieces.values().any(func(p: SupportGraph.PieceNode) -> bool: return p.size.x == 3.25),
				"stretch: kept in a blueprint, turned %d" % r)


static func _grate(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place_piece("grate", "iron", Vector3(0, 1, 0))
	_to(w, 1, 0, 1, 5)
	_to(w, 1, 1, 1, 3.5)
	var p := w.pieces[1]
	t.check(p.size == Vector3(5, 3.5, 0.1), "grate: gets wider and higher")
	var bars := PieceShape.grate_bars(p.size)
	var upright: Array[AABB] = bars.filter(func(b: AABB) -> bool: return b.size.y == 3.5)
	var gaps := range(1, upright.size()).map(func(i: int) -> float: return upright[i].position.x - upright[i - 1].end.x)
	t.check(gaps.max() < 0.35 and bars.all(func(b: AABB) -> bool: return AABB(-p.size / 2, p.size).grow(0.001).encloses(b)),
			"grate: more bars, not wider gaps (%.2f)" % gaps.max())
	var row: Array = w.serialize().pieces[0]
	t.check(row[-1].parts.size() == bars.size() and row[-1].solids.size() == 1, "grate: carries its bars for the games")
	var back := BuildWorld.new()
	back.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(back.pieces[1].size == p.size, "grate: is saved")
	t.check(back.serialize().pieces == w.serialize().pieces, "grate: the same each time")


static func _shaft(w: BuildWorld, type: String, at: Vector3, dir := Vector3.RIGHT) -> int:
	return w.place_decor(RotationParts.json(type, at, dir))


static func _shafts(t: TestRun) -> void:
	for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.UP]:
		var w := BuildWorld.new()
		var middle := Vector3(0.25, 0.25, 0.25)
		var crank := _shaft(w, "mech_crank", middle + dir * 3.5, dir)
		var id := _shaft(w, "mech_shaft", middle, dir)
		var axis := dir.max_axis_index()
		var far := _shaft(w, "mech_cog", middle + dir * 3, dir)
		var s := Stretch.target(w, 0, id)
		t.check(w.stretch(s.to(axis, 1, s.fit(3.5))) != "", "stretch: a shaft stops at a cog in its way")
		t.check(w.stretch(s.to(axis, 1, s.fit(3.1))) == "", "stretch: a shaft up to it, %s" % dir)
		var sim := RotationSim.new(w.decor, w.links)
		sim.use(crank)
		sim.update(0.1)
		t.check(absf(sim.speed_of(id)) == 24 and sim.speed_of(id) == sim.speed_of(far), "stretch: it turns what it reaches, %s" % dir)
		var pieces := {}
		RotationView._pieces(RotationParts.shape_of(w.decor_by_id(id)), 0, pieces)
		t.check(pieces.shaft.size() == 6 and pieces.shaft[0][0].origin.is_equal_approx(middle)
				and pieces.shaft[5][0].origin.is_equal_approx(middle + dir * 2.5), "stretch: drawn all along")
		var next := RotationParts.place("mech_shaft", middle + dir * 1 + Vector3(0.05, 0.05, 0.05), Vector3.UP if axis != 1 else Vector3.RIGHT, 0, w.decor_by_id(id))
		t.check(not next.is_empty() and not RotationParts.clash(next, w.decor_by_id(id)), "stretch: parts still go beside it")
		w.undo()
		t.check(DecorShape.bounds(w.decor_by_id(id)).size.is_equal_approx(Vector3.ONE * 0.5), "stretch: a shaft undone")
	var w := BuildWorld.new()
	w.place([NodeKey.cell(0, 0, 0), NodeKey.cell(0, 1, 0), NodeKey.cell(0, 2, 0)], "stone")
	var id := _shaft(w, "mech_shaft", Vector3(0.75, 1.25, 0.25))
	t.check(w.stretch(Stretch.target(w, 0, id).to(0, 1, 4)) == "", "stretch: a shaft from a wall")
	var cost := BuilderOps.cost(w)
	t.check(w.stretch(Stretch.target(w, 0, id).to(0, -1, 2)) != "", "stretch: not off its wall")
	w.undo()
	t.check(cost - BuilderOps.cost(w) == 28, "stretch: a shaft costs by length")
	w.redo()
	w.carve(w.cells.keys())
	t.check(w.decor.is_empty(), "stretch: and falls with its wall")


static func _exports(t: TestRun) -> void:
	var file := BuildingExport.BuildingFile.new()
	var w := file.world
	w.place_piece("pole", "wood", Vector3(0, 1, 0))
	_to(w, 1, 1, 1, 4)
	var crank := _shaft(w, "mech_crank", Vector3(-0.25, 0.25, 3.25), Vector3.LEFT)
	var id := _shaft(w, "mech_shaft", Vector3(0.25, 0.25, 3.25))
	var far := _shaft(w, "mech_cog", Vector3(3.25, 0.25, 3.25))
	w.stretch(Stretch.target(w, 0, id).to(0, 1, 3))
	var o: Dictionary = JsonText.parse(BuildingExport.export_text(file))
	t.check(str(o.world.pieces[0][9].size) == "[0.2, 4, 0.2]", "stretch: exported pieces say their size")
	var works := MachineWorks.new()
	works.load_table(o.machines)
	works.use(crank)
	works.step(0.1, PackedInt64Array(), PackedVector3Array())
	t.check(absf(works.turning.speed_of(far)) == 24, "stretch: an exported shaft reaches its cog in a game")
	works.free()


## Paint and length are kept apart: changing one leaves the other.
static func _painted(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place_piece("pole", "wood", Vector3(0, 1, 0))
	w.paint([NodeKey.piece(1)], "#ff0000")
	_to(w, 1, 1, 1, 4)
	var kept := func(p: BuildWorld.PieceNode) -> bool: return p.paint == "#ff0000" and p.size.y == 4
	t.check(kept.call(w.pieces[1]), "stretch: keeps the paint")
	w.paint([NodeKey.piece(1)], null)
	w.paint([NodeKey.piece(1)], "#ff0000")
	t.check(kept.call(w.pieces[1]), "stretch: paint keeps the length")
	w.replace_material([NodeKey.piece(1)], "iron")
	t.check(kept.call(w.pieces[1]) and kept.call(w.pieces[1].moved(Vector3.RIGHT)), "stretch: another material keeps both")
	var again := BuildWorld.new()
	again.load_save(w.serialize())
	t.check(kept.call(again.pieces[1]), "stretch: saved with both")
	var id := _shaft(w, "mech_shaft", Vector3(4.25, 0.25, 0.25))
	w.set_decor_field(id, "paint", "#ff0000")
	w.stretch(Stretch.target(w, 0, id).to(0, 1, 3))
	t.check(w.decor_by_id(id).get("paint") == "#ff0000", "stretch: a painted shaft too")
