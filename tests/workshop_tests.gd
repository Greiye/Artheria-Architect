## Saw bench, press and mixer: placing, power, jobs and what they show.
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const TYPES := ["mech_sawmill", "mech_press", "mech_mixer"]


static func run(t: TestRun) -> void:
	_placing(t)
	_jobs(t)
	_scene(t)
	_looks(t)
	_goods(t)
	_bakery(t)


static func _placing(t: TestRun) -> void:
	for type: String in TYPES:
		for turn in 4:
			var part := RotationParts.place(type, Vector3(3.1, 0, 3.1), Y, turn)
			var s := RotationParts.shape_of(part)
			var end: Vector3 = s.ends[0][0]
			var on_grid := RotationParts.bounds_of(part).position.y == 0
			for i in 3:
				var want := 0.0 if i == s.axis else 0.25
				on_grid = on_grid and absf(fposmod(end[i] - want + 0.01, 0.5) - 0.01) < 0.001
			t.check(on_grid and (s.axis == 1) == (type != "mech_sawmill"), "%s: stands on the floor and fits the grid, turn %d" % [type, turn])
	for type: String in ["mech_press", "mech_mixer"]:
		var machine := RotationParts.place(type, Vector3(3.1, 0, 3.1), Y).merged({"id": 1})
		var top := RotationParts.bounds_of(machine).end.y
		var fed := RotationParts.place("mech_shaft", Vector3(3.2, top, 3.2), Y, 0, machine).merged({"id": 2})
		t.check(RotationSim.new([machine, fed])._edges[0].size() == 1, "%s: a shaft clicked on its top feeds it" % type)
	var bench := RotationParts.place("mech_sawmill", Vector3(3.1, 0, 3.1), Y).merged({"id": 1})
	var next := RotationParts.place("mech_sawmill", Vector3(RotationParts.bounds_of(bench).end.x, 0.75, 3.1), X, 0, bench).merged({"id": 2})
	t.check(not RotationParts.clash(bench, next) and RotationSim.new([bench, next])._edges[0].size() == 1, "saw bench: a second one carries on from it")
	t.check(RotationParts.place("mech_sawmill", Vector3(3, 2, 3), Y, 0, RotationParts.json("mech_shaft", Vector3(3.25, 1.75, 3.25), Y)).is_empty(),
			"saw bench: not on an upright axle")


## A machine straight on a windmill, which turns it once in 5 s.
static func _rig(type: String) -> Array:
	var mill := RotationParts.json("mech_windmill", Vector3.ZERO, X).merged({"id": 1})
	var end: Vector3 = RotationParts.shape_of(mill).ends[0][0]
	var machine := RotationParts.json(type, Vector3.ZERO, X).merged({"id": 2})
	return [mill, RotationParts.json(type, end - RotationParts.shape_of(machine).ends[-1][0], X).merged({"id": 2})]


static func _jobs(t: TestRun) -> void:
	for type: String in TYPES:
		var decor := _rig(type)
		var sim := RotationSim.new(decor)
		var shop := Workshop.new(sim)
		t.check(sim.speed_of(2) != 0, "%s: a windmill turns it" % type)
		var seconds: float = Workshop.TURNS[RotationParts.PARTS[type].kind] * 5
		var finished := 0
		for i in int(seconds * 2.5 * 10):
			sim.update(0.1)
			finished += shop.update().size()
		t.check(finished == 2 and shop.jobs[0].done == 2 and absf(shop.jobs[0].part - 0.5) < 0.02,
				"%s: a job every %d s, each told once" % [type, int(seconds)])
		sim = RotationSim.new(decor, [], sim)
		var again := Workshop.new(sim)
		t.check(again.jobs[0].done == 2 and absf(again.jobs[0].part - 0.5) < 0.02 and again.update().is_empty(),
				"%s: an edit loses no work" % type)
		var alone := RotationSim.new([decor[1]], [], sim)
		shop = Workshop.new(alone)
		var before := shop.jobs[0].part
		alone.update(3)
		shop.update()
		t.check(shop.jobs[0].part == before, "%s: rests when its shaft does" % type)


static func _scene(t: TestRun) -> void:
	var works := MachineWorks.new()
	works.set_up(Scenes.make("workshop").world)
	var made := {}
	works.worked.connect(func(id: int, done: int) -> void: made[id] = done)
	for i in 600:
		works.step(0.05, [], [])
	t.check(works.workshop.jobs.size() == 3 and made.size() == 3, "workshop: all three machines finish jobs on one windmill")
	var net := works.turning.net_of(works.workshop.jobs[0].id)
	t.check(net.load <= net.power, "workshop: within the windmill's power (%d of %d)" % [net.load, net.power])
	works.free()


