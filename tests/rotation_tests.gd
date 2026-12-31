class_name RotationTests
extends RefCounted
## Rotating parts: core/rotation_parts.gd, core/rotation_sim.gd and their demos.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

var _run: TestRun
var decor: Array = []
var links: Array = []


class FakeLogic:
	var version := 0
	var on := {}
	func signal_of(id: int) -> bool: return on.get(id, false)
	func set_sensor(id: int, v: bool) -> void:
		on[id] = v
		version += 1
	func put(id: int, v: bool) -> void: set_sensor(id, v)


func check(ok: bool, what: String) -> void:
	_run.check(ok, "rotation: " + what)


## Cells: (0,0,0) is centred at (0.25, 0.25, 0.25).
func add(type: String, cell: Vector3, dir: Vector3, extra := {}) -> int:
	var d := RotationParts.json("mech_" + type, cell * 0.5 + Vector3.ONE * 0.25, dir)
	d.merge(extra)
	return put(d)


func put(d: Dictionary) -> int:
	d.id = decor.size() + 1
	decor.append(d)
	return d.id


func fresh() -> void:
	decor = []
	links = []


func sim(previous: RotationSim = null) -> RotationSim: return RotationSim.new(decor, links, previous)


static func run(t: TestRun) -> void:
	var all := RotationTests.new()
	all._run = t
	all.every()


func every() -> void:
	trains()
	gearboxes()
	budget()
	jams()
	control()
	belts()
	placing()
	edits()
	turning()
	teeth_mesh()
	demos()
	in_a_building()
	stamping()
	with_logic()
	pawn_work()
	scale()


## A windmill at x = -1 facing -x: its axle ends at the left face of cell 0.
func mill(extra := {}) -> int:
	return put(RotationParts.json("mech_windmill", Vector3(-0.75, 0.25, 0.25), -X).merged(extra))


func trains() -> void:
	fresh()
	var w := mill()
	var a := add("shaft", Vector3(0, 0, 0), X)
	var big := add("large_cog", Vector3(1, 0, 0), X)
	var small := add("cog", Vector3(1, 1, 1), X)
	var next := add("cog", Vector3(1, 2, 1), X)
	var far := add("shaft", Vector3(5, 0, 0), X)
	var side := add("shaft", Vector3(0, 0, 1), X)
	var s := sim()
	check(s.speed_of(w) == -12 and s.speed_of(a) == -12, "shaft follows the windmill")
	check(s.speed_of(big) == -12 and s.speed_of(small) == 24, "large drives small at twice the speed, the other way")
	check(s.speed_of(next) == -24, "small cogs mesh one to one")
	check(s.speed_of(far) == 0 and s.speed_of(side) == 0, "loose shafts stay still")
	fresh()
	mill()
	add("large_cog", Vector3(0, 0, 0), X)
	var l2 := add("large_cog", Vector3(0, 0, 2), X)
	var wrong := add("cog", Vector3(0, 3, 0), X)
	s = sim()
	check(s.speed_of(l2) == 12, "large cogs mesh one to one at 1 m")
	check(s.speed_of(wrong) == 0, "cogs that don't touch don't mesh")


func gearboxes() -> void:
	fresh()
	mill()
	add("gearbox", Vector3(0, 0, 0), Z)
	var through := add("shaft", Vector3(1, 0, 0), X)
	var up := add("shaft", Vector3(0, 1, 0), Y)
	var down := add("shaft", Vector3(0, -1, 0), Y)
	var out := add("shaft", Vector3(0, 0, 1), Z)
	var s := sim()
	check(s.speed_of(through) == 12, "far side of a gearbox turns the other way")
	check(absf(s.speed_of(up)) == 12 and s.speed_of(up) == -s.speed_of(down), "gearbox turns the corner")
	check(s.speed_of(out) == 0, "nothing comes out of a gearbox's flat faces")
	# Seen from outside, neighbouring bevel gears turn opposite ways: +x face vs +y face.
	check(s.speed_of(through) == -s.speed_of(up), "bevel gears turn opposite ways")


