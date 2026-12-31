## Buttresses hold up higher walls, flying arches carry support across a gap.
extends RefCounted


static func run(t: TestRun) -> void:
	_buttress(t)
	_foot(t)
	_arch(t)
	_shapes(t)
	_saves(t)


static func _column(w: BuildWorld, high: int, x := 0, mat := "stone") -> int:
	for y in high:
		w.place([NodeKey.cell(x, y, 0)], mat)
	return w.cells.size()


## With its back to the +z side of the column at x = 0. A metre of it on the ground.
static func _put(w: BuildWorld, y: float, tall: float, mat := "stone") -> int:
	return w.place_piece("buttress", mat, Vector3(0.25, y + tall / 2, 0.5 + 0.75), 0, 0, 0, Vector3(1, tall, 1.5))


## The same support as when it is all worked out again.
static func _steady(w: BuildWorld) -> bool:
	var was := w.support.duplicate()
	w.recompute()
	return was.size() == w.support.size() and was.keys().all(func(k: int) -> bool: return absf(was[k] - w.support[k]) < 1e-6)


static func _buttress(t: TestRun) -> void:
	for mat: String in ["stone", "brick", "plaster", "marble"]:
		var plain := BuildWorld.new()
		var alone := _column(plain, 60, 0, mat)
		var w := BuildWorld.new()
		_column(w, 10, 0, mat)
		var id := _put(w, 0, 4, mat)
		for y in range(10, 60):
			w.place([NodeKey.cell(0, y, 0)], mat)
		var held := w.cells.size()
		t.check(held >= alone + 6 and held <= alone + 8, "buttress: a %s wall goes from %.1f to %.1f m" % [mat, alone / 2.0, held / 2.0])
		t.check(_steady(w), "buttress: %s support is the same worked out afresh" % mat)
		w.carve([NodeKey.piece(id)])
		t.check(w.cells.size() == alone and _steady(w), "buttress: without it the top of the %s wall falls" % mat)


## One that hangs on the wall is no help.
static func _foot(t: TestRun) -> void:
	var w := BuildWorld.new()
	_column(w, 29)
	var top := NodeKey.cell(0, 28, 0)
	var before := w.support[top]
	var id := _put(w, 6, 4)
	t.check(id > 0 and w.support[top] <= before + 1e-6, "buttress: only helps from its foot (%d, %.0f to %.0f)" % [id, before, w.support[top]])
	_put(w, 0, 6)
	t.check(w.support[top] > before + 400, "buttress: until another one carries it")


static func _arch(t: TestRun) -> void:
	for span in Braces.SPANS:
		var w := BuildWorld.new()
		var high := int(span * Braces.RISE * 2)
		_column(w, 3)
		var id := w.place_piece("arch%d" % span, "stone", Vector3(span / 2.0, 1.5 + span * Braces.RISE / 2, 0.25))
		t.check(id > 0, "arch %d m: stands on its pier" % span)
		var beyond := NodeKey.cell(span * 2, 2 + high, 0)
		w.place([beyond], "stone")
		t.check(w.has(beyond), "arch %d m: holds what is at its far end" % span)
		var on_top := range(0, span * 2).map(func(x: int) -> int: return NodeKey.cell(x, 3 + high, 0))
		w.place(on_top, "stone")
		t.check(on_top.all(w.has), "arch %d m: and what lies on it" % span)
		w.place([NodeKey.cell(span * 2 - 2, 3, 0)], "stone")
		t.check(not w.has(NodeKey.cell(span * 2 - 2, 3, 0)), "arch %d m: but nothing in the corner under it" % span)
		t.check(_steady(w), "arch %d m: support is the same worked out afresh" % span)
		w.carve([NodeKey.cell(0, 0, 0)])
		t.check(w.mats.is_empty(), "arch %d m: it all falls with the pier" % span)
	var flat := BuildWorld.new()
	_column(flat, 3)
	for x in range(1, 12):
		flat.place([NodeKey.cell(x, 2, 0)], "stone")
	t.check(flat.cells.size() - 3 < 4, "arch: flat stone reaches %.1f m" % ((flat.cells.size() - 3) / 2.0))
	var far := BuildWorld.new()
	_column(far, 3)
	var many := 0
	while many < 9 and far.place_piece("arch4", "stone", Vector3(2 + many * 4, 1.5 + many * 3 + 1.5, 0.25)) > 0:
		many += 1
	t.check(many in [1, 2, 3], "arch: a row of them needs a pier now and then (%d)" % many)


static func _shapes(t: TestRun) -> void:
	for tall: float in [0.5, 1, 4, 10]:
		var size := Vector3(1, tall, 1.5)
		t.check(Braces.buttress_boxes(size).all(func(b: AABB) -> bool:
			return b.size.y > 0 and AABB(-size / 2, size).grow(0.001).encloses(b)), "buttress: fits its size at %.1f m" % tall)
	for span in Braces.SPANS:
		var def := Catalog.pieces["arch%d" % span]
		var whole := AABB(-def.size / 2, def.size).grow(0.12)
		t.check(def.solids.all(func(s: Array) -> bool: return whole.encloses(AABB(s[0] - s[1] / 2, s[1]))), "arch %d m: fits its size" % span)


static func _saves(t: TestRun) -> void:
	var w := BuildWorld.new()
	_column(w, 12)
	_put(w, 0, 5.5)
	w.place_piece("arch4", "stone", Vector3(-2, 4.5, 0.25))
	var back := BuildWorld.new()
	back.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(back.pieces.size() == 2 and back.pieces[1].size.y == 5.5 and back.serialize().pieces == w.serialize().pieces, "braces: are saved")
	for row: Array in w.serialize().pieces:
		t.check(row[-1].parts.size() > 4 and row[-1].solids.size() > 4, "braces: carry their boxes for the games")
	for r in 4:
		var turned := Blueprint.make(w, w.all_nodes(), "x").turn(r)
		var there := BuildWorld.new()
		t.check(there.stamp(turned, Vector3i(3, 0, 3)).is_empty() and there.pieces.size() == 2, "braces: stand in a blueprint, turned %d" % r)
