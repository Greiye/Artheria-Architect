## The build budget: what counts, what joins up, and that the table of machine parts
## matches what MachineWorks really builds.
extends RefCounted


static func run(t: TestRun) -> void:
	_blocks(t)
	_parts(t)
	_machines(t)
	_follows_edits(t)


static func _of(w: BuildWorld) -> Budget:
	var b := Budget.new()
	b.sync(w)
	return b


static func _blocks(t: TestRun) -> void:
	var w := BuildWorld.new()
	t.check(_of(w).total == 0, "budget: empty is free")
	w.place(TestRun.block(0, 0, 0, 10, 6, 1), "stone")
	t.check(_of(w).total == 1 + Budget.COLOUR, "budget: a plain block wall is one box, one colour")
	w.paint([NodeKey.cell(4, 2, 0)], "#ff0000")
	var b := _of(w)
	t.check(b.parts["Colours"] == 2 * Budget.COLOUR and b.parts["Blocks and walls"] == 5,
			"budget: paint splits it and adds a colour (%s)" % [b.parts])

	w = BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(0, 0, 8, 0, 0, 6, true) + BuilderOps.wall_run_keys(0, 0, 0, 8, 0, 6, true), "wood")
	t.check(_of(w).parts["Blocks and walls"] == 2, "budget: two thin walls at a corner are two boxes")

	w = BuildWorld.new()
	w.place(TestRun.block(0, 0, 0, 12, 6, 12), "stone")
	var bare := _of(w).total
	w.place_roof(w.roof_over(w.cells.keys(), false, 45, "thatch"))
	b = _of(w)
	t.check(b.parts["Smooth roofs"] > 0 and b.total == bare + b.parts["Smooth roofs"] + Budget.COLOUR,
			"budget: a smooth roof counts (%s)" % [b.parts])

	# Delver's own joining gives 120 for this file; chunk borders cut a few boxes more.
	var tavern := BuildingExport.parse(TestRun.fixture("tavern")).world
	b = Budget.new()
	var ms := TestRun.time(b.sync.bind(tavern))
	tavern.dirty_chunks.clear()
	print("PERF budget: tavern %d points, counted in %.1f ms, %.2f ms when no block changed" % [
			b.total, ms, TestRun.time(b.sync.bind(tavern))])
	t.check(b.parts["Blocks and walls"] in range(120, 160), "budget: joins blocks about as Delver does")
	t.check(not b.is_over(), "budget: the tavern fits")


static func _parts(t: TestRun) -> void:
	for id: String in BuilderCatalog.decor:
		if Budget.of_decor(id) < 1:
			t.check(false, "budget: %s has points" % id)
	t.check(Budget.of_decor("no-such-thing") == Budget.UNKNOWN, "budget: unknown decor counts")
	t.check(Budget.of_piece("stairs") > Budget.of_piece("beam"), "budget: stairs are more than a beam")


static func _machines(t: TestRun) -> void:
	var wrong := []
	var none := _meshes(BuildWorld.new())
	for id in MachineCatalog.parts:
		var w := BuildWorld.new()
		w.decor = [MachineCatalog.part_json(id, Vector3.ZERO, 0).merged({"id": 1})]
		var real := _meshes(w) - none
		if absi(Budget.of_decor(id) / Budget.MESH - real) > 2:
			wrong.append("%s has %d" % [id, real])
	t.check(wrong.is_empty(), "budget: MESHES_OF matches the parts %s" % [wrong])


static func _meshes(w: BuildWorld) -> int:
	var works := MachineWorks.new()
	works.set_up(w)
	var n := works.find_children("*", "GeometryInstance3D", true, false).filter(
			func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	works.free()
	return n


static func _follows_edits(t: TestRun) -> void:
	var w := BuildWorld.new()
	var b := Budget.new()
	var same := func() -> bool:
		b.sync(w)
		w.dirty_chunks.clear()  # as the renderer does
		return b.parts == _of(w).parts
	var ok := []
	w.place(TestRun.block(-4, 0, -4, 70, 3, 2), "stone")  # over three chunks
	ok.append(same.call())
	w.carve([NodeKey.cell(3, 1, 0), NodeKey.cell(65, 2, 0)])
	ok.append(same.call())
	w.paint([NodeKey.cell(10, 0, 0)], "#336699")
	ok.append(same.call())
	w.undo()
	ok.append(same.call())
	w.carve(w.cells.keys())
	ok.append(same.call() and b.total == 0)
	t.check(not false in ok, "budget: counting only changed chunks gives the same %s" % [ok])
