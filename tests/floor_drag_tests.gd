class_name FloorDragTests
## Dragged floors: level, blocks, and that the preview agrees with what the world lets stand.


static func run(t: TestRun) -> void:
	_ground(t)
	_level(t)
	_extend(t)
	_upper_storeys(t)
	_on_pieces(t)
	_speed(t)


static func _plan(w: BuildWorld, a: Vector2i, b: Vector2i, level: int, mat: String) -> FloorDrag.Plan:
	return FloorDrag.plan(w, a, b, level, Catalog.materials[mat])


static func _ground(t: TestRun) -> void:
	var w := BuildWorld.new()
	var p := _plan(w, Vector2i(6, 4), Vector2i(-6, -4), -1, "stone")
	t.check(p.keys.size() == 12 * 8 and p.ok(), "floor: a drag in any direction fills the rectangle")
	t.check(p.box() == AABB(Vector3(-3, -0.5, -2), Vector3(6, 0.5, 4)), "floor: on the ground it lies flush")
	t.check(w.place(p.keys, "stone").is_empty() and w.cells.size() == 96, "floor: all of it stands")
	w.undo()
	t.check(w.cells.is_empty(), "floor: one undo takes the whole floor back")
	t.check(not _plan(w, Vector2i(3, 3), Vector2i(3, 9), -1, "stone").ok(), "floor: a line is not a floor")
	p = _plan(w, Vector2i.ZERO, Vector2i(900, -900), -1, "stone")
	t.check(p.size == Vector2i(128, 128) and p.from == Vector3i(0, -1, -128), "floor: 64 m a side at most")


static func _level(t: TestRun) -> void:
	var cells := {}
	for x in 3:
		for z in 3:
			cells[NodeKey.cell(x, 6, z)] = "wood" # a slab
	for x in 5:
		cells[NodeKey.cell(x + 10, 5, 0)] = "wood" # the top of a block wall
	t.check(FloorDrag.level_at(cells, null, true, Vector3.ZERO, 0) == -1, "floor level: flush on the ground")
	t.check(FloorDrag.level_at(cells, Vector3i(2, 6, 2), false, Vector3(1.2, 3.5, 1.2), 0) == 6, "floor level: a floor is extended")
	t.check(FloorDrag.level_at(cells, Vector3i(12, 5, 0), false, Vector3(6.2, 3, 0.2), 0) == 6, "floor level: on top of a block wall")
	t.check(FloorDrag.level_at(cells, null, false, Vector3(1, 2.98, 0), 0) == 6, "floor level: on top of a thin wall")


static func _extend(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(_plan(w, Vector2i.ZERO, Vector2i(4, 4), -1, "stone").keys, "stone")
	var p := _plan(w, Vector2i(2, 2), Vector2i(8, 4), -1, "wood")
	t.check(p.ok() and p.keys.size() == 8, "floor: extending adds only the empty blocks")
	t.check(not _plan(w, Vector2i.ZERO, Vector2i(3, 3), -1, "wood").ok(), "floor: nothing to add over a finished floor")


## Rooms with thin walls, block walls and posts: falling must match what really collapses.
static func _upper_storeys(t: TestRun) -> void:
	for mat: String in ["wood", "stone", "plaster", "iron", "marble"]:
		for side: int in [4, 7, 12, 24]:
			for walls: String in ["thin", "block", "posts", "half"]:
				var w := BuildWorld.new()
				_walls(w, side, walls)
				var p := _plan(w, Vector2i.ZERO, Vector2i(side, side), 6, mat)
				var fell: int = w.place(p.keys, mat).size()
				t.check(p.falling == fell, "floor: %s over %d cells of %s walls (expected %d to fall, got %d)"
					% [mat, side, walls, fell, p.falling])


## Posts, beams and turned panels under a slab, on level and on raised ground.
static func _on_pieces(t: TestRun) -> void:
	for mat: String in ["wood", "stone", "iron"]:
		for hill: bool in [false, true]:
			var w := BuildWorld.new()
			if hill:
				w.brush_terrain(Terrain.BrushOp.RAISE, 6, 6, 3, 2)
				w.end_terrain_stroke()
			w.place_piece("pole", "wood", Vector3(1.1, 1, 1.1))
			w.place_piece("pole", "wood", Vector3(3.6, 1, 1.1))
			w.place_piece("wall", "stone", Vector3(2, 1, 3), 0.6)
			var p := _plan(w, Vector2i.ZERO, Vector2i(14, 14), 4, mat)
			var fell: int = w.place(p.keys, mat).size()
			t.check(p.falling == fell, "floor: %s on posts and a panel, hill %s (expected %d to fall, got %d)" % [mat, hill, fell, p.falling])


static func _walls(w: BuildWorld, side: int, kind: String) -> void:
	var keys := []
	for i in side:
		for y in 6:
			match kind:
				"thin": keys += [NodeKey.wall(i, y, 0, 0), NodeKey.wall(i, y, side, 0), NodeKey.wall(0, y, i, 1), NodeKey.wall(side, y, i, 1)]
				"block": keys += [NodeKey.cell(i, y, 0), NodeKey.cell(i, y, side - 1), NodeKey.cell(0, y, i), NodeKey.cell(side - 1, y, i)]
				"half": keys.append(NodeKey.wall(0, y, i, 1))
				"posts": keys.append(NodeKey.cell(0, y, 0) if i % 2 == 0 else NodeKey.cell(side - 1, y, side - 1))
	w.place(keys, "stone")


static func _speed(t: TestRun) -> void:
	var w := BuildWorld.new()
	_walls(w, 128, "thin")
	var t0 := Time.get_ticks_usec()
	var p := _plan(w, Vector2i.ZERO, Vector2i(128, 128), 6, "iron")
	print("PERF floor plan, 128 x 128 cells upstairs: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t0 = Time.get_ticks_usec()
	_plan(w, Vector2i(0, 0), Vector2i(128, 128), -1, "iron")
	print("PERF floor plan, 128 x 128 cells on the ground: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t.check(p.keys.size() == 128 * 128, "floor: the largest drag plans")
