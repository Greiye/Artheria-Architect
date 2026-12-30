## Workers who turn machines by hand, cranes and the crates they lift.
extends RefCounted

const X := Vector3.RIGHT
const Z := Vector3.BACK


## A crane on the floor with a worker on each axle end: lower, raise, swing, swing back.
class Rig:
	var w := BuildWorld.new()
	var crane: int
	var crew := {}
	var levers := {}
	var grip := 0
	var sim: RotationSim
	var logic: LogicSim
	var cranes: Cranes
	var bodies: Array[Vector3] = []

	func _init() -> void:
		crane = w.place_decor(RotationParts.json("mech_crane", Vector3(0.25, 0.75, 0.25), X))
		var ways := {"down": -X, "up": X, "left": -Z, "right": Z}
		for name: String in ways:
			var n: Vector3 = ways[name]
			crew[name] = w.place_decor(RotationParts.place("mech_worker", Vector3(0.25, 1.25, 0.25) + n * 0.75, n, 0, w.decor_by_id(crane)))
			levers[name] = w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-8 + levers.size(), 0, 8), 0))
			w.cycle_link(levers[name], crew[name])

	func crate(at: Vector3) -> int:
		return w.place_decor(MachineCatalog.part_json("mech_crate", at, 0))

	func start() -> void:
		logic = LogicSim.new(w, false, logic)
		sim = RotationSim.new(w.decor, w.links, sim)
		cranes = Cranes.new(sim, w.decor, w.links, w, cranes)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			sim.update(1 / 60.0, logic)
			cranes.update(1 / 60.0, bodies, logic)
			logic.update(1 / 60.0)

	## Pull a worker's lever, wait, and let it go.
	func work(name: String, seconds: float) -> void:
		logic.use(levers[name])
		run(seconds)
		logic.use(levers[name])
		run(0.2)


static func run(t: TestRun) -> void:
	_worker(t)
	_walker(t)
	_carries(t)
	_careful(t)
	_rides(t)
	_in_a_game(t)
	_signals(t)
	_edits(t)
	_placing(t)
	_demos(t)
	_exports(t)


static func _worker(t: TestRun) -> void:
	var w := BuildWorld.new()
	var a := w.place_decor(RotationParts.place("mech_worker", Vector3(0.1, 0, 0.1), Vector3.UP))
	var s := RotationParts.shape_of(w.decor_by_id(a))
	t.check(s.dir == Z and absf(RotationParts.axle(s).y - RotationParts.AXLE) < 1e-6 and w.mounted(w.decor_by_id(a)), "worker: stands on the floor")
	var shaft := w.place_decor(RotationParts.json("mech_shaft", s.ends[0][0] - Z * 0.25, Z))
	var sim := RotationSim.new(w.decor, w.links)
	t.check(sim.speed_of(shaft) == 16, "worker: turns a shaft without being asked")
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(4, 0, 0), 0))
	t.check(w.cycle_link(lever, a) == "", "worker: takes a signal")
	var logic := LogicSim.new(w)
	sim = RotationSim.new(w.decor, w.links, sim)
	sim.update(0.1, logic)
	t.check(sim.speed_of(shaft) == 0 and sim.describe(a).contains("resting"), "worker: rests until the signal comes")
	logic.use(lever)
	for i in 10:
		logic.update(0.05)
	sim.update(0.1, logic)
	t.check(sim.speed_of(shaft) == 16, "worker: works while it is on")
	w.set_decor_field(a, "inv", true)
	sim = RotationSim.new(w.decor, w.links, sim)
	t.check(sim.speed_of(shaft) == -16, "worker: can turn it the other way")

	# Two at one shaft, one at each end, pull a load one alone can't.
	w = BuildWorld.new()
	var lift := w.place_decor(RotationParts.json("mech_lift", Vector3(0.25, 1.25, 0.25), X))
	w.place_decor(RotationParts.place("mech_worker", Vector3(0.5, 1.25, 0.25), X, 0, w.decor_by_id(lift)))
	sim = RotationSim.new(w.decor)
	t.check(sim.net_of(lift).state == RotationSim.State.OVERLOADED, "worker: too weak alone for a lift")
	var b := w.place_decor(RotationParts.place("mech_worker", Vector3(0, 1.25, 0.25), -X, 0, w.decor_by_id(lift)))
	sim = RotationSim.new(w.decor)
	t.check(sim.net_of(lift).why == "fight", "worker: two at opposite ends turn against each other")
	w.set_decor_field(b, "inv", true)
	sim = RotationSim.new(w.decor)
	t.check(absf(sim.speed_of(lift)) == 16, "worker: until one is reversed, then they add up")


