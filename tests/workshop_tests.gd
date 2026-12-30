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