func budget() -> void:
	# Two millstones at windmill speed fit its 96 power, a third does not.
	for n in [1, 2, 3]:
		fresh()
		mill()
		var stones: Array[int] = []
		for i in n:
			add("gearbox", Vector3(i * 4, 5, 0), Z)
			for k in 3: add("shaft", Vector3(i * 4 + 1 + k, 5, 0), X)
			stones.append(put(RotationParts.json("mech_millstone", Vector3(i * 2 + 0.25, 2.0, 0.25), Y)))
		decor[0] = RotationParts.json("mech_windmill", Vector3(-0.75, 2.75, 0.25), -X).merged({"id": 1})
		var s := sim()
		var net := s.net_of(1)
		check(net.load == 48.0 * n and net.power == 96, "%d millstones ask for %d" % [n, 48 * n])
		check((net.state == RotationSim.State.OVERLOADED) == (n == 3), "%d millstones: %s" % [n, "stop" if n == 3 else "turn"])
		check(absf(s.speed_of(stones[n - 1])) == (0.0 if n == 3 else 12.0), "%d millstones: speed" % n)
	# A crank can't turn a millstone directly, but geared down it can.
	fresh()
	var crank := add("crank", Vector3(0, 9, 0), Y)
	var stone := put(RotationParts.json("mech_millstone", Vector3(0.25, 4.0, 0.25), Y))
	var s := sim()
	s.use(crank)
	s.update(0.05)
	check(s.net_of(stone).state == RotationSim.State.OVERLOADED, "a crank straight on a millstone is overloaded")
	fresh()
	crank = add("crank", Vector3(2, 10, 2), Y)
	add("cog", Vector3(2, 9, 2), Y)
	add("large_cog", Vector3(1, 9, 1), Y)
	add("cog", Vector3(1, 8, 1), Y)
	add("large_cog", Vector3(0, 8, 0), Y)
	stone = put(RotationParts.json("mech_millstone", Vector3(0.25, 3.5, 0.25), Y))
	s = sim()
	s.use(crank)
	s.update(0.05)
	check(absf(s.speed_of(stone)) == 6 and s.net_of(stone).state == RotationSim.State.OK, "geared down 4 to 1 it grinds")
	s.update(RotationParts.CRANK_SECONDS)
	check(s.speed_of(stone) == 0, "a crank stops after a while")
	check(absf(s.turns(stone) - 6 / 60.0 * RotationParts.CRANK_SECONDS) < 0.02, "a millstone counts its turns")
	# Sources: the faster sets the speed, the slower adds power.
	fresh()
	mill()
	var c2 := add("crank", Vector3(0, 0, 0), X, {"inv": true})
	s = sim()
	s.use(c2)
	s.update(0.05)
	check(s.net_of(1).power == 120 and s.speed_of(1) == -24, "sources add up, the fastest leads")


func jams() -> void:
	# Three small cogs can't all mesh: a 2x2 ring can, a ring with a large cog can't.
	fresh()
	mill()
	for c in [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1)]: add("cog", c, X)
	var s := sim()
	check(s.net_of(1).state == RotationSim.State.OK, "a ring of four cogs turns")
	fresh()
	mill()
	add("cog", Vector3(0, 0, 0), X)
	add("shaft", Vector3(1, 0, 0), X)
	add("large_cog", Vector3(2, 0, 0), X)
	add("cog", Vector3(0, 1, 0), X)
	add("shaft", Vector3(1, 1, 0), X)
	add("shaft", Vector3(2, 1, 0), X)
	s = sim()
	check(s.net_of(1).state == RotationSim.State.OK, "no loop, no jam")
	fresh()
	mill()
	add("cog", Vector3(0, 0, 0), X)
	add("shaft", Vector3(1, 0, 0), X)
	add("large_cog", Vector3(2, 0, 0), X)
	add("cog", Vector3(0, 0, 1), X)
	add("cog", Vector3(0, 1, 1), X)
	add("shaft", Vector3(1, 1, 1), X)
	add("cog", Vector3(2, 1, 1), X)
	s = sim()
	check(s.net_of(1).state == RotationSim.State.JAMMED and s.net_of(1).why == "loop", "two speeds in one loop jam")
	check(s.net_of(1).culprit > 0 and s.speed_of(1) == 0, "a jam stops everything and names a part")
	# Two mills on opposite walls push against each other until one is reversed.
	for inv in [false, true]:
		fresh()
		mill()
		add("shaft", Vector3(0, 0, 0), X)
		put(RotationParts.json("mech_windmill", Vector3(1.25, 0.25, 0.25), X).merged({"inv": inv}))
		s = sim()
		check((s.net_of(1).why == "fight") != inv, "opposite windmills, reversed: %s" % inv)
	# Gearing up without end.
	fresh()
	mill()
	for i in 6:
		add("large_cog", Vector3(i * 2, i % 2, i % 2), X)
		add("cog", Vector3(i * 2, 1 - i % 2, 1 - i % 2), X)
		add("shaft", Vector3(i * 2 + 1, 1 - i % 2, 1 - i % 2), X)
	s = sim()
	check(s.net_of(1).why == "fast", "768 rpm is too fast")


