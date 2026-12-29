class_name LiquidTests
extends RefCounted
## Liquids, their meshes, and how they sit in a world.

static var ORIGIN := SupportGraph.chunk_of(NodeKey.cell(0, 0, 0))


## Solid cells from a set of keys, with ground below y = 0.
static func _passes(solid: Dictionary) -> Callable:
	return func(k: int, dir: int) -> bool:
		var n := k + Liquids.STEPS[dir]
		return not solid.has(n) and NodeKey.cell_of(n).y >= 0


## A basin with a 1-cell rim: inside is w x d cells and h deep.
static func _basin(w: int, d: int, h: int) -> Dictionary:
	var solid := {}
	for x in range(-1, w + 1):
		for z in range(-1, d + 1):
			for y in h:
				if x < 0 or z < 0 or x == w or z == d:
					solid[NodeKey.cell(x, y, z)] = true
	return solid


static func run(t: TestRun) -> void:
	_keys(t)
	_fill(t)
	_edits(t)
	_save(t)
	_queries(t)
	_mesh(t)
	_world(t)
	_blueprint(t)
	_walk(t)


static func _keys(t: TestRun) -> void:
	var ok := true
	for c: Vector3i in [Vector3i.ZERO, Vector3i(-1023, -127, -1023), Vector3i(1022, 382, 1022), Vector3i(-7, 3, 12)]:
		ok = ok and NodeKey.cell_of(NodeKey.cell(c.x, c.y, c.z)) == c
	t.check(ok, "liquid: keys unpack to the same cell")
	var k := NodeKey.cell(-1, 4, -1)
	t.check(NodeKey.cell_of(k + Liquids.STEPS[0]) == Vector3i(0, 4, -1)
		and NodeKey.cell_of(k + Liquids.STEPS[2]) == Vector3i(-1, 4, 0)
		and NodeKey.cell_of(k + Liquids.STEPS[4]) == Vector3i(-1, 5, -1), "liquid: steps reach the neighbours")
	t.check(SupportGraph.chunk_of(k) != SupportGraph.chunk_of(NodeKey.cell(0, 4, 0)), "liquid: negative cells get their own chunk")


static func _fill(t: TestRun) -> void:
	var l := Liquids.new()
	var solid := _basin(4, 3, 3)
	t.check(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)).size() == 24, "liquid: a fill stops at the clicked level")
	t.check(l.fill_keys(Vector3i(1, 3, 1), _passes(solid)).is_empty(), "liquid: over the rim it runs out, so nothing is filled")
	solid.erase(NodeKey.cell(4, 0, 1))
	t.check(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)).is_empty(), "liquid: a hole in the side leaks")
	# Two shafts joined at the bottom: filling one brings the other up to level.
	var u := {}
	for y in 4:
		for x in range(-1, 4):
			for z in range(-1, 2):
				var inside := z == 0 and (x == 0 or x == 2 or (x == 1 and y == 0))
				if not inside:
					u[NodeKey.cell(x, y, z)] = true
	var got := l.fill_keys(Vector3i(0, 2, 0), _passes(u))
	t.check(got.size() == 7 and got.has(NodeKey.cell(2, 2, 0)) and not got.has(NodeKey.cell(2, 3, 0)),
		"liquid: joined shafts fill to one level")


static func _edits(t: TestRun) -> void:
	var l := Liquids.new()
	var solid := _basin(3, 3, 1)
	var keys := l.fill_keys(Vector3i(1, 0, 1), _passes(solid))
	var pour := {}
	l.edit(keys, 0, pour)
	var reskin := {}
	l.edit(l.pool(keys[0]), 1, reskin)
	t.check(l.cells.size() == 9 and l.cells.values().all(func(s: int) -> bool: return s == 1),
		"liquid: reskinning changes the whole pool")
	l.apply(reskin, false)
	t.check(l.cells[keys[0]] == 0, "liquid: undo brings the old skin back")
	l.apply(pour, false)
	t.check(l.is_empty() and l.chunks().is_empty(), "liquid: undo empties the basin")
	l.apply(pour, true)
	t.check(l.cells.size() == 9, "liquid: redo fills it again")
	var both := {}
	l.edit(keys, 2, both)
	l.edit(keys, Liquids.NONE, both)
	t.check(both[keys[0]] == Vector2i(0, Liquids.NONE), "liquid: one record keeps the first state")
	l.dirty.clear()
	l.edit([NodeKey.cell(63, 0, 5)], 0, {})
	t.check(l.dirty.has(ORIGIN) and l.dirty.has(SupportGraph.chunk_of(NodeKey.cell(64, 0, 5))), "liquid: an edit at a chunk border redraws both")
	t.check(not l.edit([NodeKey.cell(-1024, 0, 0)], 0, {}), "liquid: cells outside the grid are refused")


