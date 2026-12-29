class_name LiquidTests
extends RefCounted
## Liquids and LiquidMesh. `t` needs one method: check(ok: bool, name: String).


## Solid cells from a set of keys, with ground below y = 0.
static func _passes(solid: Dictionary) -> Callable:
	return func(k: int, dir: int) -> bool:
		var n := k + Liquids.STEPS[dir]
		return not solid.has(n) and Liquids.cell_of(n).y >= 0


## A basin with a 1-cell rim: inside is w x d cells and h deep.
static func _basin(w: int, d: int, h: int) -> Dictionary:
	var solid := {}
	for x in range(-1, w + 1):
		for z in range(-1, d + 1):
			for y in h:
				if x < 0 or z < 0 or x == w or z == d:
					solid[Liquids.key(x, y, z)] = true
	return solid


static func run(t: Object) -> void:
	_keys(t)
	_fill(t)
	_edits(t)
	_save(t)
	_queries(t)
	_mesh(t)


static func _keys(t: Object) -> void:
	var ok := true
	for c: Vector3i in [Vector3i.ZERO, Vector3i(-1023, -127, -1023), Vector3i(1022, 382, 1022), Vector3i(-7, 3, 12)]:
		ok = ok and Liquids.cell_of(Liquids.key(c.x, c.y, c.z)) == c
	t.check(ok, "liquid: keys unpack to the same cell")
	var k := Liquids.key(-1, 4, -1)
	t.check(Liquids.cell_of(k + Liquids.STEPS[0]) == Vector3i(0, 4, -1)
		and Liquids.cell_of(k + Liquids.STEPS[2]) == Vector3i(-1, 4, 0)
		and Liquids.cell_of(k + Liquids.STEPS[4]) == Vector3i(-1, 5, -1), "liquid: steps reach the neighbours")
	t.check(Liquids.chunk_of(k) == Vector2i(-1, -1), "liquid: negative cells get their own chunk")


static func _fill(t: Object) -> void:
	var l := Liquids.new()
	var solid := _basin(4, 3, 3)
	t.check(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)).size() == 24, "liquid: a fill stops at the clicked level")
	t.check(l.fill_keys(Vector3i(1, 3, 1), _passes(solid)).is_empty(), "liquid: over the rim it runs out, so nothing is filled")
	solid.erase(Liquids.key(4, 0, 1))
	t.check(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)).is_empty(), "liquid: a hole in the side leaks")
	# Two shafts joined at the bottom: filling one brings the other up to level.
	var u := {}
	for y in 4:
		for x in range(-1, 4):
			for z in range(-1, 2):
				var inside := z == 0 and (x == 0 or x == 2 or (x == 1 and y == 0))
				if not inside:
					u[Liquids.key(x, y, z)] = true
	var got := l.fill_keys(Vector3i(0, 2, 0), _passes(u))
	t.check(got.size() == 7 and got.has(Liquids.key(2, 2, 0)) and not got.has(Liquids.key(2, 3, 0)),
		"liquid: joined shafts fill to one level")


static func _edits(t: Object) -> void:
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
	l.edit([Liquids.key(63, 0, 5)], 0, {})
	t.check(l.dirty.has(Vector2i(0, 0)) and l.dirty.has(Vector2i(1, 0)), "liquid: an edit at a chunk border redraws both")
	t.check(not l.edit([Liquids.key(-1024, 0, 0)], 0, {}), "liquid: cells outside the grid are refused")


static func _save(t: Object) -> void:
	var l := Liquids.new()
	var solid := _basin(20, 20, 2)
	l.edit(l.fill_keys(Vector3i(5, 1, 5), _passes(solid)), 1, {})
	l.edit([Liquids.key(-9, 2, -9), Liquids.key(-9, 3, -9)], 2, {})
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
	w.edit([Liquids.key(0, 0, 0)], 0, {})
	t.check(w.hazards().is_empty(), "liquid: water is no hazard")