func control() -> void:
	for type: String in ["clutch", "gearshift"]:
		fresh()
		mill()
		var c := add(type, Vector3(0, 0, 0), X)
		var after := add("shaft", Vector3(1, 0, 0), X)
		var s := sim()
		var logic := FakeLogic.new()
		s.update(0.05, logic)
		check(s.speed_of(after) == -12, "%s passes rotation on" % type)
		logic.put(c, true)
		s.update(0.05, logic)
		check(s.speed_of(after) == (0.0 if type == "clutch" else 12.0), "%s reacts to its signal" % type)
		check(s.speed_of(c) == -12, "%s: the driven side keeps turning" % type)
		logic.put(c, false)
		s.update(0.05, logic)
		check(s.speed_of(after) == -12, "%s goes back" % type)
	fresh()
	var crank := add("crank", Vector3(0, 0, 0), -X)
	var any := add("sensor", Vector3(1, 0, 0), X)
	var fast := add("sensor", Vector3(2, 0, 0), X, {"rpm": 32.0})
	var s := sim()
	var logic := FakeLogic.new()
	s.update(0.05, logic)
	check(not logic.signal_of(any), "a still sensor is off")
	s.use(crank)
	s.update(0.05, logic)
	check(logic.signal_of(any) and not logic.signal_of(fast), "sensors go by their lowest speed")
	s.update(9.0, logic)
	check(not logic.signal_of(any), "a sensor goes off again")


func belts() -> void:
	fresh()
	mill()
	var a := add("pulley", Vector3(0, 0, 0), X)
	var b := add("pulley", Vector3(0, 6, 3), X)
	var c := add("pulley", Vector3(1, 6, 0), X)
	check(RotationParts.belt_problem(decor[a - 1], decor[b - 1]) == "", "a belt can run at a slant")
	check(RotationParts.belt_problem(decor[a - 1], decor[c - 1]) != "", "pulleys out of line can't share a belt")
	links = [MachineSite.LogicLink.new(a, b, "belt"), MachineSite.LogicLink.new(a, c)]
	var s := sim()
	check(s.speed_of(b) == -12 and s.speed_of(c) == 0, "a belt keeps speed and direction")


func placing() -> void:
	fresh()
	var P := RotationParts
	# A shaft on the floor, carried on from its end, then a cog on its rim.
	var shaft := P.place("mech_shaft", Vector3(1.1, 0, 1.2), Y)
	var box := P.bounds_of(shaft)
	check(box.position.is_equal_approx(Vector3(1, 0, 1)) and P.shape_of(shaft).axis == 0, "a shaft sits in its cell")
	var end := P.place("mech_shaft", Vector3(1.5, 0.3, 1.2), X, 2, shaft)
	check(P.shape_of(end).axis == 0 and P.bounds_of(end).position.is_equal_approx(Vector3(1.5, 0, 1)), "clicking an axle end carries it on")
	check(P.shape_of(P.place("mech_shaft", Vector3(1.2, 0.5, 1.2), Y, 1, shaft)).axis == 2, "R turns a shaft")
	var big := P.place("mech_large_cog", Vector3(0.2, 0, 0.2), Y, 0)
	check(is_equal_approx(P.shape_of(big).centre.y, 0.75), "a large cog clears the floor")
	check(P.hold_box(big).position.y < 0.01, "and still counts as standing on it")
	var c := P.shape_of(big).centre
	for hit: Array in [["mech_cog", c + Vector3(0.1, 0.5, 0.2), Y], ["mech_cog", c + Vector3(0.1, -0.1, 0.5), Z],
			["mech_large_cog", c + Vector3(0, 0.5, 0.1), Y]]:
		var d := P.place(hit[0], hit[1], hit[2], 2, big)
		decor = [big.merged({"id": 1}), d.merged({"id": 2})]
		check(not P.clash(big, d), "%s fits beside a large cog" % hit[0])
		check(sim()._edges[0].size() == 1, "%s clicked on a large cog meshes" % hit[0])
	check(P.clash(big, P.json("mech_shaft", c + Vector3(0, 0.5, 0), X)), "a shaft can't run through a large cog")
	check(not P.clash(big, P.json("mech_shaft", c + Vector3(0, 0.5, 0.5), X)), "but fits past its corner")
	# A windmill on a wall face at x = 0 looking -x comes through a block wall.
	var w := P.place("mech_windmill", Vector3(0, 3.1, 0.3), -X)
	check(P.shape_of(w).ends[0][0].is_equal_approx(Vector3(0.5, 3.25, 0.25)), "a windmill's axle comes out behind the wall")
	check(P.place("mech_windmill", Vector3(0, 0, 0), Y).is_empty(), "no windmill on the floor")
	var on_shaft := P.place("mech_windmill", Vector3(1, 0.3, 1.2), -X, 0, shaft)
	check(P.shape_of(on_shaft).ends[0][0].is_equal_approx(Vector3(1, 0.25, 1.25)), "a windmill fits on a shaft end")
	var wheel := P.place("mech_treadwheel", Vector3(5.1, 0, 5.1), Y, 0)
	check(P.bounds_of(wheel).size.is_equal_approx(Vector3(2.5, 2.5, 1)), "treadwheel size")
	var ts := P.shape_of(wheel)
	check(_on_grid(ts.ends[0][0], ts.axis), "treadwheel lines up with the grid")
	var stone := P.place("mech_millstone", Vector3(3.1, 0, 3.1), Y)
	check(_on_grid(P.shape_of(stone).ends[0][0], 1) and P.bounds_of(stone).position.y == 0, "millstone lines up with the grid")
	var fed := P.place("mech_shaft", Vector3(3.2, 1, 3.2), Y, 0, stone)
	decor = [stone.merged({"id": 1}), fed.merged({"id": 2})]
	check(P.shape_of(fed).axis == 1 and sim()._edges[0].size() == 1, "a shaft clicked on a millstone feeds it")


