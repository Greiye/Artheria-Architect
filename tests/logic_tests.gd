## Machine parts and signals.
extends RefCounted


static func run(t: TestRun) -> void:
	_gates(t)
	_memory(t)
	_timers(t)
	_doors(t)
	_editing(t)
	_scale(t)


## Parts stand on the ground, a metre apart: mounting is tested separately.
static func _add(w: BuildWorld, type: String) -> int:
	var at := Vector3(w.decor.size(), 0, 0)
	return w.place_decor(MachineCatalog.part_json(type, at, 0) if MachineCatalog.parts.has(type)
			else BuilderOps.decor_json(type, at, 0))


static func _run_for(s: LogicSim, seconds: float) -> void:
	for i in roundi(seconds / LogicSim.STEP_SECONDS):
		s.update(LogicSim.STEP_SECONDS)


static func _copy(w: BuildWorld, change := {}) -> BuildWorld:
	var save: Dictionary = JsonText.parse(JsonText.stringify(w.serialize()))
	save.merge(change, true)
	var copy := BuildWorld.new()
	copy.load_save(save)
	return copy


static func _links(w: BuildWorld) -> Array:
	return w.links.map(func(l: MachineSite.LogicLink) -> Array: return [l.from, l.to, l.port])


static func _gates(t: TestRun) -> void:
	for gate: Array in [["logic_and", "0001"], ["logic_or", "0111"], ["logic_xor", "0110"], ["logic_not", "1000"]]:
		for inv: bool in [false, true]:
			var w := BuildWorld.new()
			var a := _add(w, "logic_lever")
			var b := _add(w, "logic_lever")
			var g := _add(w, gate[0])
			w.cycle_link(a, g)
			w.cycle_link(b, g)
			if inv:
				w.set_decor_field(g, "inv", true)
			var s := LogicSim.new(w)
			var ok := true
			for i in 4:
				if s.signal_of(a) != (i >= 2):
					s.use(a)
				if s.signal_of(b) != (i % 2 == 1):
					s.use(b)
				_run_for(s, 0.1)
				ok = ok and s.signal_of(g) == ((gate[1][i] == "1") != inv)
			t.check(ok, "logic: %s%s" % [gate[0], " inverted" if inv else ""])
	var lone := BuildWorld.new()
	var id := _add(lone, "logic_and")
	var sim := LogicSim.new(lone)
	_run_for(sim, 0.2)
	t.check(not sim.signal_of(id), "logic: AND without inputs stays off")


static func _memory(t: TestRun) -> void:
	var w := BuildWorld.new()
	var on := _add(w, "logic_button")
	var off := _add(w, "logic_button")
	var latch := _add(w, "logic_latch")
	t.check(w.cycle_link(on, latch) == "", "links: the first click on a latch is set")
	w.cycle_link(off, latch)
	t.check(w.cycle_link(off, latch) == "reset", "links: the second is reset")
	var s := LogicSim.new(w)
	s.use(on)
	_run_for(s, 3)
	t.check(s.signal_of(latch) and not s.signal_of(on), "logic: a latch holds after the button lets go")
	s.use(on)
	s.use(off)
	_run_for(s, 0.1)
	t.check(not s.signal_of(latch), "logic: reset wins over set")

	s = LogicSim.new(w)
	_run_for(s, 1.2)
	s.use(on)
	_run_for(s, 3)
	var again := _copy(w)
	t.check(_links(again) == _links(w), "links: saved, ports included")
	s = LogicSim.new(again)
	_run_for(s, 0.5)
	t.check(s.signal_of(latch), "logic: a latch's state is saved")

	# Loading is not a signal: a toggle must not flip as the NOT before it comes up.
	var q := BuildWorld.new()
	var not_ := _add(q, "logic_not")
	var toggle := _add(q, "logic_toggle")
	var pulse := _add(q, "logic_pulse")
	q.cycle_link(not_, toggle)
	q.cycle_link(not_, pulse)
	s = LogicSim.new(q)
	_run_for(s, 0.5)
	t.check(s.signal_of(not_) and not s.signal_of(toggle) and not s.signal_of(pulse),
			"logic: loading trips no toggles or pulses")

	w = BuildWorld.new()
	var lever := _add(w, "logic_lever")
	toggle = _add(w, "logic_toggle")
	w.cycle_link(lever, toggle)
	s = LogicSim.new(w)
	var got := ""
	for i in 4:
		s.use(lever)
		_run_for(s, 0.1)
		got += "1" if s.signal_of(toggle) else "0"
	t.check(got == "1100", "logic: a toggle flips each time its input comes on")


