## Pipes, valves, pumps, casks, and the pools they reach.
extends RefCounted


class Rig:
	var w := BuildWorld.new()
	var sim: FlowSim
	var turning: RotationSim
	var logic: LogicSim
	var basins: Basins

	func pipe(from: Vector3i, to: Vector3i) -> void:
		var cell := from
		while true:
			part("flow_pipe", cell)
			if cell == to:
				return
			cell += (to - cell).sign()

	func part(type: String, cell: Vector3i) -> int:
		return w.place_decor(FlowParts.json(type, FlowParts.middle(cell)))

	## low: its lowest corner cell.
	func cask(low: Vector3i, holds := "") -> int:
		var id := w.place_decor(FlowParts.json("flow_cask", Vector3(low + Vector3i.ONE) * 0.5))
		if holds != "":
			w.set_decor_field(id, "holds", holds)
		return id

	## A pump that a windmill turns.
	func pump(cell: Vector3i) -> int:
		w.place_decor(RotationParts.json("mech_windmill", FlowParts.middle(cell + Vector3i(0, 0, 2)), Vector3.BACK))
		return w.place_decor(RotationParts.json("mech_pump", FlowParts.middle(cell), Vector3.BACK))

	## A stone box with room for size cells inside, open at the top.
	func basin(at: Vector3i, size: Vector3i) -> void:
		var keys := TestRun.block(at.x - 1, at.y - 1, at.z - 1, at.x + size.x + 1, at.y + size.y, at.z + size.z + 1)
		w.place(keys, "stone")
		w.carve(TestRun.block(at.x, at.y, at.z, at.x + size.x, at.y + size.y, at.z + size.z))

	func start() -> void:
		logic = LogicSim.new(w)
		turning = RotationSim.new(w.decor, w.links)
		sim = FlowSim.new(w.decor, w)
		basins = Basins.new(w)
		sim.start(basins.find)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			turning.update(1 / 60.0, logic)
			sim.update(1 / 60.0, turning, logic)
			logic.update(1 / 60.0)

	func pool() -> Vessel:
		return basins.layers.keys()[0]


static func run(t: TestRun) -> void:
	_kinds(t)
	_vessel(t)
	_placing(t)
	_down(t)
	_bends(t)
	_pumps(t)
	_mixing(t)
	_valves(t)
	_pools(t)
	_edits(t)
	_scene(t)
	_cost(t)


static func near(a: float, b: float, by := 0.01) -> bool:
	return absf(a - b) <= by


static func _kinds(t: TestRun) -> void:
	var known := Liquids.SKINS.all(func(s: Dictionary) -> bool:
		return FlowSim.KINDS.has(s.id) and not FlowSim.KINDS[s.id].goods and FlowSim.KINDS[s.id].color == s.color)
	t.check(known, "flow: pipes know every liquid block, by the same id and colour")


static func _vessel(t: TestRun) -> void:
	var v := Vessel.new(0, [0.5, 1.0], [1.0, 3.0])
	t.check(v.put("water", 1.0) == 1.0 and near(v.level(), 0.5), "vessel: the narrow layer fills first")
	v.put("water", 1.5)
	t.check(near(v.level(), 0.75) and near(v.volume_below(0.75), 2.5), "vessel: the wide layer rises slower")
	t.check(near(v.put("water", 9), 1.5) and not v.accepts("water"), "vessel: takes no more than fits")
	t.check(not Vessel.new(0, [1.0], [1.0]).accepts("grain"), "vessel: a pool takes no goods")
	v.take(9)
	t.check(v.kind == "" and v.accepts("lava"), "vessel: once empty it takes another kind")


