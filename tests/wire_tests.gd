## Wire tiles: what they join by touch, for power and for signals.
extends RefCounted


static func run(t: TestRun) -> void:
	_touches(t)
	_power(t)
	_signals(t)
	_keeps(t)
	_rune_line(t)
	_scale(t)


## Tiles on the ground from cell x0 to x1.
static func _lay(w: BuildWorld, x0: int, x1: int, z := 0) -> void:
	w.place_all_decor(range(x0, x1 + 1).map(func(x: int) -> Dictionary:
		return Wires.entry(Vector3(x * 0.5 + 0.25, 0, z * 0.5 + 0.25), Vector3.UP)))


static func _runs(w: BuildWorld) -> int:
	return Wires.new(w.decor, w.links).runs.size()


static func _touches(t: TestRun) -> void:
	var w := BuildWorld.new()
	_lay(w, 0, 3)
	t.check(_runs(w) == 1, "wire: tiles in a row are one run")
	_lay(w, 4, 4, 1)
	t.check(_runs(w) == 2, "wire: not corner to corner")
	w.place(BuilderOps.wall_run_keys(0, 0, 4, 0, 0, 6, true), "wood")
	w.place_all_decor([Wires.entry(Vector3(0.75, 0.25, 0.075), Vector3.BACK), Wires.entry(Vector3(0.75, 0.75, 0.075), Vector3.BACK)])
	t.check(_runs(w) == 2, "wire: from the floor up a wall")
	w.place_all_decor([Wires.entry(Vector3(0.75, 0.75, -0.075), Vector3.FORWARD)])
	t.check(_runs(w) == 3, "wire: not through to the wall's other side")
	w.place(TestRun.block(0, 6, 0, 4, 7, 2), "wood")
	var top := Wires.entry(Vector3(0.75, 3, 0.25), Vector3.DOWN)
	t.check(w.mounted(top) and top.face == "ceiling" and is_equal_approx(DecorShape.bounds(top).end.y, 3), "wire: hangs flat under a ceiling")
	var before := w.decor.size()
	w.carve(BuilderOps.wall_run_keys(0, 0, 4, 0, 0, 6, true))
	t.check(w.decor.size() == before - 3, "wire: goes with its wall")


static func _power(t: TestRun) -> void:
	var w := BuildWorld.new()
	var battery := w.place_decor(MachineCatalog.part_json("elec_battery", Vector3(0.25, 0, 0.25), 0))
	var shock := w.place_decor(MachineCatalog.part_json("trap_shock", Vector3(4, 0, 0.5), 0))
	_lay(w, 1, 5)
	var s := ElectricSim.new(w.decor, Wires.new(w.decor, w.links).links)
	t.check(not s.live(shock), "wire: one tile short, no power")
	_lay(w, 6, 6)
	s = ElectricSim.new(w.decor, Wires.new(w.decor, w.links).links)
	t.check(s.live(shock) and s.net_of(battery) == s.net_of(shock), "wire: carries power by touch")
	var far := w.place_decor(MachineCatalog.part_json("trap_turret", Vector3(3, 0, 6), 0))
	t.check(w.cycle_link(w.decor[3].id, far) == "cable", "wire: a cable can leave from it")
	s = ElectricSim.new(w.decor, Wires.new(w.decor, w.links).links)
	t.check(s.live(far), "wire: and carries on")
	for normal: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.RIGHT]:
		var tile := Wires.entry(Vector3(2.25, 1.25, 3.25), normal)
		var end := ElectricSim.terminal(tile)
		t.check(DecorShape.bounds(tile).grow(0.02).has_point(end) and end.distance_to(Vector3(2.25, 1.25, 3.25)) < 0.05,
				"wire: a cable ends on a tile that faces %s (%s)" % [normal, end])


