## Winch, drawbridge and lift.
extends RefCounted

const X := Vector3.RIGHT


## One part turned by a windmill through a gearshift.
class Rig:
	var w := BuildWorld.new()
	var id: int
	var shift: int
	var gate := 0
	var sim: RotationSim
	var logic: LogicSim
	var movers: Movers
	var bodies: Array[Vector3] = []

	func _init(type: String, y := 4.25) -> void:
		w.place_decor(RotationParts.json("mech_windmill", Vector3(-1.25, y, 0.25), -X))
		shift = w.place_decor(RotationParts.json("mech_gearshift", Vector3(-0.25, y, 0.25), X))
		id = w.place_decor(RotationParts.json(type, Vector3(0.25, y, 0.25), X))

	func start() -> Movers.Mover:
		logic = LogicSim.new(w, false, logic)
		sim = RotationSim.new(w.decor, w.links, sim)
		movers = Movers.new(sim, w.decor, w.links, w, movers)
		return movers.movers[0]

	func flip() -> void:
		w.set_decor_field(id, "inv", null if w.decor_by_id(id).get("inv", false) else true)
		start()

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			sim.update(1 / 60.0, logic)
			movers.update(1 / 60.0, bodies, logic)
			logic.update(1 / 60.0)


static func run(t: TestRun) -> void:
	_winch(t)
	_bridge(t)
	_lift(t)
	_weight(t)
	_weight_linked(t)
	_balance(t)
	_placing(t)
	_demos(t)


## The windmill's way round decides which way is out; start with that one.
static func _outward(r: Rig) -> Movers.Mover:
	var m := r.start()
	r.run(0.5)
	if m.pos == 0:
		r.flip()
		m = r.movers.movers[0]
	return m


static func _winch(t: TestRun) -> void:
	var r := Rig.new("mech_winch")
	r.gate = r.w.place_decor(MachineCatalog.part_json("mech_portcullis", Vector3(0, 0, 0), 0))
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(5, 0, 0), 0))
	t.check(r.w.link_problem(r.id, lever) != "" and r.w.link_problem(r.gate, r.id) != "", "rope: only from a winch to a portcullis")
	t.check(r.w.cycle_link(r.id, r.gate) == "rope", "rope: linked")
	var m := _outward(r)
	r.run(14)
	t.check(absf(m.pos - Movers.GATE_LIFT) < 1e-6 and r.logic.openness(r.gate) == 1, "winch: pulls the gate all the way up")
	r.w.cycle_link(lever, r.gate)
	r.start()
	r.logic.use(lever)
	r.logic.use(lever)
	r.run(1)
	t.check(r.logic.openness(r.gate) == 1, "winch: a signal does not move a gate on a rope, an edit does not drop it")
	r.flip()
	r.bodies = [Vector3(0, 0, 0)]
	r.run(3)
	m = r.movers.movers[0]
	t.check(m.held and r.logic.openness(r.gate) == 1, "winch: never lowers a gate on someone")
	r.bodies = []
	r.run(3)
	var half := r.logic.openness(r.gate)
	t.check(half > 0.5 and half < 0.9, "winch: lowers it slowly")
	r.w.cycle_link(r.id, r.gate)
	r.start()
	r.run(3)
	t.check(r.logic.openness(r.gate) == 0, "winch: without its rope the gate falls")

	var copy := BuildWorld.new()
	r.w.cycle_link(r.id, r.gate)
	copy.load_save(r.w.serialize())
	t.check(copy.links.any(func(l: MachineSite.LogicLink) -> bool: return l.port == "rope"), "rope: is saved")