static func _placing(t: TestRun) -> void:
	var floor_pipe := FlowParts.place("flow_pipe", Vector3(1.1, 0, 0.3), Vector3.UP)
	t.check(FlowParts.cells_of(floor_pipe) == [Vector3i(2, 0, 0)], "flow: a pipe stands in the cell on the floor")
	var side := FlowParts.place("flow_pipe", Vector3(1.0, 0.3, 0.3), Vector3.LEFT)
	t.check(FlowParts.cells_of(side) == [Vector3i(1, 0, 0)], "flow: and in front of a wall")
	for n: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		var box := PartShape.saved_bounds(FlowParts.place("flow_cask", Vector3(2, 3, 2), n))
		var axis := n.abs().max_axis_index()
		var face := box.position[axis] if n[axis] > 0 else box.end[axis]
		t.check(near(face, [2, 3, 2][axis]) and box.position.is_equal_approx(box.position.snapped(Vector3.ONE * 0.5)),
				"flow: a cask sits flush on face %s, on the grid" % n)
	var r := Rig.new()
	r.pipe(Vector3i(0, 0, 0), Vector3i(0, 6, 0))
	r.pipe(Vector3i(1, 6, 0), Vector3i(4, 6, 0))
	t.check(r.w.mounted(FlowParts.json("flow_pipe", FlowParts.middle(Vector3i(5, 6, 0))))
			and not r.w.mounted(FlowParts.json("flow_pipe", FlowParts.middle(Vector3i(9, 6, 0)))), "flow: pipes hang on to pipes")
	t.check(RotationParts.place("mech_pump", Vector3.ZERO, Vector3.UP, 2).is_empty(), "flow: a pump's axle is level")


static func _down(t: TestRun) -> void:
	var r := Rig.new()
	var high := r.cask(Vector3i(0, 4, 0), "water")
	r.pipe(Vector3i(0, 3, 0), Vector3i(0, 2, 0))
	var low := r.cask(Vector3i(0, 0, 0))
	r.start()
	t.check(r.logic.signal_of(low) == false, "cask: sends nothing while empty")
	r.run(20)
	t.check(near(r.sim.cask(low).volume, 1) and near(r.sim.cask(high).volume, 0), "flow: a cask runs down into the one below")
	t.check(r.logic.signal_of(low) and not r.logic.signal_of(high), "cask: sends a signal while full")
	var ticks := r.sim.ticks
	r.run(5)
	t.check(r.sim.ticks == ticks, "flow: sleeps once everything is still")
	r.sim.stop()
	t.check(r.sim.cask(high).volume == 1 and r.sim.cask(low).volume == 0, "flow: stop puts everything back")

	r = Rig.new()
	var a := r.cask(Vector3i(0, 0, 0), "ore")
	r.part("flow_pipe", Vector3i(2, 0, 0))
	var b := r.cask(Vector3i(3, 0, 0))
	r.start()
	r.run(30)
	t.check(near(r.sim.cask(a).volume, 0.5, 0.02) and near(r.sim.total(), 1), "flow: side by side they end level")


static func _bends(t: TestRun) -> void:
	var r := Rig.new()
	r.cask(Vector3i(0, 4, 0), "water")
	r.pipe(Vector3i(0, 6, 0), Vector3i(3, 6, 0))
	r.pipe(Vector3i(3, 5, 0), Vector3i(3, 2, 0))
	var low := r.cask(Vector3i(3, 0, 0))
	r.start()
	r.run(10)
	t.check(r.sim.cask(low).volume == 0, "flow: nothing climbs over a bend by itself")