## Shaft ends sit on a cell face: on the grid along the axle, mid-cell across.
func _on_grid(p: Vector3, axis: int) -> bool:
	for i in 3:
		if absf(fposmod(p[i] - (0.0 if i == axis else 0.25) + 0.1, 0.5) - 0.1) > 1e-4: return false
	return true


func edits() -> void:
	fresh()
	var crank := add("crank", Vector3(0, 0, 0), -X)
	var a := add("shaft", Vector3(1, 0, 0), X)
	var s := sim()
	s.use(crank)
	s.update(1.3)
	var before := s.angle(1)
	var b := add("shaft", Vector3(2, 0, 0), X)
	s = sim(s)
	check(s.speed_of(b) == s.speed_of(a) and s.speed_of(a) != 0, "a crank keeps turning through an edit")
	check(absf(angle_difference(s.angle(1), before)) < 1e-6, "nothing jumps on an edit")
	s.update(3.0)
	check(s.speed_of(a) == 0, "and stops when it should")
	# A saved and loaded building behaves the same.
	decor = JsonText.parse(JsonText.stringify(decor))
	s = sim()
	s.use(crank)
	s.update(0.1)
	check(absf(s.speed_of(b)) == 24, "works from a saved file")


func turning() -> void:
	# A clutch opening must not make the other half jump.
	fresh()
	mill()
	var c := add("clutch", Vector3(0, 0, 0), X)
	var s := sim()
	var logic := FakeLogic.new()
	s.update(2.2, logic)
	var was := s.angle(2)
	logic.put(c, true)
	s.update(0.0, logic)
	check(absf(angle_difference(s.angle(2), was)) < 1e-6, "a part stops where it is")
	s.update(1799.0, logic)
	var turns := s.turns(1)
	was = s.angle(0)
	s.update(1.0, logic)
	check(s.time < 5 and absf(angle_difference(s.angle(0), was - 12 * TAU / 60)) < 1e-5, "the clock restarts without a jump")
	check(absf(s.turns(1) - turns - 0.2) < 1e-6, "and keeps the turn count")


func teeth_mesh() -> void:
	# At every contact one cog has a tooth where the other has a gap, also while turning.
	fresh()
	mill()
	add("large_cog", Vector3(0, 0, 0), X)
	add("cog", Vector3(0, 1, 1), X)
	add("cog", Vector3(0, 2, 1), X)
	add("large_cog", Vector3(0, 0, -2), X)
	var s := sim()
	var worst := 0.0
	for tick in 20:
		s.update(0.37)
		for a in s.rpm.size():
			for e: Array in s._edges[a]:
				if is_nan(e[3]): continue
				var ta: float = RotationSim.teeth(s.shapes[s.part_of[a]].kind) * (e[3] - s.angle(a)) / TAU
				var tb: float = RotationSim.teeth(s.shapes[s.part_of[e[0]]].kind) * (e[3] + PI - s.angle(e[0])) / TAU
				worst = maxf(worst, absf(fposmod(ta + tb, 1.0) - 0.5))
	check(worst < 1e-3, "cog teeth stay in the gaps (off by %f)" % worst)


