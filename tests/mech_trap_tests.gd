## Traps driven by a shaft.
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK


## A trap driven by a crank through one shaft; the crank runs 4 s at 24 rpm.
class Rig:
	var w := BuildWorld.new()
	var sim: RotationSim
	var mech: MechTraps
	var crank: int

	func add(type: String, centre: Vector3, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, centre, dir))

	## The crank goes on the first open end of the last part.
	func start(reverse := false) -> MechTraps.Trap:
		var s := RotationParts.shape_of(w.decor[-1])
		var out: Vector3 = (s.ends[0][0] - s.centre).normalized()
		crank = add("crank", s.ends[0][0] + out * 0.25, out)
		if reverse:
			w.set_decor_field(crank, "inv", true)
		sim = RotationSim.new(w.decor)
		mech = MechTraps.new(sim, w)
		return mech.traps[0]

	func run(seconds: float, each := Callable()) -> void:
		for i in roundi(seconds * 60):
			sim.update(1 / 60.0)
			mech.update(1 / 60.0)
			if each.is_valid():
				each.call()


static func run(t: TestRun) -> void:
	_saw(t)
	_blade(t)
	_crusher(t)
	_ram(t)
	_boulder(t)
	_placing(t)


static func _saw(t: TestRun) -> void:
	var r := Rig.new()
	r.add("saw", Vector3(0.25, 0.75, 0.25), X)
	var saw := r.start()
	r.run(0.5)
	t.check(not DecorShape.has_bounds(saw.danger), "saw: harmless while still")
	r.sim.use(r.crank)
	r.run(0.5)
	t.check(Traps.touches(saw.danger, Vector3(0.25, 0, 0.9)) and not Traps.touches(saw.danger, Vector3(1.5, 0, 0.25)),
			"saw: cuts what touches it while it turns")
	r.run(4)
	t.check(not DecorShape.has_bounds(saw.danger), "saw: harmless again")


static func _blade(t: TestRun) -> void:
	var r := Rig.new()
	r.add("blade", Vector3(0.25, 3.25, 0.25), X)
	var blade := r.start()
	t.check(absf(blade.reach - 2.7) < 0.1, "blade: hangs to just above the ground")
	r.sim.use(r.crank)
	var low := [INF, 0.0, false]
	r.run(3.9, func() -> void:
		var at := MechTraps.head_of(blade)
		low[0] = minf(low[0], at.y)
		low[1] = maxf(low[1], absf(at.z - 0.25))
		low[2] = low[2] or Traps.touches(blade.danger, Vector3(0.25, 0, 0.25)))
	t.check(absf(low[0] - 0.55) < 0.1 and low[1] > 2.4 and low[2], "blade: swings across its axle, through a body")
	t.check(blade.strikes >= 3 and blade.strikes <= 4, "blade: one strike a pass")
	r = Rig.new()
	r.w.place(BuilderOps.wall_run_keys(-6, -4, 6, -4, 0, 8, true), "stone")  # at z = -2
	r.add("blade", Vector3(0.25, 3.25, 0.25), X)
	blade = r.start()
	t.check(blade.swing < 1 and blade.reach * sin(blade.swing) < 2, "blade: swings less where a wall is near")


static func _crusher(t: TestRun) -> void:
	for reverse: bool in [false, true]:
		var r := Rig.new()
		r.add("crusher", Vector3(0.25, 3, 0.25), Y)
		var crusher := r.start(reverse)
		r.sim.use(r.crank)
		var seen := [INF, false]
		r.run(3.9, func() -> void:
			seen[0] = minf(seen[0], MechTraps.head_of(crusher).y)
			seen[1] = seen[1] or Traps.touches(crusher.danger, Vector3(0.25, 0, 0.25)))
		t.check(seen[0] < 0.1 and seen[1] and crusher.strikes in [1, 2],
				"crusher: slams to the ground once a turn, driven %s" % ("backwards" if reverse else "forwards"))