static func _walker(t: TestRun) -> void:
	var w := BuildWorld.new()
	var wheel := w.place_decor(RotationParts.json("mech_treadwheel", Vector3(0.25, 1.25, 0.5), Z))
	var part := RotationParts.place("mech_worker", Vector3(0.25, 2.5, 0.5), Vector3.UP, 0, w.decor_by_id(wheel))
	t.check(part.type == "mech_walker" and not RotationParts.clash(part, w.decor_by_id(wheel)) and w.mounted(part), "walker: goes inside the wheel clicked")
	var id := w.place_decor(part)
	t.check(RotationParts.clash(part, w.decor_by_id(id)), "walker: one to a wheel")
	var sim := RotationSim.new(w.decor)
	t.check(sim.speed_of(wheel) == 8, "walker: turns the wheel")
	sim.set_worked(wheel, true)
	sim.set_worked(wheel, false)
	sim.update(0.1)
	t.check(sim.speed_of(wheel) == 8, "walker: still does when the player steps out")
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(4, 0, 0), 0))
	w.cycle_link(lever, id)
	var logic := LogicSim.new(w)
	sim = RotationSim.new(w.decor, w.links)
	sim.update(0.1, logic)
	t.check(sim.speed_of(wheel) == 0, "walker: waits for a signal when linked")
	logic.use(lever)
	for i in 10:
		logic.update(0.05)
	sim.update(0.1, logic)
	t.check(sim.speed_of(wheel) == 8, "walker: walks while it is on")
	w.remove_decor(wheel)
	t.check(w.decor_by_id(id) == null, "walker: goes with the wheel")
	w.undo()
	t.check(w.decor_by_id(id) != null and w.decor_by_id(wheel) != null, "walker: undo brings back both")


static func _carries(t: TestRun) -> void:
	var r := Rig.new()
	var id := r.crate(Vector3(3.25, 0, 0.25))
	r.w.place([NodeKey.cell(0, 0, 6), NodeKey.cell(-1, 0, 6), NodeKey.cell(0, 0, 7), NodeKey.cell(-1, 0, 7), NodeKey.cell(1, 0, 6), NodeKey.cell(1, 0, 7)], "stone")
	r.start()
	var c := r.cranes.cranes[0]
	var crate := r.cranes.crate_of(id)
	r.run(1)
	t.check(c.turn == 0 and c.drop == Cranes.SHORTEST, "crane: stands still while nobody works")
	r.work("up", 1)
	t.check(c.drop == Cranes.SHORTEST, "crane: the rope winds in only so far")
	r.work("down", 10)
	t.check(c.load == crate and absf(crate.pos.y) < 1e-3, "crane: the tongs grab the crate they come down on, and it stays on the ground")
	r.work("up", 6)
	t.check(crate.pos.y > 1.2 and crate.held, "crane: lifts it")
	r.work("right", 11)
	var side := Vector2(crate.pos.x - 0.25, crate.pos.z - 0.25)
	t.check(absf(side.length() - 3) < 0.05 and side.y > 2.9, "crane: swings it round at the length of its boom %s" % side)
	r.work("down", 10)
	t.check(c.load == null and absf(crate.pos.y - 0.5) < 2e-3 and crate.speed < 0, "crane: sets it down on the stone and lets go %s" % crate.pos)
	r.work("up", 5)
	t.check(c.load == null and absf(crate.pos.y - 0.5) < 2e-3, "crane: leaves it there")
	var solves := r.sim.solves
	var moved := r.cranes.version
	r.run(2)
	t.check(r.sim.solves == solves and r.cranes.version == moved, "crane: costs nothing at rest")
	r.cranes.reset()
	t.check(crate.pos == crate.home and c.turn == 0, "crane: a reset puts everything back")

	# Stacks one on another.
	r = Rig.new()
	id = r.crate(Vector3(3.25, 0, 0.25))
	var low := r.crate(Vector3(0.25, 0, 3.25))
	r.start()
	r.work("down", 10)
	r.work("up", 7)
	r.work("right", 11.1)
	r.work("down", 10)
	t.check(absf(r.cranes.crate_of(id).pos.y - 1) < 2e-3 and r.cranes.crate_of(low).pos.y < 1e-3, "crane: stacks crates")