static func _pumps(t: TestRun) -> void:
	var r := Rig.new()
	var low := r.cask(Vector3i(0, 0, 0), "grain")
	var pump := r.pump(Vector3i(0, 2, 0))
	r.pipe(Vector3i(0, 3, 0), Vector3i(0, 9, 0))
	r.pipe(Vector3i(1, 9, 0), Vector3i(3, 9, 0))
	r.pipe(Vector3i(3, 8, 0), Vector3i(3, 6, 0))
	var high := r.cask(Vector3i(3, 4, 0))
	r.start()
	r.run(1)
	var rate := FlowSim.PUMP_RATE * absf(r.turning.speed_of(pump))
	t.check(near(r.sim.cask(low).volume, 1 - rate, 0.03) and rate > 0, "pump: moves by the speed of its shaft")
	r.run(20)
	t.check(near(r.sim.cask(high).volume, 1, 0.02) and near(r.sim.total(), 1), "pump: lifts it all, over the bend, and loses nothing")

	r.w.set_decor_field(pump, "inv", true)
	r.start()
	r.run(2)
	t.check(r.sim.cask(low).volume == 1, "pump: set to go down, it lifts nothing")

	r = Rig.new()
	low = r.cask(Vector3i(0, 0, 0), "water")
	r.pump(Vector3i(0, 2, 0))
	r.pump(Vector3i(0, 3, 0))
	high = r.cask(Vector3i(0, 4, 0))
	r.start()
	r.run(20)
	t.check(near(r.sim.cask(high).volume, 1, 0.1) and near(r.sim.total(), 1), "pump: one feeds the next")


static func _mixing(t: TestRun) -> void:
	var r := Rig.new()
	r.cask(Vector3i(0, 2, 0), "water")
	r.pipe(Vector3i(2, 2, 0), Vector3i(3, 2, 0))
	r.part("flow_pipe", Vector3i(3, 1, 0))
	var lava := r.cask(Vector3i(4, 0, 0), "lava")
	r.start()
	r.sim.cask(lava).take(0.5)
	r.run(5)
	t.check(r.sim.cask(lava).kind == "lava" and near(r.sim.cask(lava).volume, 0.5), "flow: water doesn't run into lava")


static func _valves(t: TestRun) -> void:
	var r := Rig.new()
	r.cask(Vector3i(0, 4, 0), "water")
	var valve := r.part("flow_valve", Vector3i(0, 3, 0))
	r.part("flow_pipe", Vector3i(0, 2, 0))
	var low := r.cask(Vector3i(0, 0, 0))
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(3, 0, 0), 0))
	r.start()
	t.check(r.sim.is_open(valve), "valve: open without a link")
	t.check(r.w.link_problem(lever, valve) == "" and r.w.link_problem(valve, lever) != "", "valve: takes a signal, sends none")
	r.w.cycle_link(lever, valve)
	r.start()
	r.run(5)
	t.check(r.sim.cask(low).volume == 0, "valve: with a link it waits for the signal")
	r.logic.use(lever)
	r.run(15)
	t.check(near(r.sim.cask(low).volume, 1), "valve: opens on the signal")


static func _pools(t: TestRun) -> void:
	var r := Rig.new()
	r.basin(Vector3i(0, 1, 0), Vector3i(4, 4, 4))
	r.w.pour_liquid(r.w.liquid_fill(Vector3i(1, 2, 1)), 2)
	r.pipe(Vector3i(1, 1, 1), Vector3i(1, 7, 1))
	r.pump(Vector3i(1, 8, 1))
	r.pipe(Vector3i(1, 9, 1), Vector3i(8, 9, 1))
	r.pipe(Vector3i(8, 8, 1), Vector3i(8, 7, 1))
	r.basin(Vector3i(7, 1, 0), Vector3i(2, 2, 4))
	r.start()
	t.check(r.basins.layers.size() == 2 and r.sim.mouths.size() == 2, "pools: each open end finds its basin")
	var well: Vessel = null
	var pit: Vessel = null
	for v in r.basins.layers:
		if v.volume > 0: well = v
		else: pit = v
	t.check(well.kind == "acid" and near(well.volume, 4) and near(well.capacity, 8) and near(well.level(), 1.42),
			"pools: the well knows what it holds and how much more fits")
	t.check(near(pit.capacity, 2), "pools: a dry pit is measured to its rim")
	r.run(4)
	t.check(pit.kind == "acid" and near(well.volume + pit.volume, 4, 0.1), "pools: what leaves one arrives in the other")
	r.run(30)
	t.check(near(pit.volume, 2) and near(well.volume + pit.volume + r.sim.lines[1].held + r.sim.lines[0].held, 4), "pools: a full pit takes no more")
	t.check(r.w.liquids.cells.size() == 32, "pools: the building itself is untouched")

	r = Rig.new()
	r.cask(Vector3i(0, 4, 0), "water")
	r.pipe(Vector3i(0, 3, 0), Vector3i(0, 2, 0))
	r.start()
	r.run(10)
	t.check(r.basins.layers.is_empty() and r.sim.total() < 0.01, "pools: on open ground it runs away")

	r = Rig.new()  # a pipe on each side of a block wall
	r.basin(Vector3i(0, 1, 0), Vector3i(3, 3, 3))
	r.w.pour_liquid(r.w.liquid_fill(Vector3i(1, 3, 1)), 0)
	r.part("flow_pipe", Vector3i(2, 2, 1))
	r.pipe(Vector3i(4, 2, 1), Vector3i(5, 2, 1))
	r.start()
	r.run(60)
	t.check(near(r.pool().level(), 1.0, 0.03), "pools: a pipe through the wall drains it to the opening")