static func _signals(t: TestRun) -> void:
	var w := BuildWorld.new()
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(0.25, 0, 0.5), 0))
	var plate := w.place_decor(MachineCatalog.part_json("trap_shock", Vector3(1.5, 0, 1), 0))
	var door := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(4, 0, 0.5), 0))
	_lay(w, 0, 8)
	var make := func() -> LogicSim: return LogicSim.new(w, false, null, Wires.new(w.decor, w.links).links)
	var step := func(sim: LogicSim) -> void:
		for i in 60:
			sim.update(0.05)
	var sim: LogicSim = make.call()
	step.call(sim)
	t.check(sim.openness(door) == 0 and sim.switched_on(plate), "wire: a door waits for the lever, a shock floor needs no signal")
	sim.use(lever)
	step.call(sim)
	t.check(sim.openness(door) == 1, "wire: a lever opens the door at the other end")
	sim.use(lever)

	var other := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(4, 0, 6), 0))
	var gate := w.place_decor(MachineCatalog.part_json("logic_not", Vector3(2.25, 0, 0.5), 0))
	var tile: int = w.decor[3].id
	t.check(w.cycle_link(tile, gate) == "" and w.cycle_link(gate, other) == "", "wire: a link takes it into a gate")
	sim = make.call()
	step.call(sim)
	t.check(sim.openness(door) == 0 and sim.openness(other) == 1, "wire: a gate that only touches doesn't feed itself")
	t.check(w.cycle_link(tile, gate) == null and w.cycle_link(gate, tile) == "", "wire: or out of one")
	sim = make.call()
	step.call(sim)
	t.check(sim.openness(door) == 1, "wire: a gate's signal by link")


static func _keeps(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(TestRun.block(0, 0, 4, 10, 1, 5), "stone")
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(0.25, 0, 0.25), 0))
	_lay(w, 1, 8, 0)
	_lay(w, 8, 8, 1)
	var door := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(4.25, 0, 1), 0))
	w.cycle_link(lever, w.decor[2].id)
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(TestRun.canon(copy.serialize()) == TestRun.canon(w.serialize()) and copy.links.size() == 1, "wire: saved, with links to it")
	var turned := Blueprint.make(w, w.all_nodes(), "x")
	t.check(turned != null, "wire: in a blueprint")
	var file := BuildingExport.BuildingFile.new()
	file.world = w
	var works := MachineWorks.new()
	t.check(works.load_table(JsonText.parse(BuildingExport.export_text(file)).machines), "wire: exported")
	works.use(lever)
	for i in 90:
		works.step(1 / 30.0, [], [])
	t.check(works.sim.openness(door) == 1, "wire: works in the exported file")
	works.free()


static func _rune_line(t: TestRun) -> void:
	var w := BuildWorld.new()
	var battery := w.place_decor(MachineCatalog.part_json("elec_battery", Vector3(0.25, 0, 0.25), 0))
	var shock := w.place_decor(MachineCatalog.part_json("trap_shock", Vector3(4, 0, 0.5), 0))
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1.75, 0, 0.6), 0))
	var door := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(3, 0, 0.55), 0))
	_lay(w, 1, 2)
	for x in range(3, 7):
		w.place_all_decor([Wires.entry(Vector3(x * 0.5 + 0.25, 0, 0.25), Vector3.UP, Wires.RUNE)])
	var works := MachineWorks.new()
	works.set_up(w)
	works.use(lever)
	for i in 60:
		works.step(1 / 30.0, [], [])
	t.check(_runs(w) == 1 and works.power.live(shock) and works.power.net_of(battery) == works.power.net_of(shock), "rune line: joins wire and carries power")
	t.check(works.sim.openness(door) == 1, "rune line: carries a signal")
	var view := works.wire_view
	var line := range(view._tile_of.size()).filter(func(i: int) -> bool: return view._runes.has(view._tile_of[i]))
	t.check(view._runes.size() == 4 and line.all(func(i: int) -> bool: return is_equal_approx(view._at[i].basis.x.length(), WireView.STROKE)),
			"rune line: one thin line with its strokes")
	var straight: int = w.decor[-2].id
	w.place_all_decor([Wires.entry(Vector3(8.25, 0, 8.25), Vector3.UP, Wires.RUNE)])
	var lone: int = w.decor[-1].id
	works.set_up(w)
	view = works.wire_view
	t.check(view._through(straight, works.wires.boxes[straight].get_center(), Vector3.UP) == Vector3.RIGHT
			and view._through(lone, works.wires.boxes[lone].get_center(), Vector3.UP) == Vector3.ZERO, "rune line: the strokes follow the line, a knot stands where it has no way")
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(TestRun.canon(copy.serialize()) == TestRun.canon(w.serialize()), "rune line: saved")
	works.free()


static func _scale(t: TestRun) -> void:
	var w := BuildWorld.new()
	for z in 20:
		_lay(w, 0, 49, z * 2)
	var start := Time.get_ticks_usec()
	var wires := Wires.new(w.decor, w.links)
	var ms := (Time.get_ticks_usec() - start) / 1000.0
	print("PERF wires: 1,000 tiles joined in %.1f ms" % ms)
	t.check(wires.runs.size() == 20 and ms < 250, "wire: 500 m of it joins fast enough")