static func _careful(t: TestRun) -> void:
	var r := Rig.new()
	var id := r.crate(Vector3(3.25, 0, 0.25))
	r.start()
	r.work("down", 10)
	r.work("up", 9)
	var c := r.cranes.cranes[0]
	r.bodies = [Vector3(3.25, 0, 0.25)]
	r.work("down", 10)
	var y := r.cranes.crate_of(id).pos.y
	t.check(y >= Traps.BODY_HEIGHT and y < 2 and r.cranes.describe(r.crane).contains("someone below"), "crane: waits above someone's head")
	r.bodies = []
	r.work("up", 3)
	r.bodies = [Vector3(2.4, 1.0, 2.4)]
	r.work("right", 15)
	t.check(c.turn > -PI / 4 and c.why == "someone in the way", "crane: does not sweep anyone off their feet")
	r.bodies = []

	r = Rig.new()
	r.crate(Vector3(3.25, 0, 0.25))
	r.w.place(BuilderOps.wall_run_keys(4, 5, 9, 5, 0, 10, true), "stone")
	r.start()
	r.work("down", 10)
	r.work("up", 6)
	r.work("right", 20)
	c = r.cranes.cranes[0]
	t.check(c.turn < -0.1 and c.load_pos().z < 2.1 and c.why != "", "crane: stops at a wall %s" % c.load_pos())
	r.work("left", 5)
	t.check(c.turn > -0.4, "crane: and can swing back")


static func _rides(t: TestRun) -> void:
	var r := Rig.new()
	r.crate(Vector3(3.25, 0, 0.25))
	r.start()
	r.work("down", 12)
	var crate := r.cranes.crates[0]
	t.check(crate.held, "rider: the crate is on the tongs")
	r.work("up", 4)
	r.bodies = [crate.pos + Vector3(0.3, 1, 0.2)]
	var off := crate.place().affine_inverse() * r.bodies[0]
	var from := r.bodies[0]
	r.logic.use(r.levers["left"])
	for i in 240:
		r.sim.update(1 / 60.0, r.logic)
		r.cranes.update(1 / 60.0, r.bodies, r.logic)
		r.logic.update(1 / 60.0)
		if r.cranes.riding.has(0):
			r.bodies[0] = r.cranes.riding[0]
	t.check(from.distance_to(r.bodies[0]) > 0.5 and (crate.place() * off).distance_to(r.bodies[0]) < 0.02, "rider: a crate that swings takes along who stands on it")


## A game's crates are solid bodies: whoever looks up from the very top of one sees only it.
class GameSite extends MachineSite:
	var crate: Cranes.Crate

	func clear_way(from: Vector3, dir: Vector3, reach: float) -> float:
		var box := crate.box().grow(0.001)
		return 0.0 if box.has_point(from) and not box.grow(-0.01).has_point(from) else reach


static func _in_a_game(t: TestRun) -> void:
	var r := Rig.new()
	r.crate(Vector3(3.25, 0, 0.25))
	r.start()
	var site := GameSite.new()
	site.crate = r.cranes.crates[0]
	r.cranes._site = site
	r.work("down", 12)
	r.work("up", 4)
	t.check(site.crate.held and site.crate.pos.y > 0.5, "crane: lifts a crate that is solid, too (%.2f)" % site.crate.pos.y)


static func _signals(t: TestRun) -> void:
	var r := Rig.new()
	var id := r.crate(Vector3(3.25, 0, 0.25))
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-8, 0, 6), 0))
	t.check(r.w.link_problem(lever, r.crane) == "", "tongs: take a signal")
	r.w.cycle_link(lever, r.crane)
	r.start()
	r.work("down", 10)
	r.work("up", 2)
	var c := r.cranes.cranes[0]
	t.check(c.load == null, "tongs: with a link they stay open without its signal")
	r.work("down", 4)
	r.logic.use(lever)
	r.run(0.5)
	r.work("up", 9)
	t.check(c.load != null and c.load.pos.y > 2, "tongs: close on it")
	r.bodies = [Vector3(3.25, 0, 0.25)]
	r.logic.use(lever)
	r.run(1)
	t.check(c.load != null, "tongs: never drop a crate on someone")
	r.bodies = []
	r.run(3)
	t.check(c.load == null and r.cranes.crate_of(id).pos.y < 1e-3, "tongs: let it fall when the signal ends")


