class_name WeatherTests
extends RefCounted
## Decay and overgrowth: where a brush reaches, strokes, undo and saves.

static func _wall(x: int, y: int, z: int, axis: int) -> int:
	return -(Weathering.key(x, y, z) * 2 + axis + 1)


static func run(t: TestRun) -> void:
	var cells := {}
	var walls := {}
	for x in range(-10, 10):
		for y in 8:
			walls[_wall(x, y, 0, 0)] = true # thin wall along x at z = 0
	var w := Weathering.new()
	var front := Vector3(0.1, 1.6, 0.075)
	const D := Weathering.Channel.DECAY
	const G := Weathering.Channel.GROWTH

	for c: Vector3i in [Vector3i(0, 0, 0), Vector3i(-7, -3, 12), Vector3i(-1000, 300, 900)]:
		t.check(Weathering.cell_of(Weathering.key(c.x, c.y, c.z)) == c, "weather: key round trip %s" % c)

	w.dab(D, front, Vector3.BACK, 1.25, 1.0, cells, walls)
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)).x == 1.0, "weather: the surface under the brush ages")
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)).y == 0.0, "weather: decay leaves growth alone")
	var leaked := w.levels.keys().filter(func(k: int) -> bool: return Weathering.cell_of(k).z < 0)
	t.check(leaked.is_empty(), "weather: nothing goes through a thin wall")
	var edits := w.end_stroke()
	t.check(edits.size() == w.levels.size() and edits.size() > 20, "weather: the stroke lists every changed cell")

	var after := w.levels.duplicate()
	w.apply(edits, false)
	t.check(w.is_empty(), "weather: undo clears the stroke")
	w.apply(edits, true)
	t.check(w.levels == after, "weather: redo puts it back")

	w.dab(G, front, Vector3.BACK, 0.6, 0.3, cells, walls)
	w.dab(G, front, Vector3.BACK, 0.6, 0.3, cells, walls)
	w.end_stroke()
	t.check(absf(w.level_at(Vector3(0.1, 1.6, 0.25)).y - 0.6) < 0.04, "weather: dabs add up")
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)).x == 1.0, "weather: growth leaves decay alone")

	var other := Weathering.new()
	other.load_json(JSON.parse_string(JSON.stringify(w.to_json())))
	t.check(other.levels == w.levels, "weather: save and load give the same levels")
	other.load_json([[0, 0, 0], "x", [0, 0, 0, "zz"], [1, 2, 3, "f0"]])
	t.check(other.levels == { Weathering.key(1, 2, 3): 255 }, "weather: bad rows are skipped")

	for i in 3:
		w.dab(D, front, Vector3.BACK, 2.5, -1.0, cells, walls)
		w.dab(G, front, Vector3.BACK, 2.5, -1.0, cells, walls)
	w.end_stroke()
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)) == Vector2.ZERO, "weather: a negative brush cleans")
	t.check(w.end_stroke().is_empty(), "weather: no stroke, no undo step")

	cells[Weathering.key(3, 0, 5)] = true
	w.load_json([])
	w.dab(D, Vector3(1.75, 0.5, 2.75), Vector3.UP, 0.6, 1.0, cells, {})
	t.check(not w.levels.has(Weathering.key(3, -1, 5)), "weather: nothing goes down through a block")

	w.load_json([])
	var t0 := Time.get_ticks_usec()
	for i in 40:
		w.dab(D, Vector3(i * 0.3 - 5.0, 1.6, 0.075), Vector3.BACK, 2.5, 0.2, cells, walls)
	print("PERF weather: large dab %.2f ms" % ((Time.get_ticks_usec() - t0) / 40000.0))
	w.end_stroke()
	print("PERF weather: %d cells save as %d bytes" % [w.levels.size(), JSON.stringify(w.to_json()).length()])