static func _queries(t: Object) -> void:
	var l := Liquids.new()
	for y in 4:
		l.edit([Liquids.key(0, y, 0)], 0, {})
	l.edit([Liquids.key(4, 0, 0), Liquids.key(4, 1, 0)], 0, {})
	l.edit([Liquids.key(8, 0, 0)], 1, {})
	var walls := l.no_walk_boxes()
	t.check(walls.size() == 2 and walls.any(func(b: AABB) -> bool: return b.size.is_equal_approx(Vector3(0.5, 2, 0.5)))
		and not walls.any(func(b: AABB) -> bool: return b.has_point(Vector3(2.2, 0.2, 0.2))),
		"liquid: walkers wade 1 m of water, not 2 m, and never lava")
	var down := l.raycast(Vector3(4.2, 5, 0.2), Vector3.DOWN, 100)
	t.check(down.get("key", -1) == Liquids.key(8, 0, 0) and is_equal_approx(down.t, 5 - Liquids.SURFACE),
		"liquid: a ray down hits the surface")
	t.check(l.raycast(Vector3(-5, 1.96, 0.2), Vector3.RIGHT, 100).is_empty(), "liquid: a ray through the gap over the surface misses")
	var side := l.raycast(Vector3(-5, 0.2, 0.2), Vector3.RIGHT, 100)
	t.check(side.get("key", -1) == Liquids.key(0, 0, 0) and is_equal_approx(side.t, 5), "liquid: a ray from the side hits the block")
	t.check(l.raycast(Vector3(4.2, 5, 0.2), Vector3.DOWN, 2).is_empty(), "liquid: a ray stops at its length")
	var inside := l.touching(Vector3(4.2, 0, 0.2), 1.7)
	t.check(inside.get("skin", -1) == 1 and is_equal_approx(inside.depth, Liquids.SURFACE), "liquid: a body knows it stands in lava")
	t.check(l.touching(Vector3(4.2, 0.45, 0.2), 1.7).is_empty(), "liquid: standing above the surface is dry")


static func _mesh(t: Object) -> void:
	var l := Liquids.new()
	var solid := _basin(6, 5, 2)
	l.edit(l.fill_keys(Vector3i(1, 1, 1), _passes(solid)), 0, {})
	var s: LiquidMesh.Surface = LiquidMesh.build(l, Vector2i.ZERO, _passes(solid))[0]
	t.check(s.verts.size() == 4, "liquid: a full basin is one quad")
	t.check(is_equal_approx(s.verts[0].y, 0.5 + Liquids.SURFACE), "liquid: the surface sits below the rim")
	var free := Liquids.new()
	free.edit([Liquids.key(0, 1, 0), Liquids.key(1, 1, 0)], 1, {})
	s = LiquidMesh.build(free, Vector2i.ZERO, _passes({}))[1]
	t.check(s.verts.size() == 24, "liquid: a free-standing bar is six quads")
	var wound := true
	for i in range(0, s.indices.size(), 3):
		var a := s.verts[s.indices[i]]
		var n := (s.verts[s.indices[i + 1]] - a).cross(s.verts[s.indices[i + 2]] - a)
		wound = wound and n.dot(s.normals[s.indices[i]]) < 0 # clockwise from outside
	t.check(wound, "liquid: triangles face outwards in Godot")
	var step := Liquids.new() # a tall column beside a short one
	step.edit([Liquids.key(0, 1, 0), Liquids.key(0, 2, 0), Liquids.key(1, 1, 0)], 0, {})
	var area := 0.0
	s = LiquidMesh.build(step, Vector2i.ZERO, _passes({}))[0]
	for i in range(0, s.verts.size(), 4):
		if s.normals[i] == Vector3.RIGHT:
			area += (s.verts[i + 1] - s.verts[i]).length() * (s.verts[i + 2] - s.verts[i + 1]).length()
	t.check(is_equal_approx(area, 0.5 * (Liquids.SURFACE * 2 + 0.5 - Liquids.SURFACE)), "liquid: no gap or overlap where levels differ")
	var mix := Liquids.new()
	mix.edit([Liquids.key(0, 0, 0)], 0, {})
	mix.edit([Liquids.key(1, 0, 0)], 1, {})
	var parts := LiquidMesh.build(mix, Vector2i.ZERO, _passes({}))
	var shared := 0
	for skin: int in parts:
		var q: LiquidMesh.Surface = parts[skin]
		for i in range(0, q.verts.size(), 4):
			if absf(q.normals[i].x) == 1 and is_equal_approx(q.verts[i].x, 0.5):
				shared += 1
	t.check(shared == 1, "liquid: two skins side by side share one face")