static func _save(t: TestRun) -> void:
	var l := Liquids.new()
	var solid := _basin(20, 20, 2)
	l.edit(l.fill_keys(Vector3i(5, 1, 5), _passes(solid)), 1, {})
	l.edit([NodeKey.cell(-9, 2, -9), NodeKey.cell(-9, 3, -9)], 2, {})
	var rows := l.to_json()
	t.check(rows.size() == 2, "liquid: 800 cells save as one row")
	var back := Liquids.from_json(JSON.parse_string(JSON.stringify(rows)))
	t.check(back.cells.size() == l.cells.size() and l.cells.keys().all(
		func(k: int) -> bool: return back.cells.get(k, -1) == l.cells[k]), "liquid: a save loads the same cells")
	var odd := Liquids.from_json([["honey", 0, 0, 0, 1, 1, 1], ["water", 0, 0, 0, -1, 1, 1], ["water", 5000, 0, 0, 1, 1, 1], 7, ["water"]])
	t.check(odd.is_empty() and odd.to_json() == [["honey", 0, 0, 0, 1, 1, 1]], "liquid: bad rows are skipped, unknown skins kept")
	t.check(Liquids.from_json(null).is_empty(), "liquid: a save without liquids loads")
	var h := l.hazards()
	t.check(h.size() == 2 and h.any(func(b: Dictionary) -> bool:
		return b.kind == "lava" and b.harm == "fire" and b.damage > 0 and b.max == [10.0, 1.0, 10.0]),
		"liquid: exports say what harms and where")
	var w := Liquids.new()
	w.edit([NodeKey.cell(0, 0, 0)], 0, {})
	t.check(w.hazards().is_empty(), "liquid: water is no hazard")


static func _queries(t: TestRun) -> void:
	var l := Liquids.new()
	for y in 4:
		l.edit([NodeKey.cell(0, y, 0)], 0, {})
	l.edit([NodeKey.cell(4, 0, 0), NodeKey.cell(4, 1, 0)], 0, {})
	l.edit([NodeKey.cell(8, 0, 0)], 1, {})
	var walls := l.no_walk_boxes()
	t.check(walls.size() == 2 and walls.any(func(b: AABB) -> bool: return b.size.is_equal_approx(Vector3(0.5, 2, 0.5)))
		and not walls.any(func(b: AABB) -> bool: return b.has_point(Vector3(2.2, 0.2, 0.2))),
		"liquid: walkers wade 1 m of water, not 2 m, and never lava")
	var down := l.raycast(Vector3(4.2, 5, 0.2), Vector3.DOWN, 100)
	t.check(down.get("key", -1) == NodeKey.cell(8, 0, 0) and is_equal_approx(down.t, 5 - Liquids.SURFACE),
		"liquid: a ray down hits the surface")
	t.check(l.raycast(Vector3(-5, 1.96, 0.2), Vector3.RIGHT, 100).is_empty(), "liquid: a ray through the gap over the surface misses")
	var side := l.raycast(Vector3(-5, 0.2, 0.2), Vector3.RIGHT, 100)
	t.check(side.get("key", -1) == NodeKey.cell(0, 0, 0) and is_equal_approx(side.t, 5), "liquid: a ray from the side hits the block")
	t.check(l.raycast(Vector3(4.2, 5, 0.2), Vector3.DOWN, 2).is_empty(), "liquid: a ray stops at its length")
	var inside := l.touching(Vector3(4.2, 0, 0.2), 1.7)
	t.check(inside.get("skin", -1) == 1 and is_equal_approx(inside.depth, Liquids.SURFACE), "liquid: a body knows it stands in lava")
	t.check(l.touching(Vector3(4.2, 0.45, 0.2), 1.7).is_empty(), "liquid: standing above the surface is dry")