func scale() -> void:
	# 365 buildings, each a windmill, a drive train of 16 parts and a millstone.
	fresh()
	for i in 365:
		var o := Vector3((i % 20) * 24, 0, (i / 20) * 24)
		put(RotationParts.json("mech_windmill", o * 0.5 + Vector3(-0.75, 5.25, 0.25), -X))
		for k in 7: add("shaft", o + Vector3(k, 10, 0), X)
		add("gearbox", o + Vector3(7, 10, 0), Z)
		add("clutch", o + Vector3(7, 9, 0), Y)
		for k in range(2, 9): add("shaft", o + Vector3(7, k, 0), Y)
		put(RotationParts.json("mech_millstone", o * 0.5 + Vector3(3.75, 0.5, 0.25), Y))
	var t := Time.get_ticks_usec()
	var s := sim()
	var built := Time.get_ticks_usec() - t
	check(s.speed_of(decor.size()) != 0, "the last of 365 millstones turns")
	var logic := FakeLogic.new()
	s.update(0.016, logic)
	var solved := s.solves
	t = Time.get_ticks_usec()
	for f in 10000: s.update(0.016, logic)
	var idle := (Time.get_ticks_usec() - t) / 10000.0
	check(s.solves == solved, "turning costs no solving")
	logic.put(10, true)
	t = Time.get_ticks_usec()
	s.update(0.016, logic)
	var one := Time.get_ticks_usec() - t
	check(s.solves == solved + 1, "one clutch solves one network")
	print("365 mills, %d parts: build %.1f ms, idle %.2f us a frame, one clutch %.2f ms" % [decor.size(), built / 1000.0, idle, one / 1000.0])
	check(idle < 100, "idle machines stay under 0.1 ms a frame")


## Every part has a demo whose parts fit together and turn.
func demos() -> void:
	for type: String in RotationParts.PARTS:
		var scene := PartDemo.scene_of(type)
		var s := RotationSim.new(scene.parts, scene.get("links", []))
		var logic := FakeLogic.new()
		var still := 0
		var clashes := 0
		for d: Dictionary in scene.parts: s.use(d.id)
		s.set_worked(1, true)
		s.update(0.05, logic)
		for r in s.rpm.size(): if s.rpm[r] == 0: still += 1
		for a: Dictionary in scene.parts:
			for b: Dictionary in scene.parts:
				if a.id < b.id and RotationParts.clash(a, b): clashes += 1
		if type in ["mech_worker", "mech_walker", "mech_crane", "mech_engine"] or type in BuilderUi.CLOCKWORK: still = 0  # they take turns: see crane_tests, steam_tests and clock_tests
		check(still == 0 and clashes == 0, "demo of %s: %d parts still, %d clash" % [type, still, clashes])


# ---------- in a real building ----------
## A stone wall with a crank on it and a train of shafts to a second wall.
func _hall() -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(0, 0, 0, 4, 0, 6, false), "stone")
	w.place(BuilderOps.wall_run_keys(6, 0, 6, 4, 0, 6, false), "stone")
	return w


func in_a_building() -> void:
	var w := _hall()
	var wall := w.box_of(NodeKey.cell(0, 4, 1))
	var face := wall.get_center() + X * 0.25
	var ids: Array[int] = []
	ids.append(w.place_decor(RotationParts.place("mech_shaft", face, X)))
	while ids.size() < 5:
		var last: Dictionary = w.decor_by_id(ids[-1])
		var next := RotationParts.place("mech_shaft", RotationParts.shape_of(last).ends[1][0], X, 0, last)
		check(w.mounted(next), "shaft %d hangs on the one before" % ids.size())
		ids.append(w.place_decor(next))
	var alone := RotationParts.json("mech_shaft", face + Vector3(1.25, 0.5, 5), X)
	check(not w.mounted(alone), "a part in mid-air on its own is not held")
	check(w.links.is_empty() and BuilderOps.cost(w) > 0, "parts have a price")
	# Ends touch both walls: losing one leaves the train up, losing both drops it.
	w.carve(BuilderOps.wall_run_keys(0, 0, 0, 4, 0, 6, false))
	check(w.decor.size() == 5, "a train stays while its far end is held")
	w.carve(BuilderOps.wall_run_keys(6, 0, 6, 4, 0, 6, false))
	check(w.decor.is_empty(), "and falls with its last wall")
	w.undo()
	check(w.decor.size() == 5, "undo puts the whole train back")