static func _ram(t: TestRun) -> void:
	var r := Rig.new()
	r.w.place(BuilderOps.wall_run_keys(5, -4, 5, 5, 0, 6, true), "stone")  # at x = 2.5
	r.add("ram", Vector3(0.25, 1.25, 0.25), X)
	var ram := r.start(true)
	t.check(ram.blocked and absf(ram.reach - 1.95) < 0.15, "closing wall: stops at the wall opposite")
	for seconds: float in [3.9, 1.0]:
		r.sim.use(r.crank)
		r.run(seconds)
	var before := ram.pos
	t.check(before > 0.9 and not DecorShape.has_bounds(ram.danger), "closing wall: creeps out, harmless while there is room")
	r.sim.use(r.crank)
	r.run(2)
	t.check(Traps.touches(ram.danger, Vector3(2.2, 0, 0.25)), "closing wall: then crushes")
	r.w.set_decor_field(r.crank, "inv", null)
	r.sim = RotationSim.new(r.w.decor, [], r.sim)
	r.mech = MechTraps.new(r.sim, r.w, r.mech)
	ram = r.mech.traps[0]
	t.check(ram.pos > 1, "closing wall: an edit doesn't move it")
	for i in 4:
		r.sim.use(r.crank)
		r.run(3.9)
	t.check(ram.pos == 0, "closing wall: goes back when reversed")
	var two := Rig.new()
	two.add("ram", Vector3(-2, 1.25, 0.25), X)
	two.add("ram", Vector3(2, 1.25, 0.25), -X)
	var pair := MechTraps.new(RotationSim.new(two.w.decor), two.w)
	t.check(pair.traps.all(func(p: MechTraps.Trap) -> bool: return p.blocked and absf(p.reach - 1.75) < 0.01),
			"closing walls: meet in the middle")


static func _boulder(t: TestRun) -> void:
	var r := Rig.new()
	r.w.place(BuilderOps.wall_run_keys(20, -4, 20, 5, 0, 6, true), "stone")  # at x = 10
	r.add("boulder", Vector3(0.25, 0.75, 0.25), X)
	var ball := r.start()
	r.run(1)
	t.check(ball.pos == 0, "boulder: stays put if it was never wound")
	r.sim.use(r.crank)
	r.run(3.9)
	t.check(ball.armed and ball.pos == 0, "boulder: held while the shaft turns")
	r.run(1)
	t.check(ball.rolling and Traps.touches(ball.danger, MechTraps.head_of(ball) * Vector3(1, 0, 1)), "boulder: rolls when it stops")
	r.run(3)
	t.check(not ball.rolling and ball.pos > 8 and ball.pos < 9.75 and not DecorShape.has_bounds(ball.danger),
			"boulder: harmless once it hits the wall")
	r.sim.use(r.crank)
	r.run(3)
	t.check(ball.pos < 7.5 and not ball.armed, "boulder: hauled back")
	var all := Traps.hazards(r.w)
	t.check(all.size() == 1 and all[0].driven and all[0].hit == 80 and all[0].max[0] > 8, "mechanical traps: listed as plain numbers")


static func _placing(t: TestRun) -> void:
	t.check(RotationParts.place("mech_blade", Vector3(0, 3, 0), Vector3.UP, 2).is_empty(), "blade: not on an upright axle")
	for type: String in Traps.MECHANICAL:
		var part := RotationParts.place(type, Vector3(0.1, 0, 0.1), Vector3.UP)
		var s := RotationParts.shape_of(part)
		var end: Vector3 = s.ends[0][0]
		var on_grid := true
		for i in 3:
			var want := 0.0 if i == s.ends[0][1] else 0.25
			on_grid = on_grid and absf(fposmod(end[i] - want + 0.01, 0.5) - 0.01) < 0.001
		t.check(on_grid, "%s: a shaft fits its end" % type)