static func _mesh(t: TestRun) -> void:
	var l := Liquids.new()
	var solid := _basin(6, 5, 2)
	l.edit(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)), 0, {})
	var s: LiquidMesh.Surface = LiquidMesh.build(l, ORIGIN, _passes(solid))[0]
	t.check(s.verts.size() == 4, "liquid: a full basin is one quad")
	t.check(is_equal_approx(s.verts[0].y, 0.5 + Liquids.SURFACE), "liquid: the surface sits below the rim")
	var free := Liquids.new()
	free.edit([NodeKey.cell(0, 1, 0), NodeKey.cell(1, 1, 0)], 1, {})
	s = LiquidMesh.build(free, ORIGIN, _passes({}))[1]
	t.check(s.verts.size() == 24, "liquid: a free-standing bar is six quads")
	var wound := true
	for i in range(0, s.indices.size(), 3):
		var a := s.verts[s.indices[i]]
		var n := (s.verts[s.indices[i + 1]] - a).cross(s.verts[s.indices[i + 2]] - a)
		wound = wound and n.dot(s.normals[s.indices[i]]) < 0 # clockwise from outside
	t.check(wound, "liquid: triangles face outwards in Godot")
	var step := Liquids.new() # a tall column beside a short one
	step.edit([NodeKey.cell(0, 1, 0), NodeKey.cell(0, 2, 0), NodeKey.cell(1, 1, 0)], 0, {})
	var area := 0.0
	s = LiquidMesh.build(step, ORIGIN, _passes({}))[0]
	for i in range(0, s.verts.size(), 4):
		if s.normals[i] == Vector3.RIGHT:
			area += (s.verts[i + 1] - s.verts[i]).length() * (s.verts[i + 2] - s.verts[i + 1]).length()
	t.check(is_equal_approx(area, 0.5 * (Liquids.SURFACE * 2 + 0.5 - Liquids.SURFACE)), "liquid: no gap or overlap where levels differ")
	var mix := Liquids.new()
	mix.edit([NodeKey.cell(0, 0, 0)], 0, {})
	mix.edit([NodeKey.cell(1, 0, 0)], 1, {})
	var parts := LiquidMesh.build(mix, ORIGIN, _passes({}))
	var shared := 0
	for skin: int in parts:
		var q: LiquidMesh.Surface = parts[skin]
		for i in range(0, q.verts.size(), 4):
			if absf(q.normals[i].x) == 1 and is_equal_approx(q.verts[i].x, 0.5):
				shared += 1
	t.check(shared == 1, "liquid: two skins side by side share one face")


## A stone tub, 4 x 4 cells inside and 3 deep, on level ground.
static func _tub() -> BuildWorld:
	var w := BuildWorld.new()
	var keys := []
	for x in range(-1, 5):
		for z in range(-1, 5):
			for y in 4:
				if y == 0 or x < 0 or z < 0 or x == 4 or z == 4:
					keys.append(NodeKey.cell(x, y, z))
	w.place(keys, "stone")
	return w


