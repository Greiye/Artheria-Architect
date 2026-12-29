## Blueprints, terrain, cellars and smooth roofs, and how they work with the rest.
extends RefCounted


static func run(t: TestRun) -> void:
	_turns(t)
	_blueprints(t)
	_ground(t)
	_cellars(t)
	_roofs(t)
	_exports(t)
	_furniture(t)
	_machines(t)
	_walking(t)


static func _near(a: float, b: float, e := 1e-4) -> bool:
	return absf(a - b) < e


static func _text(w: BuildWorld) -> String:
	return TestRun.canon(w.serialize())


static func _world(save: Dictionary) -> BuildWorld:
	var w := BuildWorld.new()
	w.load_save(save)
	return w


static func _brush(w: BuildWorld, op: Terrain.BrushOp, x: float, z: float, radius: float, strength: float,
		times := 1) -> Array[int]:
	for i in times:
		w.brush_terrain(op, x, z, radius, strength)
	return w.end_terrain_stroke()


static func _turns(t: TestRun) -> void:
	# Turn the middle of a wall and a point on its painted side, and see where they land.
	var ok := true
	for r in 4:
		for a in 2:
			var mid := Vector2(3.5, -5) if a == 0 else Vector2(3, -4.5)
			var side := mid - (Vector2(0, 0.1) if a == 0 else Vector2(0.1, 0))
			var at := QuarterTurn.point(mid.x, mid.y, r)
			var off := QuarterTurn.point(side.x, side.y, r) - at
			var w := QuarterTurn.wall(3, -5, a, r)
			ok = ok and at.is_equal_approx(Vector2(w.x, w.y) + (Vector2(0.5, 0) if w.z == 0 else Vector2(0, 0.5)))
			ok = ok and (w.w == 1) == ((off.y if w.z == 0 else off.x) > 0)
	t.check(ok, "turns: walls land right and swap paint only when their sides swap")
	ok = true
	for r in 4:
		var p := BuildWorld.PieceNode.new("roof45", "wood", Vector3(1, 2, 3), 0.4, 1, 2)
		var at := QuarterTurn.point(1, 3, r)
		var q := BuildWorld.PieceNode.new("roof45", "wood", Vector3(at.x, 2, at.y), QuarterTurn.yaw(0.4, r), 1, 2)
		for i in 8:
			var from: Vector3 = p.corners()[i]
			var to := QuarterTurn.point(from.x, from.z, r)
			ok = ok and Vector3(to.x, from.y, to.y).distance_to(q.corners()[i]) < 1e-5
	t.check(ok, "turns: a tilted piece turns as a rigid body")


static func _hut() -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(2, 3, 10, 9, 1, 5, true), "wood")
	w.carve(BuilderOps.wall_run_keys(4, 3, 6, 3, 1, 4, true))
	w.raw_set(NodeKey.wall(10, 2, 4, 1), BuildWorld.WallNode.new("wood", "#112233", "#445566"))
	w.place_decor(BuilderOps.decor_json("bed", Vector3(2, 0.5, 3), 0))
	w.place_roof(w.roof_over(w.structure_at(NodeKey.cell(3, 0, 4)).keys(), false, 45, "thatch"))
	return w