static func _edits(t: TestRun) -> void:
	var r := Rig.new()
	var id := r.crate(Vector3(3.25, 0, 0.25))
	r.start()
	r.work("down", 10)
	r.work("up", 5)
	var was := r.cranes.crate_of(id).pos
	r.w.place([NodeKey.cell(20, 0, 20)], "stone")
	r.start()
	t.check(r.cranes.cranes[0].load == r.cranes.crate_of(id) and r.cranes.crate_of(id).pos == was, "crane: an edit elsewhere does not disturb it")
	r.w.set_decor_field(r.crane, "boom", 4.0)
	r.start()
	r.run(3)
	t.check(r.cranes.cranes[0].load == null and r.cranes.crate_of(id).pos.y < 1e-3, "crane: with another boom it starts again and the crate drops")

	var w := BuildWorld.new()
	var floor_keys := []
	for x in 6:
		for z in 6:
			floor_keys.append(NodeKey.cell(x, 0, z))
	w.place(floor_keys, "stone")
	w.place_decor(RotationParts.place("mech_crane", Vector3(1.6, 0.5, 1.6), Vector3.UP))
	w.place_decor(MachineCatalog.part_json("mech_crate", Vector3(0.5, 0.5, 0.5), 0))
	t.check(w.decor.size() == 2 and w.mounted(w.decor[0]) and PartShape.pos_of(w.decor[0]).y == 0.5, "crane: stands on a floor")
	w.carve(floor_keys)
	t.check(w.decor.is_empty(), "crane and crate: fall with their floor")


static func _placing(t: TestRun) -> void:
	var w := BuildWorld.new()
	var high := RotationParts.json("mech_shaft", Vector3(0.25, 3.25, 0.25), X)
	t.check(not w.mounted(RotationParts.place("mech_worker", Vector3(0.5, 3.25, 0.25), X, 0, high)), "worker: does not hang from a shaft")
	t.check(RotationParts.place("mech_worker", Vector3(0, 1, 0), X).is_empty() and RotationParts.place("mech_crane", Vector3(0, 1, 0), X).is_empty(),
			"worker and crane: not on a wall")
	var shaft := RotationParts.json("mech_shaft", Vector3(0.25, 1.25, 0.25), X)
	for type: String in ["mech_worker", "mech_crane"]:
		for turn in 2:
			for n: Vector3 in [X, -X]:
				var part := RotationParts.place(type, Vector3(0.25, 1.25, 0.25) + n * 0.25, n, turn, shaft)
				var joins := RotationParts.shape_of(part).ends.any(func(e: Array) -> bool:
					return e[1] == 0 and e[0].is_equal_approx(Vector3(0.25, 1.25, 0.25) + n * 0.25))
				t.check(joins and w.mounted(part) and not RotationParts.clash(part, shaft), "%s: joins a shaft, turned %d" % [type, turn])


static func _demos(t: TestRun) -> void:
	for type: String in ["mech_worker", "mech_walker", "mech_crane"]:
		var scene := PartDemo.scene_of(type)
		var links: Array = scene.get("links", [])
		var sim := RotationSim.new(scene.parts, links)
		var cranes := Cranes.new(sim, scene.parts, links)
		var signals := PartDemo.Signals.new()
		var spun := 0.0
		var lifted := false
		if scene.has("drop"):
			cranes.cranes[0].drop = scene.drop
		for i in scene.lines.size():
			if scene.has("act"):
				scene.act.call(sim, signals, i)
			for k in 150:
				sim.update(1 / 60.0, signals)
				cranes.update(1 / 60.0, [], signals)
			spun = maxf(spun, absf(sim.rpm[0]))
			lifted = lifted or not cranes.crates.is_empty() and cranes.crates[0].pos.y > 0.3
		t.check(spun > 0 or type == "mech_crane" and lifted, "%s: its demo moves" % type)
		if type == "mech_crane":
			t.check(lifted and cranes.cranes[0].load == null, "crane: the demo sets the crate down again %s %s" % [cranes.crates[0].pos, cranes.cranes[0].drop])


static func _exports(t: TestRun) -> void:
	var text := BuildingExport.export_text(Scenes.make("cranes"))
	var site := BakedSite.read(JsonText.parse(text).get("machines"))
	var works := MachineWorks.new()
	works.set_up(site)
	works.step(0.05, [], [])
	t.check(works.cranes.cranes.size() == 1 and works.cranes.crates.size() == 3, "a game gets the crane and its crates")
	var stones := works.turning.shapes.filter(func(s: RotationParts.Shape) -> bool: return s.type == "mech_millstone")
	t.check(stones.size() == 1 and works.turning.rpm.has(8.0), "and the worker in the treadwheel")
	works.free()