static func _world(t: TestRun) -> void:
	var w := _tub()
	var mats := w.mats.size()
	t.check(w.pour_liquid(w.liquid_fill(Vector3i(1, 3, 1)), 0) == 48 and w.mats.size() == mats, "liquid: a tub fills, nothing solid is added")
	t.check(w.liquid_fill(Vector3i(9, 0, 9)).is_empty(), "liquid: open ground doesn't hold any")
	w.reskin_liquid(NodeKey.cell(0, 1, 0), 2)
	w.undo()
	t.check(w.liquids.cells[NodeKey.cell(3, 3, 3)] == 0, "liquid: a reskin is one undo step")
	w.place([NodeKey.cell(1, 1, 1)], "stone")
	t.check(not w.liquids.cells.has(NodeKey.cell(1, 1, 1)), "liquid: a block pushes it out")
	w.undo()
	t.check(w.liquids.cells.size() == 48 and not w.has(NodeKey.cell(1, 1, 1)), "liquid: undoing the block brings it back")
	w.drain_liquid(NodeKey.cell(1, 1, 1))
	t.check(w.liquids.is_empty(), "liquid: draining empties the pool")
	w.undo()
	t.check(w.pour_liquid([NodeKey.cell(-1, 1, 0), NodeKey.cell(0, -1, 0)], 0) == 0 , "liquid: none goes into blocks or the ground")

	var thin := BuildWorld.new()
	thin.place(BuilderOps.room_keys(0, 0, 4, 4, 0, 4, true), "wood")
	var inside := thin.liquid_fill(Vector3i(1, 1, 1))
	t.check(inside.size() == 32, "liquid: thin walls hold it too (%d)" % inside.size())
	thin.carve([NodeKey.wall(0, 1, 0, 1)])
	t.check(thin.liquid_fill(Vector3i(1, 1, 1)).is_empty(), "liquid: a window leaks")
	thin.place_piece("wall", "wood", Vector3(0, 1, 1), PI / 2)
	t.check(thin.liquid_fill(Vector3i(1, 1, 1)).size() == 32, "liquid: a wall piece plugs it")

	var pit := BuildWorld.new()
	pit.brush_terrain(Terrain.BrushOp.LOWER, 0, 0, 4, 2)
	pit.end_terrain_stroke()
	var lake := pit.liquid_fill(Vector3i(0, -2, 0))
	t.check(lake.size() > 30 and lake.size() < 1000, "liquid: a dug pond fills to its banks (%d)" % lake.size())

	var file := BuildingExport.BuildingFile.new()
	file.name = "Tub"
	file.world = w
	var plain := BuildingExport.to_json(file)
	t.check(plain.world.liquids.size() == 1 and not plain.has("hazards"), "liquid: water exports without a hazard")
	w.reskin_liquid(NodeKey.cell(0, 1, 0), 1)
	var text := BuildingExport.export_text(file)
	var back := BuildingExport.parse(text)
	t.check(back.error == "" and TestRun.canon(BuildingExport.to_json(back)) == TestRun.canon(JsonText.parse(text)), "liquid: a building file round-trips")
	t.check(BuildingExport.to_json(back).hazards[0].harm == "fire", "liquid: lava is a hazard in the file")
	back.world.reskin_liquid(NodeKey.cell(0, 1, 0), 0)
	t.check(not BuildingExport.to_json(back).has("hazards"), "liquid: old hazards don't linger after a reskin")
	t.check(not _tub().serialize().has("liquids"), "liquid: saves without any are unchanged")


static func _blueprint(t: TestRun) -> void:
	var w := _tub()
	w.pour_liquid(w.liquid_fill(Vector3i(1, 1, 1)), 0)
	w.pour_liquid([NodeKey.cell(0, 1, 2)], 2)
	w.pour_liquid([NodeKey.cell(20, 0, 20)], 1)
	var b := Blueprint.parse(Blueprint.make(w, w.mats.keys(), "Tub").to_text())
	var into := BuildWorld.new()
	into.stamp(b.turn(1), Vector3i(10, 0, 0))
	var acid := into.liquids.cells.keys().filter(func(k: int) -> bool: return into.liquids.cells[k] == 2)
	t.check(into.liquids.cells.size() == 16 and acid == [NodeKey.cell(6, 1, 1)], "liquid: a blueprint takes its liquid along and turns it")
	into.undo()
	t.check(into.liquids.is_empty() and into.mats.is_empty(), "liquid: a stamp with liquid is one undo step")


static func _walk(t: TestRun) -> void:
	# A corridor with a channel across it, 2 cells wide and one deep.
	var w := BuildWorld.new()
	var floor_keys := []
	var channel := []
	for x in 20:
		for z in 6:
			floor_keys.append(NodeKey.cell(x, 0, z))
			if x in [9, 10]:
				channel.append(NodeKey.cell(x, 1, z))
			else:
				floor_keys.append(NodeKey.cell(x, 1, z))
			if z in [0, 5]:
				for y in range(2, 7):
					floor_keys.append(NodeKey.cell(x, y, z))
	w.place(floor_keys, "stone")
	var from := Vector3(1.5, 1, 1.5)
	var to := Vector3(8.5, 1, 1.5)
	w.pour_liquid(channel, 0)
	t.check(_can_walk(w, from, to), "liquid: walkers wade through a shallow channel")
	w.reskin_liquid(channel[0], 1)
	t.check(not _can_walk(w, from, to), "liquid: walkers don't cross lava")
	w.place([NodeKey.cell(9, 1, 2), NodeKey.cell(9, 1, 3), NodeKey.cell(10, 1, 2), NodeKey.cell(10, 1, 3)], "stone")
	t.check(_can_walk(w, from, to), "liquid: walkers take a causeway over lava")


static func _can_walk(w: BuildWorld, from: Vector3, to: Vector3) -> bool:
	var nav := NavGrid.of(w, [from, to])
	return nav.ways_from(nav.nearest(from, 0.4)).reaches(nav.nearest(to, 0.4))