static func _blueprints(t: TestRun) -> void:
	var w := _hut()
	var hut := w.structure_at(NodeKey.cell(3, 0, 4))
	w.place([NodeKey.cell(40, 0, 40)], "stone")
	t.check(hut.size() == w.mats.size() - 1, "blueprint: picks the building, not its neighbour")
	var bp := Blueprint.make(w, hut.keys(), "Hut")
	t.check(bp.size == Vector2i(8, 6) and bp.world.decor.size() == 1 and bp.world.roof_defs().size() == 1,
			"blueprint: size, furniture and roof come along")
	var again := Blueprint.parse(bp.to_text())
	t.check(again.error == "" and again.to_text() == bp.to_text(), "blueprint: file round trip")

	for r in 4:
		var part := again.turn(r)
		var before := _text(w)
		var cells := w.cells.size()
		var walls := w.walls.size()
		var by := Vector3i(30 - part.footprint.position.x, -part.ground, 5 - part.footprint.position.y)
		var ok := w.stamp_problem(part, by) == "" and w.stamp(part, by).is_empty()
		ok = ok and w.cells.size() == 2 * cells - 1 and w.walls.size() == 2 * walls and w.decor.size() == 2 \
				and w.roof_defs().size() == 2
		# Turning on by the rest of the circle gives the original back.
		var first := QuarterTurn.key(part.world.cells.keys()[0], 0, by)
		var back := Blueprint.make(w, w.structure_at(first).keys(), "Hut").turn(4 - r)
		ok = ok and back.world.walls.values().filter(func(n: BuildWorld.WallNode) -> bool:
			return n.paint0 == "#112233" and n.paint1 == "#445566").size() == 1
		var b: Dictionary = w.decor[1].bounds
		ok = ok and (b.maxx - b.minx > b.maxz - b.minz) == (r % 2 == 1) and w.decor[1].id == 2
		var roof: RoofDef = w.roof_defs().back()
		ok = ok and roof.along_x == (r % 2 == 0) and _near(roof.x0, 15) and _near(roof.z0, 2.5)
		var after := _text(w)
		ok = ok and w.undo() and _text(w) == before and w.redo() and _text(w) == after and w.undo()
		t.check(ok, "blueprint: stamped at %d degrees, undone and redone in one step" % (r * 90))

	var plain := bp.turn(0)
	t.check(w.stamp_problem(plain, Vector3i(2, 0, 3)) == "Something is in the way.", "blueprint: refuses to overlap")
	t.check(w.stamp_problem(plain, Vector3i(30, 20, 30)) == "It has nothing to stand on here.", "blueprint: not in mid-air")
	var walls := w.walls.size()
	var next_door := Vector3i(10, 0, 3)
	t.check(w.stamp_problem(plain, next_door) == "" and w.stamp(plain, next_door).is_empty()
			and w.walls.size() < walls + bp.world.walls.size() and w.walls.size() > walls,
			"blueprint: rooms side by side share a wall")
	var rect := w.nodes_in_rect(2, 3, 10, 9)
	t.check(rect.size() == hut.size() and rect.has_all(hut.keys()), "blueprint: a rectangle copies the room in it")
	var square := RoofDef.make(false, Rect2(0, 0, 4, 4), 0, 45)
	t.check(square.along_x and not square.turned(1).along_x and square.turned(2).along_x,
			"blueprint: a square gable turns too")
	for bad: String in ["{}", "nope", "{\"format\":\"building-blueprint\",\"version\":1,\"mats\":[],\"size\":[1,1]}",
			"{\"format\":3}"]:
		t.check(Blueprint.parse(bad).error != "", "blueprint: refuses %s" % bad)

	var tavern := BuildingExport.parse(TestRun.fixture("tavern")).world
	var all := Blueprint.make(tavern, tavern.all_nodes(), "Tavern")
	var turned: Array[Blueprint.Turned] = []
	print("PERF blueprint: turning the tavern %.1f ms" % TestRun.time(func() -> void: turned.append(all.turn(1))))
	var o := turned[0].world
	t.check(o.mats.size() == tavern.mats.size() and o.decor.size() == tavern.decor.size()
			and o.markers.size() == tavern.markers.size(), "blueprint: the whole tavern turns without loss")