static func _edits(t: TestRun) -> void:
	var r := Rig.new()
	r.cask(Vector3i(0, 4, 0), "water")
	r.pipe(Vector3i(0, 3, 0), Vector3i(0, 2, 0))
	var low := r.cask(Vector3i(0, 0, 0))
	r.start()
	r.run(1)
	var there := r.sim.cask(low).volume
	r.sim = FlowSim.new(r.w.decor, r.w, r.sim)
	t.check(there > 0 and r.sim.running and r.sim.cask(low).volume == there, "flow: carries on after an edit")

	r = Rig.new()
	r.w.place(BuilderOps.wall_run_keys(0, 0, 0, 2, 0, 8, false), "stone")
	r.pipe(Vector3i(1, 6, 0), Vector3i(5, 6, 0))
	r.w.carve(r.w.cells.keys())
	t.check(r.w.decor.is_empty(), "flow: pipes fall with the wall that held them")
	r.w.undo()
	t.check(r.w.decor.size() == 5, "flow: and undo brings them back")
	var again := BuildWorld.new()
	r.cask(Vector3i(1, 0, 0), "ore")
	again.load_save(JsonText.parse(JsonText.stringify(r.w.serialize())))
	t.check(FlowSim.new(again.decor).cask(r.w.decor[-1].id).kind == "ore", "flow: saves keep what a cask holds")


static func _scene(t: TestRun) -> void:
	var r := Rig.new()
	r.w = Scenes.make("cistern").world
	r.start()
	t.check(r.w.decor.all(func(d: Dictionary) -> bool: return MachineCatalog.def_of(d) == null or r.w.mounted(d)),
			"cistern: every part holds on to something")
	var goods := Conveyors.new(r.turning, r.sim)
	for i in 1200:
		r.run(1 / 60.0)
		goods.update(1 / 60.0)
	t.check(goods.count() > 5, "cistern: ore travels along the belt")
	var by_size := r.basins.layers.keys()
	t.check(by_size.size() == 3, "cistern: finds the well, the cistern and the pit")
	var well: Vessel = null
	for v: Vessel in by_size:
		if well == null or v.volume > well.volume: well = v
	t.check(well.volume < well.capacity - 1 and r.sim.pumps[0].rate > 0, "cistern: the windmill empties the well")


static func _cost(t: TestRun) -> void:
	var r := Rig.new()
	r.cask(Vector3i(0, 0, 0), "water")
	r.pump(Vector3i(0, 2, 0))
	for z in 10:
		r.pipe(Vector3i(0, 3, 0) if z == 0 else Vector3i(0, 3, z), Vector3i(99, 3, z))
	r.start()
	r.run(0.5)
	var ms := TestRun.time(func() -> void:
		for i in 600:
			r.sim._tick())
	print("  flow: 1,000 pipes, %.1f us a frame while running, start %.1f ms" % [ms * 1000 / 600 / 6, TestRun.time(r.start)])
	t.check(ms < 300, "flow: a step costs little however many pipes there are")
