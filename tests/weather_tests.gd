class_name WeatherTests
extends RefCounted
## Decay and overgrowth: where a brush reaches, strokes, undo and saves.

static func _wall(x: int, y: int, z: int, axis: int) -> int:
	return NodeKey.wall(x, y, z, axis)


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
		t.check(NodeKey.cell_of(NodeKey.cell(c.x, c.y, c.z)) == c, "weather: key round trip %s" % c)

	w.dab(D, front, Vector3.BACK, 1.25, 1.0, cells, walls)
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)).x == 1.0, "weather: the surface under the brush ages")
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)).y == 0.0, "weather: decay leaves growth alone")
	var leaked := w.levels.keys().filter(func(k: int) -> bool: return NodeKey.cell_of(k).z < 0)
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
	t.check(other.levels == { NodeKey.cell(1, 2, 3): 255 }, "weather: bad rows are skipped")

	for i in 3:
		w.dab(D, front, Vector3.BACK, 2.5, -1.0, cells, walls)
		w.dab(G, front, Vector3.BACK, 2.5, -1.0, cells, walls)
	w.end_stroke()
	t.check(w.level_at(Vector3(0.1, 1.6, 0.25)) == Vector2.ZERO, "weather: a negative brush cleans")
	t.check(w.end_stroke().is_empty(), "weather: no stroke, no undo step")

	cells[NodeKey.cell(3, 0, 5)] = true
	w.load_json([])
	w.dab(D, Vector3(1.75, 0.5, 2.75), Vector3.UP, 0.6, 1.0, cells, {})
	t.check(not w.levels.has(NodeKey.cell(3, -1, 5)), "weather: nothing goes down through a block")

	w.load_json([])
	var t0 := Time.get_ticks_usec()
	for i in 40:
		w.dab(D, Vector3(i * 0.3 - 5.0, 1.6, 0.075), Vector3.BACK, 2.5, 0.2, cells, walls)
	print("PERF weather: large dab %.2f ms" % ((Time.get_ticks_usec() - t0) / 40000.0))
	w.end_stroke()
	print("PERF weather: %d cells save as %d bytes" % [w.levels.size(), JSON.stringify(w.to_json()).length()])

	_in_world(t)


## Undo, saves and blueprints through BuildWorld.
static func _in_world(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(0, 0, 8, 6, 1, 6, true), "stone")
	var spot := Vector3(2.0, 1.5, 0.25)  # air inside, against the z = 0 wall
	w.brush_weather(Weathering.Channel.GROWTH, Vector3(2.0, 1.5, 0.075), Vector3.BACK, 1.25, 0.5)
	w.brush_weather(Weathering.Channel.GROWTH, Vector3(2.5, 1.5, 0.075), Vector3.BACK, 1.25, 0.5)
	w.end_weather_stroke()
	var painted := w.weathering.levels.duplicate()
	t.check(w.weathering.level_at(spot).y > 0.4, "weather: the brush paints the world")
	w.undo()
	t.check(w.weathering.is_empty() and not w.cells.is_empty(), "weather: a drag is one undo step")
	w.redo()
	t.check(w.weathering.levels == painted, "weather: redo in the world")

	var save: Dictionary = JsonText.parse(JsonText.stringify(w.serialize()))
	var again := BuildWorld.new()
	t.check(again.load_save(save) == "" and again.weathering.levels == painted, "weather: the save keeps it")
	t.check(not again.extra_fields.has("weather"), "weather: a known save field")
	t.check(not BuildWorld.new().serialize().has("weather"), "weather: clean buildings save as before")

	var room := w.structure_at(NodeKey.cell(2, 0, 2)).keys()
	var bp := Blueprint.parse(Blueprint.make(w, room, "Room").to_text())
	t.check(bp.world.weathering.levels.size() == painted.size(), "weather: a blueprint takes it along")
	for r in 4:
		var part := bp.turn(r)
		var by := Vector3i(40, 0, 40) - Vector3i(part.footprint.position.x, 0, part.footprint.position.y)
		w.stamp(part, by)
		var p := QuarterTurn.point(spot.x, spot.z, r)
		var at := Vector3(p.x, spot.y, p.y) + Vector3(by) * 0.5
		t.check(w.weathering.level_at(at) == w.weathering.level_at(spot), "weather: stamped at turn %d" % r)
		w.undo()
		t.check(w.weathering.levels == painted, "weather: undoing the stamp takes it off")