static func _bridge(t: TestRun) -> void:
	var r := Rig.new("mech_bridge")
	var m := _outward(r)
	var top := Movers.hinge(m.shape).y
	var out := Movers.out(m.shape)
	t.check(out == Vector3.BACK and absf(top - 4.5) < 1e-6, "bridge: lies away from its axle, flush with the part's top")
	r.run(16)
	t.check(m.pos == 1, "bridge: up in 16 s on a windmill")
	r.flip()
	m = r.movers.movers[0]
	r.bodies = [Vector3(0.25, 4.5 - 1.7, 3)]
	r.run(16)
	t.check(m.held and m.pos > 0.0 and m.pos < 0.3, "bridge: stops above someone's head")
	r.bodies = [Vector3(0.25, 0, 3)]
	r.run(8)
	t.check(m.pos == 0, "bridge: passes over someone far below")
	r.flip()
	m = r.movers.movers[0]
	r.bodies = [Vector3(0.25, 4.5, 3)]
	r.run(2)
	t.check(m.held and m.pos == 0, "bridge: waits while someone is on it")
	r.bodies = [Vector3(0.25, 4.5, -0.5)]
	r.run(2)
	t.check(m.pos > 0, "bridge: but not for someone on the bank")


static func _lift(t: TestRun) -> void:
	var r := Rig.new("mech_lift", 3.25)
	var m := _outward(r)
	t.check(Movers.carries(m, Vector3(0.25, 3.06 + m.pos, 1.5)) and not Movers.carries(m, Vector3(0.25, 3.06, -1)),
			"lift: carries who stands on it")
	r.run(12)
	t.check(m.pos == 3, "lift: rises 3 m at first")
	r.w.set_decor_field(r.id, "rise", 5.0)
	m = r.start()
	r.run(8)
	t.check(m.pos == 5, "lift: rises as far as it is set")
	r.flip()
	m = r.movers.movers[0]
	r.bodies = [Vector3(0.25, 3, 1.5)]
	r.run(20)
	t.check(m.held and m.pos > 1.7, "lift: does not come down on someone")
	r.bodies = [Vector3(0.25, 3.06 + m.pos, 1.5)]
	r.run(12)
	t.check(m.pos == 0, "lift: comes down with someone on it")

	var w := BuildWorld.new()
	var cells := []
	for x in range(-3, 5):
		for z in range(-1, 6):
			cells.append(NodeKey.cell(x, 7, z))
			if x == -3:
				for y in 7:
					cells.append(NodeKey.cell(x, y, z))
	w.place(cells, "stone")
	var id := w.place_decor(RotationParts.json("mech_lift", Vector3(0.25, 0.25, 0.25), X))
	w.set_decor_field(id, "rise", 6.0)
	var low := Movers.new(RotationSim.new(w.decor), w.decor, [], w)
	t.check(low.movers[0].reach > 1 and low.movers[0].reach < 1.75, "lift: leaves headroom under a ceiling")


## A counterweight 5.25 m up with a crank that winds it, and whatever hangs on its shaft.
class Hung:
	var w := BuildWorld.new()
	var id: int
	var crank: int
	var sim: RotationSim
	var logic: LogicSim
	var movers: Movers
	var bodies: Array[Vector3] = []

	func _init(type := "mech_hanging_weight") -> void:
		crank = w.place_decor(RotationParts.json("mech_crank", Vector3(-0.25, 5.25, 0.25), -X))
		id = w.place_decor(RotationParts.json(type, Vector3(0.25, 5.25, 0.25), X))
		start()

	func start() -> Movers.Mover:
		logic = LogicSim.new(w, false, logic)
		sim = RotationSim.new(w.decor, w.links, sim)
		movers = Movers.new(sim, w.decor, w.links, w, movers)
		return movers.find(id)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			sim.update(1 / 60.0, logic)
			movers.update(1 / 60.0, bodies, logic)
			logic.update(1 / 60.0)