func stamping() -> void:
	# Turned blueprints keep turning, belts included.
	var w := _hall()
	var at := Vector3(0.75, 1.25, 0.75)
	var a := w.place_decor(RotationParts.json("mech_windmill", at + Vector3(0.5, 0, 0), -X))
	w.place_decor(RotationParts.json("mech_gearbox", at + Vector3(1.5, 0, 0), Z))
	w.place_decor(RotationParts.json("mech_pulley", at + Vector3(1.5, 0.5, 0), Y))
	var far := w.place_decor(RotationParts.json("mech_pulley", at + Vector3(0.5, 0.5, 1.0), Y))
	check(w.link_problem(3, far) == "" and w.link_problem(a, far) != "", "only pulleys take a belt")
	check(w.cycle_link(3, far) == "belt" and RotationSim.new(w.decor, w.links).speed_of(far) != 0, "the belt turns the far pulley")
	var part := Blueprint.make(w, w.all_nodes(), "mill")
	check(part.world.links.size() == 1, "a blueprint takes the belt")
	for r in 4:
		var turned := part.turn(r).world
		var s := RotationSim.new(turned.decor, turned.links)
		var same := s.rpm.size() == 4
		for v in s.rpm: same = same and absf(v) == 12.0
		check(same, "quarter turn %d still runs" % r)
	var saved: Dictionary = JsonText.parse(JsonText.stringify(w.serialize()))
	var copy := BuildWorld.new()
	copy.load_save(saved)
	check(copy.links.size() == 1 and copy.links[0].port == "belt" and copy.decor.size() == 4, "belts are saved")
	check(w.cycle_link(far, 3) == null and w.links.is_empty(), "linking back takes the belt off")


func with_logic() -> void:
	# lever -> clutch, and a sensor behind it -> lamp gate
	var w := BuildWorld.new()
	var crank := w.place_decor(RotationParts.json("mech_crank", Vector3(0.25, 0.25, 0.25), -X))
	var clutch := w.place_decor(RotationParts.json("mech_clutch", Vector3(0.75, 0.25, 0.25), X))
	var sensor := w.place_decor(RotationParts.json("mech_sensor", Vector3(1.25, 0.25, 0.25), X))
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(0, 0, 3), 0))
	var gate := w.place_decor(MachineCatalog.part_json("logic_or", Vector3(1, 0, 3), 0))
	check(w.link_problem(lever, clutch) == "" and w.link_problem(sensor, gate) == "" \
			and w.link_problem(clutch, gate) != "" and w.link_problem(lever, sensor) != "", "who sends and who listens")
	w.cycle_link(lever, clutch)
	w.cycle_link(sensor, gate)
	var logic := LogicSim.new(w)
	var turning := RotationSim.new(w.decor, w.links)
	var tick := func(n: int) -> void:
		for i in n:
			logic.update(0.05)
			turning.update(0.05, logic)
	turning.use(crank)
	tick.call(4)
	check(logic.signal_of(gate), "a turning shaft switches a gate through its sensor")
	logic.use(lever)
	tick.call(4)
	check(turning.speed_of(clutch) != 0 and turning.speed_of(sensor) == 0, "a lever opens the clutch")
	check(not logic.signal_of(gate), "and the sensor falls silent")


func pawn_work() -> void:
	var w := BuildWorld.new()
	w.place_decor(RotationParts.place("mech_treadwheel", Vector3(3.1, 0, 3.1), Y))
	var st := Stations.derive(w)
	check(st.size() == 1 and st[0].tag == "treadwheel" and Stations.pawn_tag(2, st) == "treadwheel" \
			and Stations.pawn_tag(3, st) == "storage", "a pawn walks the treadwheel")
	check(RotationParts.worker_zone(w.decor[0]).has_point(st[0].approach), "and stands inside it to work")
	var nav := NavGrid.of(w)
	check(nav.spot_for(st[0], nav.ways_from(nav.nearest(Vector3(3, 0, 8)))) >= 0, "and can walk in")
	w.place_decor(RotationParts.place("mech_millstone", Vector3(8.1, 0, 8.1), Y))
	nav = NavGrid.of(w)
	check(nav.point_of(nav.nearest(Vector3(8.25, 0, 8.25))).distance_to(Vector3(8.25, 0, 8.25)) > 0.7, "nobody walks through a millstone")
