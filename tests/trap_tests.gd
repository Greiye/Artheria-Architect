## Traps, hidden triggers and trapdoors.
extends RefCounted

const Phase := LogicSim.Phase


static func run(t: TestRun) -> void:
	_strikes(t)
	_reset(t)
	_triggers(t)
	_zones(t)
	_trapdoor(t)
	_gate(t)


static func _add(w: BuildWorld, type: String, at: Vector3, yaw := 0.0) -> int:
	return w.place_decor(MachineCatalog.part_json(type, at, yaw))


static func _run_for(s: LogicSim, seconds: float) -> void:
	for i in roundi(seconds / LogicSim.STEP_SECONDS):
		s.update(LogicSim.STEP_SECONDS)


static func _strikes(t: TestRun) -> void:
	var w := BuildWorld.new()
	var lever := _add(w, "logic_lever", Vector3.ZERO)
	var trap := _add(w, "trap_spikes", Vector3(2, 0, 0))
	w.cycle_link(lever, trap)
	var s := LogicSim.new(w)
	_run_for(s, 1)
	t.check(s.phase_of(trap) == Phase.READY and s.strikes_of(trap) == 0, "trap: quiet without a signal")
	var idle := s.evaluations
	_run_for(s, 5)
	t.check(s.evaluations == idle, "trap: costs nothing while ready")
	s.use(lever)
	_run_for(s, 0.15)
	t.check(s.phase_of(trap) == Phase.WARNING, "trap: warns first")
	_run_for(s, 0.4)
	t.check(s.phase_of(trap) == Phase.STRIKING and s.signal_of(trap), "trap: then strikes")
	_run_for(s, 1)
	t.check(s.phase_of(trap) == Phase.SPENT and s.strikes_of(trap) == 1, "trap: spent after the strike")
	var later := LogicSim.new(w, false, s)
	_run_for(later, 2.5)
	t.check(later.strikes_of(trap) == 2, "trap: goes again while the signal is on, also across an edit")
	later.use(lever)
	_run_for(later, 10)
	t.check(later.strikes_of(trap) == 2 and later.phase_of(trap) == Phase.READY, "trap: ready again after its time")


static func _reset(t: TestRun) -> void:
	var w := BuildWorld.new()
	var lever := _add(w, "logic_lever", Vector3.ZERO)
	var safe := _add(w, "logic_lever", Vector3(0, 0, 2))
	var trap := _add(w, "trap_darts", Vector3(2, 0, 0))
	w.set_decor_field(trap, "time", -1)
	w.cycle_link(lever, trap)
	w.cycle_link(safe, trap)
	t.check(w.cycle_link(safe, trap) == "reset", "trap: takes a reset link")
	var s := LogicSim.new(w)
	s.use(lever)
	_run_for(s, 20)
	t.check(s.strikes_of(trap) == 1 and s.phase_of(trap) == Phase.SPENT, "trap: set to once, it strikes once")
	s.use(safe)
	_run_for(s, 5)
	t.check(s.strikes_of(trap) == 1 and s.phase_of(trap) == Phase.READY, "trap: a reset that stays on keeps it safe")
	s.use(safe)
	_run_for(s, 5)
	t.check(s.strikes_of(trap) == 2, "trap: armed again")
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(TestRun.canon(copy.serialize()) == TestRun.canon(w.serialize()) and copy.links.size() == 2
			and copy.decor[2].time == -1, "trap: saved")


static func _triggers(t: TestRun) -> void:
	var w := BuildWorld.new()
	var chest := _add(w, "logic_chest", Vector3.ZERO)
	var wire := _add(w, "logic_tripwire", Vector3(2, 0, 0))
	var plate := _add(w, "logic_hidden_plate", Vector3(4, 0, 0))
	var s := LogicSim.new(w)
	s.use(chest)
	t.check(s.signal_of(chest) and w.decor_by_id(chest).on, "chest: opening it sends a signal")
	s.use(chest)
	t.check(not s.signal_of(chest), "chest: shut again")
	for id: int in [wire, plate]:
		s.set_pressed(id, true)
		var on := s.signal_of(id)
		s.set_pressed(id, false)
		t.check(on and not s.signal_of(id), "%s: on while touched" % w.decor_by_id(id).type)