static func _weight(t: TestRun) -> void:
	var r := Hung.new()
	var m := r.start()
	r.run(1)
	t.check(m.pos == 0 and absf(m.reach - 4.1) < 0.01, "weight: hangs still, with room down to the ground (%.2f)" % m.reach)
	t.check(r.sim.use(r.id), "weight: is let go by hand")
	r.run(6)
	t.check(absf(m.pos - 1.6) < 0.02 and r.sim.speed_of(r.id) == 16, "weight: turns its shaft 16 times a minute, a metre a turn (%.2f)" % m.pos)
	m = r.start()
	t.check(absf(m.pos - 1.6) < 0.02 and r.sim.is_on(r.id), "weight: an edit does not stop it")
	r.sim.use(r.id)
	r.run(2)
	t.check(absf(m.pos - 1.6) < 0.04 and r.sim.speed_of(r.id) == 0, "weight: used again, it stops")
	r.bodies = [Vector3(0.25, 0, 0.25)]
	r.sim.use(r.id)
	r.run(12)
	t.check(m.held and m.pos > 2 and m.pos < 2.5 and r.sim.speed_of(r.id) == 0, "weight: stops above someone's head (%.2f)" % m.pos)
	r.bodies = [Vector3(1.5, 0, 0.25)]
	r.run(10)
	t.check(m.pos == m.reach and r.sim.speed_of(r.id) == 0 and not r.sim.is_on(r.id), "weight: goes on when they have left, and lands")
	r.sim.use(r.crank)
	r.run(6)
	t.check(absf(m.pos - (m.reach - 1.6)) < 0.05, "weight: a crank winds it up, and it stays there (%.2f)" % m.pos)
	r.w.set_decor_field(r.id, "inv", true)
	m = r.start()
	var low := m.pos
	r.sim.use(r.crank)
	r.run(1)
	t.check(m.pos > low and r.sim.speed_of(r.id) == -24, "weight: reversed, the same crank lets it down")

	var copy := BuildWorld.new()
	copy.load_save(r.w.serialize())
	t.check(copy.decor.any(func(d: Dictionary) -> bool: return d.type == "mech_hanging_weight" and d.inv), "weight: is saved")
	r.w.place(range(9).map(func(y: int) -> int: return NodeKey.cell(0, y, 0)), "stone")
	m = r.start()
	t.check(m.reach < 0.1 and r.movers.describe(r.id).contains("No room"), "weight: says when it has no room (%.2f)" % m.reach)


static func _weight_linked(t: TestRun) -> void:
	var r := Hung.new()
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(5, 0, 0), 0))
	t.check(r.w.link_problem(lever, r.id) == "", "weight: takes a signal")
	r.w.cycle_link(lever, r.id)
	var m := r.start()
	r.run(1)
	t.check(m.pos == 0 and not r.sim.use(r.id), "weight: linked, it waits for the signal")
	r.logic.use(lever)
	r.run(3)
	r.logic.use(lever)
	r.run(0.1)
	var down := m.pos
	r.run(1)
	t.check(down > 0.7 and m.pos == down, "weight: drops while the signal is on (%.2f)" % down)


static func _balance(t: TestRun) -> void:
	for balanced: bool in [false, true]:
		var r := Hung.new("mech_hanging_weight" if balanced else "mech_shaft")
		var bridge := r.w.place_decor(RotationParts.json("mech_bridge", Vector3(0.75, 5.25, 0.25), X))
		r.start()
		r.sim.use(r.crank)
		r.run(0.1)
		t.check((r.sim.speed_of(bridge) != 0) == balanced, "weight: a crank turns a bridge %s" % ("with one" if balanced else "not without one"))


static func _placing(t: TestRun) -> void:
	for type: String in ["mech_bridge", "mech_lift"]:
		for n: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
			var part := RotationParts.place(type, Vector3(2, 1.2, 2), n)
			t.check(Movers.out(RotationParts.shape_of(part)) == n, "%s: goes away from the wall" % type)
	for type: String in ["mech_winch", "mech_hanging_weight"]:
		t.check(RotationParts.place(type, Vector3(1, 0, 1), Vector3.UP, 2).is_empty(), type + ": needs a level axle")


static func _demos(t: TestRun) -> void:
	for type: String in ["mech_winch", "mech_bridge", "mech_lift", "mech_hanging_weight"]:
		var scene := PartDemo.scene_of(type)
		var sim := RotationSim.new(scene.parts)
		var movers := Movers.new(sim, scene.parts, scene.get("links", []))
		var signals := PartDemo.Signals.new()
		var most := 0.0
		for step in 3:
			scene.act.call(sim, signals, step)
			for i in 150:
				sim.update(1 / 60.0, signals)
				movers.update(1 / 60.0)
			most = maxf(most, movers.movers[0].pos)
		t.check(most > 0.3 and movers.movers[0].pos < most * 0.7, "%s: the demo moves it out and back" % type)