static func _timers(t: TestRun) -> void:
	var w := BuildWorld.new()
	var lever := _add(w, "logic_lever")
	var delay := _add(w, "logic_delay")
	var pulse := _add(w, "logic_pulse")
	w.cycle_link(lever, delay)
	w.cycle_link(lever, pulse)
	var s := LogicSim.new(w)
	s.use(lever)
	_run_for(s, 0.5)
	t.check(not s.signal_of(delay) and s.signal_of(pulse), "timers: a delay waits, a pulse doesn't")
	_run_for(s, 0.7)
	t.check(s.signal_of(delay) and not s.signal_of(pulse), "timers: a second later they have swapped")
	s.use(lever)
	_run_for(s, 0.4)
	s.use(lever)
	_run_for(s, 1.5)
	t.check(s.signal_of(delay), "timers: a gap shorter than the delay is ignored")
	w.set_decor_field(delay, "time", 5.0)
	t.check(LogicSim.new(w).time_of(delay) == 5, "timers: the set time is used")

	# NOT into a delay and back: runs for ever, never hangs.
	var c := BuildWorld.new()
	var not_ := _add(c, "logic_not")
	delay = _add(c, "logic_delay")
	c.cycle_link(not_, delay)
	c.cycle_link(delay, not_)
	s = LogicSim.new(c)
	var flips := 0
	var last := s.signal_of(not_)
	for i in 400:
		s.step()
		if s.signal_of(not_) != last:
			flips += 1
			last = not last
	t.check(flips >= 16 and flips <= 20, "timers: a loop is a steady clock (%d flips in 20 s)" % flips)

	var k := BuildWorld.new()
	var button := _add(k, "logic_button")
	s = LogicSim.new(k)
	s.use(button)
	_run_for(s, 0.6)
	_add(k, "logic_lever")
	s = LogicSim.new(k, false, s)
	t.check(s.signal_of(button), "timers: a pressed button survives an edit")
	_run_for(s, 0.5)
	t.check(not s.signal_of(button), "timers: and still lets go on time")


static func _doors(t: TestRun) -> void:
	var w := BuildWorld.new()
	var plate := _add(w, "logic_plate")
	var door := _add(w, "mech_door")
	var night := _add(w, "logic_night")
	var torch := _add(w, "torch")
	var free := _add(w, "torch")
	w.cycle_link(plate, door)
	w.cycle_link(night, torch)
	var s := LogicSim.new(w)
	s.set_pressed(plate, true)
	_run_for(s, 1)
	t.check(s.openness(door) == 1 and s.moving.is_empty(), "doors: open while the plate is pressed")
	s.set_blocked(door, true)
	s.set_pressed(plate, false)
	_run_for(s, 2)
	t.check(s.openness(door) == 1, "doors: never shut on someone")
	s.set_blocked(door, false)
	_run_for(s, 1)
	t.check(s.openness(door) == 0, "doors: shut once the way is clear")
	s.set_pressed(plate, true)
	_run_for(s, 1)
	s.set_pressed(plate, false)
	_run_for(s, 0.3)
	var half := s.openness(door)
	s.set_blocked(door, true)
	_run_for(s, 1)
	t.check(half > 0 and half < 1 and absf(s.openness(door) - half) < 0.1, "doors: stepping in stops a closing door")
	t.check(not s.light_on(torch) and s.light_on(free), "lights: a linked torch follows its signal, others burn")
	s.set_night(true)
	_run_for(s, 0.1)
	t.check(s.light_on(torch), "lights: a night sensor lights the torch")
	t.check(not s.use(door) and not s.use(plate) and not s.use(999), "use: not a linked door, a plate or nothing")

	var loose := _add(w, "mech_door")
	s = LogicSim.new(w, true, s)
	t.check(s.swings_by_hand(loose) and not s.swings_by_hand(door) and s.use(loose), "doors: without a link, by hand")
	_run_for(s, 2)
	t.check(s.openness(loose) == 1 and not s.shut_doors().has(loose), "doors: opened by hand, it stays open")
	s = LogicSim.new(w, true, s)
	_run_for(s, 2)
	t.check(s.openness(loose) == 1, "doors: also after an edit")
	s.use(loose)
	_run_for(s, 2)
	t.check(s.openness(loose) == 0, "doors: shut by hand")
	s.use(loose)
	_run_for(s, 2)
	s.let_go()
	_run_for(s, 2)
	t.check(s.openness(loose) == 0, "doors: let go, back to how it was")