static func _looks(t: TestRun) -> void:
	var last := INF
	var thinner := true
	var clear := true
	for i in 1000:
		var state := WorkView.press_state(i / 1000.0)
		thinner = thinner and state.x <= last
		clear = clear and state.y >= state.x - 1e-6
		last = state.x
	t.check(thinner and is_equal_approx(last, WorkView.THICK[-1]), "press: each blow flattens the metal")
	t.check(clear, "press: the hammer never goes through it")
	t.check(WorkView.press_state(0.1 / 3 + 1e-4).y - WorkView.THICK[1] < 0.01, "press: the hammer touches it at the blow")


## A machine between two belts, with a cask of each thing it takes, run for a while.
static func _goods(t: TestRun) -> void:
	for type: String in TYPES + ["mech_millstone"]:
		var recipe: Dictionary = Workshop.RECIPES[RotationParts.PARTS[type].kind]
		var works := MachineWorks.new()
		var mill := _rig(type)
		# Beside the machine, a pipe into it that makes it a joined one, and one it can't fill.
		var box := RotationParts.bounds_of(mill[1])
		var beside := FlowParts.cell_at(Vector3(box.get_center().x, box.position.y, box.end.z + 0.01))
		if type == "mech_sawmill":
			beside = FlowParts.cell_at(box.position + Vector3(0.1, 0.1, -0.1))
		mill.append(FlowParts.json("flow_valve", FlowParts.middle(beside)).merged({"id": 3}))
		var site := BakedSite.read({"version": 1, "parts": mill, "links": []})
		works.set_up(site)
		var job := works.workshop.jobs[0]
		t.check(job.joined and job.has_work(), "%s: a valve joins it, and it works for show while building" % type)
		works.flow.start()
		var seconds: float = Workshop.TURNS[job.shape.kind] * 5
		var run := func(time: float) -> void:
			for i in int(time * 20): works.step(0.05, [], [])
		run.call(seconds * 1.5)
		t.check(job.done == 0 and not job.has_work() and works.workshop.describe(2).begins_with("Waits for"), "%s: waits without goods" % type)
		var amount := 0.0
		for kind: String in recipe.takes:
			t.check(works.flow.give(2, kind, 0.2), "%s: takes %s" % [type, kind])
			amount += recipe.takes[kind]
		var before := works.flow.total()
		run.call(seconds * 1.2)
		var out := works.flow.output(2)
		t.check(job.done == 1 and out.kind == recipe.makes and absf(out.volume - amount) < 1e-6, "%s: makes %s" % [type, recipe.makes])
		works.set_up(site)
		job = works.workshop.jobs[0]
		t.check(job.done == 1 and job.loaded and job.part > 0.1, "%s: an edit loses no work" % type)
		run.call(seconds * 6)
		var fits := mini(roundi(0.2 / amount), 4)
		t.check(job.done == fits and absf(works.flow.output(2).volume - fits * amount) < 1e-6, "%s: %d jobs from what it got and has room for" % [type, fits])
		if fits < 4:
			t.check(works.workshop.describe(2) == "Its output is full.", "%s: says its output is full" % type)
			works.flow.output(2).take(1)
			run.call(seconds)
			t.check(job.done > fits, "%s: goes on once there is room" % type)
		else:
			t.check(absf(works.flow.total() - before) < 1e-6, "%s: nothing is lost" % type)
		works.flow.stop()
		works.step(0.05, [], [])
		t.check(not job.real and job.has_work() and works.flow.output(2).volume == 0, "%s: for show again after Play" % type)
		works.free()


static func _bakery(t: TestRun) -> void:
	var works := MachineWorks.new()
	works.set_up(Scenes.make("bakery").world)
	works.flow.start()
	var dough := 0.0
	for i in 2400:
		works.step(0.05, [], [])
	for d: Variant in works.site.decor:
		if PartShape.type_of(d) == "flow_cask" and works.flow.output(PartShape.id_of(d)).kind == "dough":
			dough = works.flow.output(PartShape.id_of(d)).volume
	t.check(dough >= 0.2, "bakery: grain and water become dough in a cask (%d l in two minutes)" % roundi(dough * 1000))
	works.free()