static func _zones(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(-6, 8, 6, 8, 0, 6, true), "stone")  # a wall at z = 4
	var darts := _add(w, "trap_darts", Vector3(0, 1, 0.1))
	w.decor[-1].pos.y = 1.0
	var zone := Traps.zone(w, w.decor_by_id(darts))
	t.check(absf(zone.end.z - 4) < 0.2 and zone.position.z > 0.1, "darts: stop at the wall opposite")
	w.carve(BuilderOps.wall_run_keys(-6, 8, 6, 8, 0, 6, true))
	t.check(absf(Traps.zone(w, w.decor_by_id(darts)).size.z - 12) < 0.01, "darts: 12 m in the open")
	t.check(Traps.touches(zone, Vector3(0, 0, 2)) and not Traps.touches(zone, Vector3(1, 0, 2))
			and not Traps.touches(zone, Vector3(0, 2, 2)), "darts: hit a body in the line, not beside or above it")
	var turned := _add(w, "trap_flame", Vector3(0, 0, -3), PI / 2)
	zone = Traps.zone(w, w.decor_by_id(turned))
	t.check(zone.size.x > 2.9 and zone.size.z < 0.7, "flame jet: turned with its part")
	var all := Traps.hazards(w)
	t.check(all.size() == 2 and all[0].harm == "pierce" and all[0].hit > 0 and all[1].harm == "fire"
			and all[1].damage > 0 and all[1].max[0] > all[1].min[0], "traps: listed as plain numbers")


static func _floor() -> BuildWorld:
	var w := BuildWorld.new()
	var keys := []
	for x in range(-4, 4):
		for z in range(-4, 4):
			keys.append(NodeKey.cell(x, 4, z))
			if x in [-4, 3]:
				for y in 4:
					keys.append(NodeKey.cell(x, y, z))
	w.place(keys, "stone")
	return w


static func _trapdoor(t: TestRun) -> void:
	var w := _floor()
	var before := w.cells.size()
	var part := MachineCatalog.part_json("trap_trapdoor", Vector3(0, 2.4, 0), 0)
	t.check(Traps.trapdoor_problem(w, part) == "", "trapdoor: fits in a floor with room below")
	t.check(Traps.trapdoor_problem(w, MachineCatalog.part_json("trap_trapdoor", Vector3(-1.5, 2.4, 0), 0)) != "",
			"trapdoor: not over a wall")
	var id := w.place_trapdoor(part)
	t.check(w.cells.size() == before - 4 and w.decor_by_id(id) != null, "trapdoor: cuts its own hole")
	w.undo()
	t.check(w.cells.size() == before and w.decor.is_empty(), "trapdoor: one undo puts the floor back")
	w.redo()
	var lever := _add(w, "logic_lever", Vector3(1, 2.5, 1))
	w.cycle_link(lever, id)
	var s := LogicSim.new(w)
	s.use(lever)
	_run_for(s, 0.5)
	t.check(s.openness(id) == 1 and s.shut_doors().is_empty(), "trapdoor: drops open")
	s.use(lever)
	s.set_blocked(id, true)
	_run_for(s, 1)
	t.check(s.openness(id) == 1, "trapdoor: stays open while someone is in the hole")


static func _gate(t: TestRun) -> void:
	var w := BuildWorld.new()
	var lever := _add(w, "logic_lever", Vector3.ZERO)
	var gate := _add(w, "mech_portcullis", Vector3(3, 0, 0))
	w.set_decor_field(gate, "inv", true)
	w.cycle_link(lever, gate)
	var s := LogicSim.new(w)
	t.check(s.openness(gate) == 1, "portcullis: inverted, it starts open")
	s.use(lever)
	_run_for(s, 0.8)
	t.check(s.openness(gate) == 0, "portcullis: and falls on a signal, faster than it rises")