static func _ground(t: TestRun) -> void:
	const Op := Terrain.BrushOp
	var w := BuildWorld.new()
	t.check(not w.serialize().has("terrain"), "terrain: untouched ground is not saved")
	w.place_decor(BuilderOps.decor_json("barrel", Vector3.ZERO, 0))
	_brush(w, Op.RAISE, 0, 0, 5, 0.3, 10)
	t.check(_near(w.terrain.height_at(0, 0), 3, 1e-3) and w.terrain.height_at(6, 0) == 0, "terrain: raises a hill")
	t.check(_near(w.decor[0].pos.y, 3, 1e-3), "terrain: a barrel rides up with it")
	_brush(w, Op.RAISE, 20, 20, 5, 1)
	t.check(w.undo() and w.terrain.height_at(20, 20) == 0 and w.terrain.height_at(0, 0) > 2
			and w.undo() and w.terrain.is_level() and w.decor[0].pos.y == 0
			and w.redo() and w.redo() and w.terrain.height_at(20, 20) > 0, "terrain: a stroke is one undo step")
	w.brush_terrain(Op.PAINT, -10, -10, 3, 1, 0, 4)
	w.end_terrain_stroke()
	var copy := _world(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(_text(copy) == _text(w) and copy.terrain.layer.has(4), "terrain: saved")
	_brush(w, Op.RAISE, 40, 0, 6, 2)
	t.check(w.terrain.height_at(40, 0) == 0 and w.terrain.height_at(38, 0) > 0, "terrain: the rim stays put")

	var h := BuildWorld.new()
	_brush(h, Op.RAISE, 0, 0, 8, 0.5, 4)
	t.check(h.place([NodeKey.cell(0, 3, 0)], "wood").is_empty(), "terrain: a block stands on the hill")
	t.check(_brush(h, Op.LOWER, 0, 0, 8, 0.5, 4).size() == 1 and h.cells.is_empty() and h.undo() and h.cells.size() == 1,
			"terrain: digging the ground away drops it, undo brings both back")
	h.brush_terrain(Op.RAISE, 15, 0, 3, 1)
	h.place([NodeKey.cell(-20, 0, 0)], "wood")
	t.check(h.undo() and h.terrain.height_at(15, 0) > 0 and h.undo() and h.terrain.height_at(15, 0) == 0,
			"terrain: an edit during a stroke is its own step")

	var keys := h.foundation_keys(0, -4, 14, 4)
	var top: int = keys.map(func(k: int) -> int: return NodeKey.cell_of(k).y).max()
	var level := TestRun.block(0, top, -4, 14, top + 1, 4).all(func(k: int) -> bool: return h.has(k) or keys.has(k))
	t.check(level and (top + 1) * 0.5 > h.terrain.range_over_cells(0, -4, 14, 4).y and h.place(keys, "stone").is_empty(),
			"foundation: level, above the highest ground, and it stands")
	t.check(BuildWorld.new().foundation_keys(0, 0, 4, 4).size() == 16, "foundation: one course on flat ground")

	var tiles := TerrainMesh.tiles_per_side(h.terrain)
	var front := true
	for i in tiles:
		for j in tiles:
			front = front and TestRun.faces_out(TerrainMesh.build_tile(h.terrain, i, j))
	t.check(front, "terrain: triangles face up")
	t.check(TerrainMesh.build_tile(Terrain.new(), 0, 0).triangles() == 2, "terrain: a flat tile is two triangles")
	var pit := BuildWorld.new()
	pit.dig_cellar(8, 6, 20, 16, 6, "stone")  # against the corner of the tile below
	var beside := TerrainMesh.build_tile(pit.terrain, 2, 3)
	t.check(beside.triangles() == 2 and Array(beside.normals).all(func(n: Vector3) -> bool: return n == Vector3.UP),
			"terrain: a pit next door doesn't darken flat ground")
	var eye := Vector3(0, 10, 0)
	t.check(_near(h.terrain.raycast(eye, Vector3.DOWN, 50), 10 - h.terrain.height_at(0, 0), 1e-3)
			and _near(Terrain.new().raycast(eye, Vector3.DOWN, 50), 10), "terrain: raycast")
	t.check(Terrain.from_json({"size": 80, "h": [1]}) == null, "terrain: refuses damaged data")
	t.check(_world({"terrain": {"kind": "other"}}).serialize().terrain.kind == "other", "terrain: keeps an unknown kind")


static func _cellars(t: TestRun) -> void:
	var w := BuildWorld.new()
	var empty := _text(w)
	t.check(w.dig_cellar(0, 0, 10, 8, 6, "stone") == "", "cellar: dug")
	t.check(_near(w.terrain.height_at(2.5, 2), -3.25) and w.terrain.height_at(0, 2) == 0 and w.terrain.height_at(5, 2) == 0
			and w.has(NodeKey.cell(0, -1, 0)) and not w.has(NodeKey.cell(4, -1, 4)) and w.has(NodeKey.cell(4, -7, 4)),
			"cellar: hole, walls and floor")
	var hidden := true  # wherever the ground slopes is inside a wall block
	for i in 55:
		for j in 44:
			var x := 0.01 + i * 0.09
			var z := 0.01 + j * 0.09
			var y := w.terrain.height_at(x, z)
			if y > -3:
				hidden = hidden and w.has(NodeKey.cell(int(x * 2), floori(y * 2 - 1e-6), int(z * 2)))
	t.check(hidden, "cellar: no soil shows inside")
	t.check(w.place(BuilderOps.room_keys(0, 0, 10, 8, 0, 6, true), "wood").is_empty(), "cellar: a house stands on it")

	var bp := Blueprint.make(w, w.structure_at(NodeKey.wall(0, 1, 0, 0)).keys(), "House")
	t.check(bp.ground == 7, "cellar: the blueprint knows its ground level")
	var part := Blueprint.parse(bp.to_text()).turn(1)
	var by := Vector3i(20 - part.footprint.position.x, -part.ground, 20 - part.footprint.position.y)
	t.check(w.stamp_problem(part, by) == "" and w.stamp(part, by).is_empty() and w.terrain.height_at(12, 12) < -3
			and w.has(NodeKey.cell(24, -7, 24)), "cellar: stamping digs a new one")
	while w.can_undo():
		w.undo()
	t.check(_text(w) == empty, "cellar: undo fills everything back in")

	var weak := BuildWorld.new()
	weak.place(BuilderOps.room_keys(0, 0, 24, 24, 1, 4, true), "plaster")
	var before := _text(weak)
	t.check(weak.dig_cellar(0, 0, 24, 24, 6, "stone") != "" and _text(weak) == before and weak.undo()
			and not weak.can_undo(), "cellar: refused when the floor above would fall, and nothing changes")
	t.check(weak.dig_cellar(0, 0, 2, 9, 6, "stone") != "" and weak.dig_cellar(70, 0, 90, 9, 6, "stone") != ""
			and weak.dig_cellar(0, 0, 9, 9, 60, "stone") != "", "cellar: too small, off the ground, too deep")


static func _roofs(t: TestRun) -> void:
	var front := true
	var closed := true
	var rise := true
	var cap := BuilderCatalog.tile_index("wood_dark")  # left out of the volume: open where it meets the roof
	for pitch in RoofDef.PITCHES:
		for hip: bool in [false, true]:
			for size: Vector2 in [Vector2(8, 6), Vector2(5, 9), Vector2(6, 6)]:
				for ridge: String in ["", "x", "z"]:
					var r := RoofDef.make(hip, Rect2(Vector2.ZERO, size), 3, pitch, ridge)
					var m := RoofDef.mesh([r])
					front = front and TestRun.faces_out(m)
					rise = rise and absf(TestRun.heights([m]).y - 3 - r.rise) < 0.05
					var w := r.b - r.a
					var d := r.d - r.c
					var s := minf(w, d)
					var want := s * r.rise * (3 * maxf(w, d) - s) / 6 if hip else w * d * r.rise / 2
					closed = closed and absf(TestRun.volume(m, cap) - want) < 0.01
	t.check(front, "roof: every face is Godot's front side")
	t.check(rise, "roof: rise follows the pitch")
	t.check(closed, "roof: a closed solid of the right volume")

	var h := BuildWorld.new()
	h.place(BuilderOps.room_keys(0, 0, 16, 12, 1, 6, true), "plaster")
	for x: int in [1, 3, 5, 7]:
		h.place_piece("roof45", "thatch", Vector3(x, 4.5, 5), PI)
	var tiles := h.pieces.size()
	var gable := h.roof_over(h.structure_at(NodeKey.cell(1, 0, 1)).keys(), false, 45, "brick")
	t.check([gable.x0, gable.z0, gable.x1, gable.z1, gable.y] == [0.0, 0.0, 8.0, 6.0, 3.5]
			and gable.wall_color == Catalog.materials["plaster"].color, "roof: sits on the walls and takes their colour")
	t.check(tiles == 4 and h.place_roof(gable) == 4 and h.pieces.is_empty(), "roof: replaces the roof tiles")
	var hip := gable.copy()
	hip.hip = true
	h.place_roof(hip)
	t.check(h.roof_defs().size() == 1 and h.roof_defs()[0].hip, "roof: a second roof replaces the first")
	t.check(h.undo() and not h.roof_defs()[0].hip and h.pieces.is_empty() and h.undo() and h.roof_defs().is_empty()
			and h.pieces.size() == 4 and h.redo() and h.redo(), "roof: two changes undo one at a time")
	t.check(h.paint_roof(0, "#123456") and h.roof_defs()[0].color == "#123456" and h.undo() and h.remove_roof(0)
			and h.roof_defs().is_empty() and h.undo() and not h.roof_defs().is_empty(), "roof: paint and remove")
	var copy := _world(JsonText.parse(JsonText.stringify(h.serialize())))
	t.check(_text(copy) == _text(h) and copy.roof_defs().size() == 1, "roof: saved")
	var web := RoofDef.from_json({"kind": "gable", "x0": -4, "z0": -3, "x1": 4, "z1": 3, "y": 3, "pitch": 60,
			"overhang": 0.3, "color": "#9c5a44"})
	t.check(web.pitch == 60 and web.along_x and RoofDef.from_json({"kind": "gable"}) == null,
			"roof: reads web records, skips broken ones")
	t.check(_near(web.raycast(Vector3(1, 20, 0.5), Vector3.DOWN, 100), 20 - web.top_at(1, 0.5), 1e-3)
			and web.raycast(Vector3(9, 20, 0), Vector3.DOWN, 100) == INF, "roof: raycast")


static func _exports(t: TestRun) -> void:
	var file := BuildingExport.BuildingFile.new()
	var w := file.world
	w.place(BuilderOps.room_keys(0, 0, 12, 8, 1, 5, true), "wood")
	w.place_roof(w.roof_over(w.all_nodes(), true, 45, "thatch"))
	_brush(w, Terrain.BrushOp.RAISE, 20, 0, 4, 1)
	var cells := w.cells.size()
	var out := BuildingExport.to_json(file)
	var shell: Array = out.world.cells.filter(func(row: Array) -> bool: return row.size() > 5)
	var levels := shell.map(func(row: Array) -> int: return row[1])
	t.check(shell.size() > 50 and levels.min() == 6 and out.world.cells.size() == cells + shell.size()
			and absf((levels.max() + 1) * 0.5 - 3 - w.roof_defs()[0].rise) <= 0.5, "export: the roof also as blocks")
	t.check(out.roofs.size() == 1 and not out.world.has("terrain"), "export: keeps the smooth record, drops the ground")
	var back := BuildingExport.parse(JsonText.stringify(out))
	t.check(back.world.cells.size() == cells and back.world.roof_defs().size() == 1, "export: opens without the blocks")
	back.world.remove_roof(0)
	t.check(not BuildingExport.to_json(back).has("roofs"), "export: forgets a removed roof")


## A wall torch and a forge, turned: models and the forge's approach point must land
## where the building's own geometry lands.
static func _furniture(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(-4, -4, 4, 4, 0, 5, true), "wood")
	w.place_decor(BuilderOps.decor_json("torch", Vector3(1.5, 1.5, 1.925), PI))
	w.place_decor(BuilderOps.decor_json("forge", Vector3(-0.5, 0, 0), -PI / 2))
	var ok := true
	for r in 4:
		var turned := BuildWorld.new()
		turned.decor = Blueprint.move_decor(w.decor, r, Vector3i(2, 1, 0))
		var to := func(p: Vector3) -> Vector3:
			var q := QuarterTurn.point(p.x, p.z, r)
			return Vector3(q.x + 1, p.y + 0.5, q.y)
		for i in 2:
			ok = ok and to.call(DecorShape.bounds(w.decor[i]).get_center()).distance_to(
					DecorShape.bounds(turned.decor[i]).get_center()) < 1e-3
		ok = ok and to.call(Stations.derive(w)[0].approach).distance_to(Stations.derive(turned)[0].approach) < 1e-3
	t.check(ok, "blueprint: models and work spots turn with the building")
	t.check(BuilderOps.ceiling_above(w, Vector3.ZERO) == INF, "ceiling: an open house has none")
	w.place_roof(w.roof_over(w.all_nodes(), false, 45, "thatch"))
	t.check(_near(BuilderOps.ceiling_above(w, Vector3.ZERO), w.roof_defs()[0].y)
			and BuilderOps.ceiling_above(w, Vector3(9, 0, 0)) == INF, "ceiling: a smooth roof counts as one")


static func _machine(w: BuildWorld, type: String, at: Vector3, on_wall := false) -> int:
	return w.place_decor(MachineCatalog.part_json(type, at, 0, on_wall))


static func _machines(t: TestRun) -> void:
	const Op := Terrain.BrushOp
	var w := BuildWorld.new()
	_brush(w, Op.RAISE, 0, 0, 6, 0.3, 10)
	var top := w.terrain.height_at(0, 0)
	var plate := _machine(w, "logic_plate", Vector3(0, top, 0))
	var gate := _machine(w, "logic_or", Vector3(20, 0, 0))
	t.check(top > 1 and w.mounted(w.decor[0])
			and not w.mounted(MachineCatalog.part_json("logic_or", Vector3(0, top + 0.5, 0), 0)),
			"machines: stand on a hill, not above it")
	w.cycle_link(plate, gate)
	_brush(w, Op.LOWER, 0, 0, 6, 0.5)
	t.check(w.decor.size() == 2 and w.links.size() == 1 and w.mounted(w.decor[0]), "machines: follow the ground down")
	w.undo()
	# A lever on a block that rests on the hill falls with it when the hill goes.
	var y := floori(top / 0.5)
	w.place([NodeKey.cell(0, y, 0), NodeKey.cell(0, y + 1, 0)], "stone")
	var lever := _machine(w, "logic_lever", Vector3(0.25, (y + 1.1) * 0.5, 0.5), true)
	w.cycle_link(lever, gate)
	var before := _text(w)
	_brush(w, Op.LOWER, 0, 0, 6, 0.5, 10)
	var fell := w.cells.is_empty() and w.decor.size() == 2 and w.links.size() == 1
	w.undo()
	t.check(fell and _text(w) == before, "machines: digging away the hill drops the lever and its link, one undo")

	w = BuildWorld.new()
	w.place(BuilderOps.room_keys(0, 0, 8, 8, 0, 5, true), "wood")
	var face := w.thin / 2
	var a := _machine(w, "logic_lever", Vector3(2, 1, face), true)
	var b := _machine(w, "logic_button", Vector3(3, 1, face), true)
	var latch := _machine(w, "logic_latch", Vector3(2.5, 1.6, face), true)
	var door := _machine(w, "mech_door", Vector3(2, 0, 3))
	var far := _machine(w, "logic_or", Vector3(30, 0, 0))
	for link: Array in [[a, latch], [b, latch], [b, latch], [latch, door], [a, far], [far, door]]:  # b resets
		w.cycle_link(link[0], link[1])
	var bp := Blueprint.parse(Blueprint.make(w, w.all_nodes(), "Vault").to_text())
	t.check(bp.world.decor.size() == 4 and bp.world.links.size() == 3, "blueprint: keeps links with both ends inside")
	var ok := true
	for r in 4:
		var part := bp.turn(r)
		var links := w.links.size()
		var decor := w.decor.size()
		w.stamp(part, Vector3i(30 + 12 * r - part.footprint.position.x, 0, 20 - part.footprint.position.y))
		var added := w.links.slice(links)
		var names := added.map(func(l: MachineSite.LogicLink) -> String:
			return "%s>%s:%s" % [w.decor_by_id(l.from).type, w.decor_by_id(l.to).type, l.port])
		ok = ok and names == ["logic_lever>logic_latch:", "logic_button>logic_latch:reset", "logic_latch>mech_door:"]
		ok = ok and added.all(func(l: MachineSite.LogicLink) -> bool: return l.from > far and l.to > far)
		ok = ok and w.decor.slice(decor).all(w.mounted)
		var sim := LogicSim.new(w)
		sim.use(added[0].from)
		for i in 100:
			sim.update(LogicSim.STEP_SECONDS)
		ok = ok and sim.openness(added[2].to) > 0.9 and sim.openness(door) < 0.1
		sim.use(added[0].from)
		w.undo()
		ok = ok and w.links.size() == links and w.decor.size() == decor
		w.redo()
		ok = ok and w.links.size() == links + 3 and w.decor.size() == decor + 4
	t.check(ok, "blueprint: a stamped copy's lever works its own door, at every turn, in one undo step")


static func _walking(t: TestRun) -> void:
	var w := BuildWorld.new()
	_brush(w, Terrain.BrushOp.RAISE, 0, 0, 10, 0.3, 6)
	w.place_decor(BuilderOps.decor_json("stove", Vector3(0, w.terrain.height_at(0, 0), 0), 0))
	var from := Vector3(-9, w.terrain.height_at(-9, 0), 0)
	var nav := NavGrid.of(w, [from])
	var ways := nav.ways_from(nav.nearest(from, 1))
	var path := nav.path_to(nav.spot_for(Stations.derive(w)[0], ways), ways)
	var off := 0.0
	for p in path:
		off = maxf(off, absf(p.y - w.terrain.height_at(p.x, p.z)))
	t.check(path.size() > 1 and off < 0.02 and path[-1].y > 1, "walk: up a hill to a stove, feet on the ground")
	for i in range(1, path.size()):
		for s in 21:
			var p := path[i - 1].lerp(path[i], s / 20.0)
			off = maxf(off, absf(p.y - w.terrain.height_at(p.x, p.z)))
	t.check(off < 0.2, "walk: stays on the slope between corners (%.2f m off)" % off)
