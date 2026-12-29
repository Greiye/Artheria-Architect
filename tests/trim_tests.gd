class_name TrimTests
extends RefCounted
## Frames round openings, arches, corner stones and footings: drawn only, never saved.


static func run(t: TestRun) -> void:
	for block: bool in [false, true]:
		for axis in 2:
			_arch(t, block, axis)
		_house_parts(t, block)
	_frames(t)
	_none(t)
	_cost(t)


## The trims of a whole world as one mesh.
static func _trims(w: BuildWorld, hide_above := INF) -> MeshData:
	var m := MeshData.new()
	for chunk in w.chunks:
		Trims.add(m, w, chunk, hide_above)
	return m


## Heights of the lowest trim over a spot inside a box, looking along the wall's depth.
static func _in_box(m: MeshData, box: AABB) -> PackedVector3Array:
	var found := PackedVector3Array()
	for v in m.vertices:
		if box.has_point(v):
			found.append(v)
	return found


static func _arch(t: TestRun, block: bool, axis: int) -> void:
	var name := "trim (%s, along %s): " % ["block" if block else "thin", "xz"[axis]]
	var w := BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(-8, 0, 8, 0, 0, 6, not block) if axis == 0
			else BuilderOps.wall_run_keys(0, -8, 0, 8, 0, 6, not block), "stone")
	for i in range(-24, 25):
		var at := Vector2(0, i * 0.25) if axis == 0 else Vector2(i * 0.25, 0)
		w.brush_terrain(Terrain.BrushOp.PAINT, at.x, at.y, 1.8, 1, 0, 4)
	w.end_terrain_stroke()
	t.check(w.reactions.size() == 1 and w.reactions[0].site.kind == DoorwayFinder.Kind.ARCH, name + "there is an arch")
	if w.reactions.is_empty():
		return
	var before := TestRun.canon(w.serialize())
	var m := _trims(w)
	t.check(m.triangles() > 0 and TestRun.faces_out(m), name + "every face looks outward")
	var box: AABB = w.reactions[0].site.box()
	var middle := box.get_center()
	var low := 0
	var lowest_mid := INF
	for v in m.vertices:
		var off := absf(v.x - middle.x if axis == 0 else v.z - middle.z)
		if off < 0.05 and v.y > 1:
			lowest_mid = minf(lowest_mid, v.y)
		if off < box.size[axis * 2] / 2 - 0.01 and v.y > 1 and v.y < box.end.y - 0.2:
			low += 1
	t.check(low > 0 and lowest_mid > box.end.y - 0.05, name + "the top curves down to the sides and is full height in the middle")
	t.check(low == 0 or m.vertices.size() > 0 and _in_box(m, AABB(middle - Vector3(0.4, 0.9, 0.4), Vector3(0.8, 1.3, 0.8))).is_empty(),
			name + "nobody bumps into it")
	t.check(TestRun.canon(w.serialize()) == before, name + "the save doesn't know about it")
	w.toggle_plain(w.reactions[0])
	t.check(_in_box(_trims(w), AABB(Vector3(-1.5, 1, -1.5), Vector3(3, 3, 3))).is_empty(), name + "made plain, it is gone")


static func _house_parts(t: TestRun, block: bool) -> void:
	var name := "trim (%s house): " % ("block" if block else "thin")
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 0, 6, not block), "stone")
	var m := _trims(w)
	t.check(TestRun.faces_out(m), name + "every face looks outward")
	# Outside faces: x = +-3, z = 0 and 6, give or take the wall's thickness.
	var inside := _in_box(m, AABB(Vector3(-2.4, 0, 0.6), Vector3(4.8, 4, 4.8)))
	t.check(inside.is_empty(), name + "nothing shows indoors")
	t.check(not _in_box(m, AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 0.5, 1))).is_empty()
			or m.vertices.size() > 0 and _touches(m, Vector3(0, 0.1, 0)), name + "a footing runs along the ground")
	for corner: Vector2 in [Vector2(-3, 0), Vector2(3, 0), Vector2(-3, 6)] + ([] if block else [Vector2(3, 6)]):  # the Room tool leaves that corner of a block wall out
		t.check(_in_box(m, AABB(Vector3(corner.x - 0.7, 1, corner.y - 0.7), Vector3(1.4, 2.5, 1.4))).size() >= 16,
				name + "corner stones at %s" % corner)
	t.check(TestRun.heights([_trims(w, 1.5)]).y <= 1.5, name + "walls down leaves out the upper ones")
	w.carve(BuilderOps.wall_run_keys(-6, 0, 6, 0, 0, 6, not block))
	t.check(TestRun.faces_out(_trims(w)), name + "and with a side gone")
	w.replace_material(w.mats.keys(), "wood")
	m = _trims(w)
	t.check(m.triangles() > 0 and TestRun.heights([m]).y < 0.5, name + "timber gets a footing but no corner stones")


## Is a point on the ground covered by the bounds of a trim's triangle, near a wall?
static func _touches(m: MeshData, p: Vector3) -> bool:
	for i in range(0, m.indices.size(), 3):
		var box := AABB(m.vertices[m.indices[i]], Vector3.ZERO)
		box = box.expand(m.vertices[m.indices[i + 1]]).expand(m.vertices[m.indices[i + 2]])
		if box.grow(0.12).has_point(p):
			return true
	return false


static func _frames(t: TestRun) -> void:
	var w := ReactionTests._house(false, "wood")
	var plain := _trims(w).triangles()
	FrameTests._hang(w, "windowFrame", -0.5, 2)
	var one := _trims(w).triangles() - plain
	FrameTests._hang(w, "windowFrame", 0.5, 2)
	var joined := _trims(w).triangles() - plain
	t.check(one > 0 and TestRun.faces_out(_trims(w)), "trim: a frame round a window")
	w.toggle_plain(w.reactions[0])
	t.check(joined < _trims(w).triangles() - plain and joined < 2 * one, "trim: joined windows share one frame")
	w.carve([NodeKey.piece(1), NodeKey.piece(2)])
	t.check(_trims(w).triangles() == plain, "trim: no window, no frame")


static func _none(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 6, 1, 6), "stone")
	t.check(_trims(w).is_empty(), "trim: a bare floor has none")
	w = ReactionTests._house()
	var chunk: int = w.chunks.keys()[0]
	var with := MeshBuilder.build_chunk(w, chunk, INF, true).triangles()
	t.check(MeshBuilder.build_chunk(w, chunk).triangles() < with, "trim: drawn only when asked for")


static func _cost(t: TestRun) -> void:
	var w := BuildingExport.parse(TestRun.fixture("tavern")).world
	var sum := func(trims: bool) -> int: return w.chunks.keys().reduce(func(n: int, c: int) -> int:
		return n + MeshBuilder.build_chunk(w, c, INF, trims).triangles(), 0)
	var before: int = sum.call(false)
	var after: int = sum.call(true)
	t.check(after > before and after - before <= 928,  # a quarter of the 3,712 the plan was measured against
			"trim: few extra triangles on the tavern (%d, was %d)" % [after, before])
	print("  PERF trim: tavern shell %d triangles, %d without" % [after, before])
	print("  PERF trim: tavern, all chunks %.1f ms, " % TestRun.time(sum.bind(true)))
	print("  PERF trim: %.1f ms without" % TestRun.time(sum.bind(false)))