static func _editing(t: TestRun) -> void:
	var w := BuildWorld.new()
	var a := _add(w, "logic_lever")
	var d := _add(w, "mech_door")
	var table := _add(w, "table")
	t.check(w.link_problem(a, d) == "" and w.link_problem(d, a) != "" and w.link_problem(a, a) != ""
			and w.link_problem(a, table) != "" and w.link_problem(a, 99) != "", "links: only output to input")
	w.cycle_link(a, d)
	t.check(w.links.size() == 1 and w.cycle_link(a, d) == null and w.links.is_empty(), "links: again removes it")
	w.undo()
	t.check(w.links.size() == 1, "links: undo brings it back")
	w.remove_decor(a)
	t.check(w.links.is_empty(), "links: go with their part")
	w.undo()
	t.check(w.links.size() == 1 and w.decor.size() == 3, "links: undo restores part and links together")
	w.redo()
	t.check(w.links.is_empty() and w.decor.size() == 2, "links: redo removes both again")

	var u := BuildWorld.new()
	var lever := _add(u, "logic_lever")
	_add(u, "torch")
	LogicSim.new(u).use(lever)
	u.undo()
	t.check(u.decor.size() == 1 and LogicSim.new(u).signal_of(lever), "undo: leaves levers as they stand")
	u.set_decor_field(lever, "inv", true)
	LogicSim.new(u).use(lever)  # off again
	u.undo()
	t.check(not u.decor[0].has("inv") and not u.decor[0].get("on"), "undo: also of an edit to the lever itself")

	# A lever on a wall goes when the wall goes.
	var m := BuildWorld.new()
	m.place(BuilderOps.wall_run_keys(0, 0, 4, 0, 0, 6, true), "stone")
	lever = m.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1.25, 1.25, 0.075), 0, true))
	var door := m.place_decor(MachineCatalog.part_json("mech_door", Vector3(5, 0, 0), 0))
	m.cycle_link(lever, door)
	m.paint([NodeKey.wall(2, 2, 0, 0)], "#ffffff")
	t.check(m.decor.size() == 2, "mounting: other edits leave parts alone")
	m.carve(BuilderOps.wall_run_keys(0, 0, 4, 0, 0, 1, true))
	t.check(m.decor.size() == 1 and m.links.is_empty(), "mounting: a falling wall takes its lever and links")
	m.undo()
	t.check(m.decor.size() == 2 and m.links.size() == 1 and m.walls.size() == 24, "mounting: one undo for all of it")

	var bare := _copy(m, {"decor": []})
	t.check(TestRun.triangles(TestRun.meshes(m)) == TestRun.triangles(TestRun.meshes(bare)),
			"render: machine parts are not in the building's mesh")
	t.check(BuilderOps.cost(m) - BuilderOps.cost(bare) == 50, "cost: machine parts are counted")
	var file := BuildingExport.BuildingFile.new()
	file.world = m
	file = BuildingExport.parse(BuildingExport.export_text(file))
	t.check(file.world.links.size() == 1 and file.world.decor.size() == 2, "export: parts and links")
	t.check(_copy(m, {"links": [[lever, 77], [door, lever], [lever, door], [lever]]}).links.size() == 1,
			"load: broken links are dropped")


static func _scale(t: TestRun) -> void:
	# 1,000 gates in chains of 10 behind 100 levers.
	var decor := []
	var links := []
	for c in 100:
		for i in 11:
			var p := MachineCatalog.part_json("logic_lever" if i == 0 else "logic_not", Vector3(c, 0, i), 0)
			p["id"] = decor.size() + 1
			decor.append(p)
			if i > 0:
				links.append([p.id - 1, p.id])
	var w := BuildWorld.new()
	w.load_save({"decor": decor, "links": links})
	var s := LogicSim.new(w)
	_run_for(s, 1)
	var before := s.evaluations
	var idle := TestRun.time(func() -> void:
		for i in 6000:
			s.update(1.0 / 60))
	t.check(s.evaluations == before, "scale: 1,000 idle gates are never worked out")
	for lever in 100:
		s.use(1 + lever * 11)
	var busy := TestRun.time(_run_for.bind(s, 1.0))
	t.check(s.evaluations - before == 1000, "scale: flipping 100 levers works each gate out once")
	print("PERF logic: 1,000 gates idle %.2f us/frame, all flipping %.1f ms in total" % [idle / 6, busy])
