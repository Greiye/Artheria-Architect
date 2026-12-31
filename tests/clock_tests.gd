## Clockwork: treadles, drop weights, bells, glasses, water clocks, ratchets,
## counterweights, cams, rods, escapements, governors, pulley blocks and sluices.
extends RefCounted

const X := Vector3.RIGHT
const Z := Vector3.BACK


## Parts along x at one height, and the works that run them.
class Rig:
	var w := BuildWorld.new()
	var works := MachineWorks.new()
	var feet := PackedVector3Array()
	var heard := []

	func _init() -> void:
		works.heard.connect(func(_id: int, what: String, _at: Vector3) -> void: heard.append(what))

	func put(type: String, cell: Vector3, dir := X, extra := {}) -> int:
		var id := w.place_decor(RotationParts.json(type, (cell + Vector3.ONE * 0.5) * 0.5, dir))
		for field: String in extra:
			w.set_decor_field(id, field, extra[field])
		return id

	func gate(at: Vector3) -> int:
		return w.place_decor(MachineCatalog.part_json("mech_portcullis", at, 0))

	func start() -> void:
		works.set_up(w)

	func run(seconds: float) -> void:
		var who := PackedInt64Array(range(feet.size()))
		for i in roundi(seconds * 60):
			works.step(1 / 60.0, who, feet)

	func rpm(id: int, side := 0) -> float:
		return works.turning.speed_of(id, side)

	func piece(id: int) -> Clockwork.Piece:
		return works.clock.find(id)


static func run(t: TestRun) -> void:
	for part: Callable in [_treadle, _weight, _weight_by_hand, _balance, _bell, _hourglass, _water_clock, _ratchet, _counterweight, _cam, _rod,
			_escapement, _governor, _block, _sluice, _placing, _looks, _demos, _tower, _tells]:
		var r := Rig.new()
		part.call(t, r)
		r.works.free()


static func _treadle(t: TestRun, r: Rig) -> void:
	var plate := r.put("mech_treadle", Vector3(0, 0, 0))
	var winch := r.put("mech_winch", Vector3(1, 0, 0))
	var gate := r.gate(Vector3(0.75, 0, -3))
	t.check(r.w.link_problem(winch, gate) == "", "treadle: the winch takes a rope")
	r.w.cycle_link(winch, gate)
	r.start()
	r.run(1)
	t.check(r.rpm(plate) == 0, "treadle: stands while nobody is on it")
	r.feet = [Clockwork.plate_box(RotationParts.shape_of(r.w.decor_by_id(plate))).get_center()]
	r.run(1)
	t.check(r.rpm(plate) != 0, "treadle: a step turns its shaft")
	r.run(7)
	t.check(r.works.sim.openness(gate) == 1 and r.rpm(plate) == 0, "treadle: opens a gate without a signal, then stands (%s)" % r.works.sim.openness(gate))
	r.feet = []
	r.run(7)
	t.check(r.works.sim.openness(gate) == 0 and r.rpm(plate) == 0, "treadle: stepping off lets it down (%s)" % r.works.sim.openness(gate))
	var crate := MachineCatalog.part_json("mech_crate", Clockwork.plate_box(RotationParts.shape_of(r.w.decor_by_id(plate))).get_center(), 0)
	r.w.place_decor(crate)
	r.start()
	r.run(1)
	t.check(r.piece(plate).weighed, "treadle: a crate holds it down")


static func _weight(t: TestRun, r: Rig) -> void:
	var weight := r.put("mech_weight", Vector3(0, 9, 0), X, {"rise": 8.0})
	var shaft := r.put("mech_shaft", Vector3(1, 9, 0))
	var crank := r.put("mech_crank", Vector3(2, 9, 0))
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(5, 0, 5), 0))
	t.check(r.w.link_problem(lever, weight) == "", "weight: takes a signal")
	r.w.cycle_link(lever, weight)
	r.start()
	var room := r.piece(weight).reach
	t.check(absf(room - 4.05) < 0.06, "weight: the ground stops it (%s m)" % room)
	r.run(1)
	t.check(r.rpm(shaft) == 0, "weight: held until the signal comes")
	r.works.use(lever)
	r.run(2)
	t.check(absf(r.rpm(shaft)) == 16, "weight: a signal lets it fall")
	var fallen := r.piece(weight).pos
	r.start()
	t.check(r.piece(weight).pos == fallen and r.piece(weight).falling, "weight: an edit doesn't stop it")
	r.run(20)
	t.check(r.rpm(shaft) == 0 and r.piece(weight).pos == room and r.heard.has("thud"), "weight: lies on the ground, shaft still")
	r.run(1)
	t.check(not r.piece(weight).falling, "weight: a signal that stays on doesn't drop it again")
	for i in 5:
		r.works.use(crank)
		r.run(4)
	t.check(r.piece(weight).pos == 0, "weight: a crank winds it up (%s)" % r.piece(weight).pos)
	r.run(5)
	r.works.clock.start_round(r.works.movers)
	t.check(r.works.use(weight), "weight: goes by hand")
	r.run(3)
	t.check(r.piece(weight).pos > 0.5, "weight: falls by hand")
	r.works.clock.end_round(r.works.movers)
	r.run(1)
	t.check(r.piece(weight).pos == 0 and r.rpm(shaft) == 0, "weight: wound up again after a round")


static func _weight_by_hand(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(-1, 10, 0), -X)
	var weight := r.put("mech_weight", Vector3(0, 10, 0), X, {"rise": 8.0})
	r.start()
	r.works.use(weight)
	r.run(6)
	var p := r.piece(weight)
	t.check(absf(p.pos - 1.6) < 0.02 and r.rpm(weight) == 16, "weight: turns its shaft 16 times a minute, a metre a turn (%.2f)" % p.pos)
	r.works.use(weight)
	r.run(2)
	t.check(absf(p.pos - 1.6) < 0.04 and r.rpm(weight) == 0, "weight: used again, it stops")
	r.feet = [Vector3(0.25, 0, 0.25)]
	r.works.use(weight)
	r.run(12)
	t.check(p.held and p.pos > 2 and p.pos < 3 and r.rpm(weight) == 0, "weight: stops above someone's head (%.2f)" % p.pos)
	r.feet = [Vector3(1.5, 0, 0.25)]
	r.run(12)
	t.check(p.pos == p.reach and r.rpm(weight) == 0 and not p.falling, "weight: goes on when they have left, and lands")
	r.works.use(crank)
	r.run(6)
	t.check(absf(p.pos - (p.reach - 1.6)) < 0.05, "weight: a crank winds it up, and it stays there (%.2f)" % p.pos)
	r.works.use(weight)
	r.works.use(crank)
	var low := p.pos
	r.run(2)
	t.check(p.pos < low and r.rpm(weight) == -24, "weight: a crank that turns against it wins (%.2f, %s)" % [p.pos, r.rpm(weight)])
	var save := r.w.serialize()
	for d: Dictionary in save.decor:
		if d.type == "mech_weight":
			d.type = "mech_hanging_weight"
			d.erase("rise")
	var copy := BuildWorld.new()
	copy.load_save(save)
	t.check(copy.decor[1].type == "mech_weight" and Clockwork.fall_of(copy.decor[1]) == 8, "weight: a saved hanging counterweight loads as one")


static func _balance(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(-1, 10, 0), -X)
	var between := r.put("mech_shaft", Vector3(0, 10, 0))
	var bridge := r.put("mech_bridge", Vector3(1, 10, 0))
	for balanced: bool in [false, true]:
		if balanced:
			r.w.remove_decor(between)
			r.put("mech_weight", Vector3(0, 10, 0))
		r.start()
		r.run(5)
		r.works.use(crank)
		r.run(0.1)
		t.check((r.rpm(bridge) != 0) == balanced, "weight: a crank turns a bridge %s" % ("with one" if balanced else "not without one"))


static func _bell(t: TestRun, r: Rig) -> void:
	r.put("mech_worker", Vector3(-1, 8, 0), -X)
	var worker: int = r.w.decor[0].id
	var end: Vector3 = RotationParts.shape_of(r.w.decor_by_id(worker)).ends[0][0]
	var bell := r.w.place_decor(RotationParts.json("mech_bell", end + X * 0.25, X))
	r.start()
	r.run(15.5)  # 16 rpm
	t.check(r.heard.count("bell") == 4 and r.piece(bell).kind == RotationParts.Kind.BELL, "bell: rings once a turn (%d)" % r.heard.count("bell"))


static func _hourglass(t: TestRun, r: Rig) -> void:
	var glass := r.put("mech_hourglass", Vector3(0, 1, 0), X, {"time": 5.0})
	var gate := r.gate(Vector3(4, 0, 0))
	t.check(r.w.link_problem(glass, gate) == "", "hourglass: sends a signal")
	r.w.cycle_link(glass, gate)
	r.start()
	r.run(2)
	t.check(not r.works.sim.signal_of(glass), "hourglass: off until it was turned over")
	t.check(r.works.use(glass), "hourglass: turned by hand")
	r.run(4)
	t.check(not r.works.sim.signal_of(glass) and r.piece(glass).left > 1, "hourglass: the sand runs")
	r.run(3)
	t.check(r.works.sim.signal_of(glass) and r.works.sim.openness(gate) > 0, "hourglass: run out, the gate opens")
	r.works.use(glass)
	r.run(2)
	t.check(not r.works.sim.signal_of(glass), "hourglass: turned over, the signal ends")
	r.works.use(glass)
	r.run(1.1)
	t.check(absf(r.piece(glass).left - 1.0) < 0.2, "hourglass: turned half-way it runs back what had fallen (%s)" % r.piece(glass).left)
	r.w.place_decor(RotationParts.json("mech_worker", Vector3(-0.25, 0.5, 0.0), -X))
	var own: RotationParts.Shape = RotationParts.shape_of(r.w.decor[-1])
	r.w.decor[-1].merge(RotationParts.json("mech_worker", own.centre + Vector3(0, 0.75, 0.25) - own.ends[0][0], -X), true)
	r.start()
	r.heard.clear()
	r.run(30)
	t.check(r.heard.count("click") in [4, 5], "hourglass: a shaft turns it over each time it is empty (%d)" % r.heard.count("click"))


static func _water_clock(t: TestRun, r: Rig) -> void:
	var clock := r.put("mech_water_clock", Vector3(0, 1, 0), X, {"time": 15.0})
	t.check(FlowSim.holds_of(r.w.decor_by_id(clock)) == "water", "water clock: starts full")
	r.start()
	r.run(1)
	t.check(absf(r.rpm(clock)) == 4, "water clock: turns")
	r.run(20)
	t.check(absf(r.rpm(clock)) == 4, "water clock: outside Play it doesn't run out")
	r.works.flow.start()
	r.run(14)
	t.check(absf(r.rpm(clock)) == 4, "water clock: runs its time")
	r.run(2)
	t.check(r.rpm(clock) == 0, "water clock: then it is empty")
	r.works.use(clock)
	r.run(1)
	t.check(absf(r.rpm(clock)) == 4, "water clock: filled by hand")
	r.works.flow.stop()


static func _ratchet(t: TestRun, r: Rig) -> void:
	var left := r.put("mech_crank", Vector3(0, 1, 0), -X)
	var ratchet := r.put("mech_ratchet", Vector3(1, 1, 0))
	var far := r.put("mech_shaft", Vector3(2, 1, 0))
	r.start()
	r.works.use(left)
	r.run(1)
	var passes := r.rpm(far) != 0
	r.w.set_decor_field(left, "inv", true)
	r.start()
	r.works.use(left)
	r.run(1)
	t.check(passes != (r.rpm(far) != 0) and r.rpm(ratchet) != 0, "ratchet: passes one way only")
	r.w.set_decor_field(ratchet, "inv", true)
	r.start()
	r.works.use(left)
	r.run(1)
	t.check(passes == (r.rpm(far) != 0), "ratchet: the other way after Adjust")
	# A crank on each side: the slower one is overrun, not jammed.
	r.w.set_decor_field(left, "inv", null)
	r.w.set_decor_field(ratchet, "inv", null if passes else true)
	var right := r.put("mech_crank", Vector3(3, 1, 0), X, {"inv": true, "rpm": 48.0})
	r.start()
	r.works.use(left)
	r.works.use(right)
	r.run(0.5)
	t.check(absf(r.rpm(left)) == 24 and absf(r.rpm(right)) == 48, "ratchet: a faster far side runs free (%s, %s)" % [r.rpm(left), r.rpm(right)])


static func _counterweight(t: TestRun, r: Rig) -> void:
	r.put("mech_crank", Vector3(0, 4, 0), -X)
	var bridge := r.put("mech_bridge", Vector3(1, 4, 0))
	r.start()
	r.works.use(1)
	r.run(0.5)
	var crank: int = r.w.decor[0].id
	r.works.use(crank)
	r.run(0.5)
	t.check(r.works.turning.net_of(bridge).state == RotationSim.State.OVERLOADED, "counterweight: a crank can't lift a bridge")
	r.put("mech_counterweight", Vector3(2, 4, 0))
	r.start()
	r.works.use(crank)
	r.run(0.5)
	t.check(r.rpm(bridge) != 0 and r.works.turning.net_of(bridge).load == 12, "counterweight: with one it can (%s)" % r.works.turning.net_of(bridge).load)
	r.put("mech_saw", Vector3(3, 4, 0))
	r.start()
	r.works.use(crank)
	r.run(0.5)
	t.check(absf(r.works.turning.net_of(bridge).load - 21.6) < 0.01, "counterweight: is no help to a saw")


static func _cam(t: TestRun, r: Rig) -> void:
	var clock := r.put("mech_crank", Vector3(0, 1, 0), -X, {"rpm": 12.0})
	var cam := r.put("mech_cam", Vector3(1, 1, 0), X, {"lobes": 3.0})
	r.start()
	var rises := 0
	var was := false
	for i in 60 * 10:
		if i % 60 == 0:
			r.works.use(clock)
		r.run(1 / 60.0)
		rises += int(r.works.sim.signal_of(cam) and not was)
		was = r.works.sim.signal_of(cam)
	t.check(rises in [6, 7], "cam: three signals a turn (%d in two turns)" % rises)


static func _rod(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(0, 3, 0), -X, {"rpm": 12.0})
	var rod := r.put("mech_rod", Vector3(1, 3, 0), X)
	var s := RotationParts.shape_of(r.w.decor_by_id(rod))
	var cell := Vector3i(((s.centre + s.face * 0.5) * 2).floor())
	r.w.place(TestRun.block(1, 0, -1, 2, 4, 0) + TestRun.block(1, 0, 1, 2, 4, 2), "stone")
	var problem := r.w.attach(rod, [NodeKey.cell(cell.x, cell.y, cell.z)])
	t.check(problem == "", "rod: carries a block in front of it (%s)" % problem)
	r.start()
	var m := r.works.movers.find(rod)
	var far := 0.0
	var backs := 0
	var last := 0.0
	var out := true
	for i in 60 * 10:
		if i % 60 == 0:
			r.works.use(crank)
		r.run(1 / 60.0)
		far = maxf(far, m.pos)
		if out != (m.pos >= last):
			out = not out
			backs += 1
		last = m.pos
	t.check(absf(far - 1.0) < 0.01 and backs in [3, 4], "rod: out and back once a turn (%s m, %d)" % [far, backs])
	t.check(Movers.pose(m, 1).origin.is_equal_approx(s.face), "rod: pushes across its shaft")


static func _escapement(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(0, 3, 0), -X)
	var beat := r.put("mech_escapement", Vector3(1, 3, 0), X)
	var hand := r.put("mech_shaft", Vector3(2, 3, 0))
	r.start()
	r.run(2)
	t.check(r.rpm(hand) == 0 and not r.heard.has("tick"), "escapement: hangs still without a drive")
	for speed: float in [24.0, 48.0]:
		r.w.set_decor_field(crank, "rpm", speed)
		r.start()
		r.heard.clear()
		var from := r.works.turning.turns(hand)
		for i in 8:
			r.works.use(crank)
			r.run(1)
		r.run(0.5)
		var made := r.works.turning.turns(hand) - from
		t.check(absf(made - 1) < 0.14 and r.heard.count("tick") in [7, 8, 9], "escapement: a turn in eight beats, driven at %d (%s)" % [speed, made])
	t.check(r.rpm(beat, 1) == 0 or r.rpm(beat, 0) != 0, "escapement: its sides turn apart")


static func _governor(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(0, 3, 0), -X, {"rpm": 48.0})
	var governor := r.put("mech_governor", Vector3(1, 3, 0), X)
	r.start()
	r.works.use(crank)
	r.run(0.2)
	t.check(absf(r.rpm(crank)) == 16, "governor: holds its shaft at 16 rpm")
	r.w.set_decor_field(governor, "rpm", 24.0)
	r.start()
	r.works.use(crank)
	r.run(0.2)
	t.check(absf(r.rpm(crank)) == 24, "governor: or at what it is set to")
	r.w.set_decor_field(crank, "rpm", 8.0)
	r.start()
	r.works.use(crank)
	r.run(0.2)
	t.check(absf(r.rpm(crank)) == 8, "governor: leaves a slower one alone")


static func _block(t: TestRun, r: Rig) -> void:
	var crank := r.put("mech_crank", Vector3(0, 3, 0), -X)
	var winch := r.put("mech_winch", Vector3(1, 3, 0))
	var block := r.put("mech_block", Vector3(5, 9, 0))
	var gate := r.gate(Vector3(4, 0, 0))
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(9, 0, 5), 0))
	t.check(r.w.link_problem(winch, block) == "" and r.w.link_problem(block, gate) == "" and r.w.link_problem(block, lever) != "", "pulley block: a rope goes over it")
	r.w.cycle_link(winch, block)
	r.w.cycle_link(block, gate)
	r.start()
	var m := r.works.movers.find(winch)
	t.check(m.gates == [gate] and m.share == 0.5, "pulley block: the winch holds the gate behind it")
	r.w.set_decor_field(winch, "inv", true)
	for i in 2:
		r.start()
		r.works.use(crank)
		r.run(2.5)
		if r.works.movers.find(winch).pos > 0:
			break
		r.w.set_decor_field(winch, "inv", null)
	t.check(r.works.turning.net_of(winch).load == 12, "pulley block: half the load")
	t.check(absf(r.works.movers.find(winch).pos - 0.5) < 0.02 and r.works.sim.openness(gate) > 0.15, "pulley block: at half the speed (%s)" % r.works.movers.find(winch).pos)


## Two basins with a wall between them, one full.
static func _sluice(t: TestRun, r: Rig) -> void:
	r.w.place(TestRun.block(0, 0, 0, 13, 5, 7), "stone")
	r.w.carve(TestRun.block(1, 1, 1, 6, 5, 6) + TestRun.block(7, 1, 1, 12, 5, 6))
	r.w.pour_liquid(TestRun.block(1, 1, 1, 6, 4, 6), 0)
	var face := Vector3(3.0, 0.75, 1.75)
	var part := RotationParts.place("mech_sluice", face, Vector3.LEFT)
	t.check(not part.is_empty() and RotationParts.shape_of(part).face == X, "sluice: faces the wall it is put on")
	var gate := r.w.place_decor(part)
	r.start()
	var basins := Basins.new(r.w)
	r.works.flow.start(basins.find)
	var here := r.works.flow.sluices[0].here.end.vessel
	var there := r.works.flow.sluices[0].there.end.vessel
	t.check(here != null and there != null and here != there and here.volume > 0 and there.volume == 0, "sluice: finds the pool on either side")
	var sum := r.works.flow.total()
	r.run(2)
	t.check(there.volume == 0, "sluice: shut, nothing runs")
	r.piece(gate).pos = 1
	r.run(20)
	t.check(absf(here.level() - there.level()) < 0.02, "sluice: open, both sides come level (%s, %s)" % [here.level(), there.level()])
	t.check(absf(r.works.flow.total() - sum) < 1e-6, "sluice: no water is lost")
	r.works.flow.stop()


static func _placing(t: TestRun, _r: Rig) -> void:
	var bad := []
	for type: String in ["mech_treadle", "mech_weight", "mech_bell", "mech_hourglass", "mech_water_clock", "mech_ratchet", "mech_counterweight",
			"mech_cam", "mech_rod", "mech_escapement", "mech_governor", "mech_sluice"]:
		var shaft := RotationParts.json("mech_shaft", Vector3(0.25, 3.25, 0.25), X)
		for turn in 2:
			var part := RotationParts.place(type, Vector3(0.5, 3.25, 0.25), X, turn, shaft)
			if part.is_empty() or not RotationParts.shape_of(part).ends.any(func(e: Array) -> bool: return e[0].is_equal_approx(Vector3(0.5, 3.25, 0.25))):
				bad.append([type, turn])
			elif RotationParts.clash(part, shaft):
				bad.append([type, "clash"])
			else:
				for i in 3:  # on the grid, as the next part has to meet it
					if absf(fposmod(RotationParts.shape_of(part).ends[0][0][i] * 4, 1)) > 0.001:
						bad.append([type, "grid"])
	t.check(bad.is_empty(), "clockwork: every part carries on a shaft %s" % [bad])
	var rod := RotationParts.place("mech_rod", Vector3(1, 2.25, 0.25), Vector3.LEFT)
	t.check(RotationParts.shape_of(rod).face == X, "rod: faces the blocks clicked")
	rod = RotationParts.place("mech_rod", Vector3(0.25, 3, 0.25), Vector3.DOWN)
	t.check(RotationParts.shape_of(rod).face == Vector3.UP, "rod: or lifts what is above it")
	t.check(RotationParts.place("mech_bell", Vector3(0.25, 3.5, 0.25), Vector3.UP, 0, RotationParts.json("mech_shaft", Vector3(0.25, 3.25, 0.25), Vector3.UP)).is_empty(), "bell: not on an upright shaft")


static func _looks(t: TestRun, _r: Rig) -> void:
	var heavy := {}
	var wrong := []
	for type: String in RotationParts.PARTS:
		var s := RotationParts.shape_of(RotationParts.json(type, Vector3.ONE * 0.25, X))
		if not (ClockView.MOVING.has(s.kind) or type in ["mech_ratchet", "mech_rod", "mech_block"]):
			continue
		var pieces := {}
		RotationView._pieces(s, 0, pieces)
		var n := 0
		for piece: String in pieces:
			n += RotationView.mesh_of(piece).surface_get_array_index_len(0) / 3 * pieces[piece].size()
		for piece: String in ClockView.MOVING.get(s.kind, []):
			n += RotationView.mesh_of(piece).surface_get_array_index_len(0) / 3
		heavy[type] = n
		if n > 240:
			wrong.append([type, n])
	print("  clockwork triangles: %s" % heavy)
	t.check(wrong.is_empty(), "clockwork: no part has more than 240 triangles %s" % [wrong])


## The little scene of each part runs for a round, and something in it moves.
static func _demos(t: TestRun, _r: Rig) -> void:
	var still := []
	for type in BuilderUi.CLOCKWORK:
		var scene := PartDemo.scene_of(type)
		var sim := RotationSim.new(scene.parts, scene.get("links", []))
		var clock := Clockwork.new(sim, scene.parts)
		var signals := PartDemo.Signals.new()
		var turned := false
		for step: int in scene.lines.size():
			if scene.has("act"):
				scene.act.call(sim, signals, step)
			for p in clock.pieces:
				if p.kind == RotationParts.Kind.WEIGHT and step == 0:
					clock.use(p.id)
			for i in 150:
				var feet := []
				if type == "mech_treadle" and step == 0:
					feet = [Clockwork.plate_box(clock.pieces[0].shape).get_center()]
				sim.update(1 / 60.0, signals)
				clock.update(1 / 60.0, feet, [], signals)
				if type != "mech_block" and sim.speed_of(scene.parts.filter(func(d: Dictionary) -> bool: return d.type == type)[0].id) != 0 \
						or type == "mech_block" and sim.speed_of(3) != 0:
					turned = true
		if not turned:
			still.append(type)
	t.check(still.is_empty(), "clockwork: every demo turns %s" % [still])


## The clock tower scene does what its message says.
static func _tower(t: TestRun, r: Rig) -> void:
	r.w = Scenes.make("clocktower").world
	var of := func(type: String) -> Array:
		return r.w.decor.filter(func(d: Dictionary) -> bool: return d.type == type).map(func(d: Dictionary) -> int: return int(d.id))
	var clashes := []
	var parts := r.w.decor.filter(func(d: Dictionary) -> bool: return RotationParts.is_part(d.type))
	for i in parts.size():
		for j in i:
			if RotationParts.clash(parts[i], parts[j]):
				clashes.append([parts[i].type, parts[j].type])
	t.check(clashes.is_empty(), "clock tower: nothing in the way of anything %s" % [clashes])
	t.check(BuilderUi.CLOCKWORK.all(func(type: String) -> bool: return not of.call(type).is_empty()), "clock tower: has one of each part")
	r.start()
	var basins := Basins.new(r.w)
	r.works.flow.start(basins.find)
	r.works.clock.start_round(r.works.movers)
	r.run(20)
	t.check(r.heard.count("bell") in [2, 3] and absf(r.rpm(of.call("mech_governor")[0])) == 12, "clock tower: the bell strikes (%d, %s)" % [r.heard.count("bell"), r.rpm(of.call("mech_governor")[0])])
	var gates: Array = of.call("mech_portcullis")
	r.feet = [Clockwork.plate_box(RotationParts.shape_of(r.w.decor_by_id(of.call("mech_treadle")[0]))).get_center()]
	r.run(8)
	t.check(r.works.sim.openness(gates[0]) == 1 and r.works.sim.openness(gates[1]) == 0, "clock tower: the treadle opens the left gate")
	r.feet = [Vector3(0, 0, 2.25)]
	r.run(1)
	r.feet = []
	r.run(35)
	t.check(r.works.sim.openness(gates[0]) == 0 and r.works.sim.openness(gates[1]) == 1, "clock tower: the tripwire opens the middle one (%s, %s, %s)"
			% [r.works.sim.openness(gates[0]), r.works.sim.openness(gates[1]), r.piece(of.call("mech_weight")[0]).pos])
	r.works.use(of.call("mech_hourglass")[0])
	for i in 4:
		for crank: int in of.call("mech_crank"):
			if r.w.decor_by_id(crank).has("rpm"):
				r.works.use(crank)
		r.run(5)
	t.check(r.works.sim.openness(of.call("mech_door")[0]) == 1, "clock tower: the hourglass opens the door")
	r.run(30)
	var rod: int = of.call("mech_rod")[0]
	t.check(r.piece(of.call("mech_sluice")[0]).pos == 1 and r.works.movers.find(rod) != null, "clock tower: the crank opens the sluice")
	r.works.flow.stop()
	var table: Dictionary = MachineTable.bake(r.w)
	var baked: Array = table.parts.filter(func(d: Dictionary) -> bool: return d.type == "mech_weight")
	t.check(baked[0].reach > 6.5, "clock tower: the export says how far the weight falls (%s)" % baked[0].reach)
	for what: String in ClockSound.LOUD:
		t.check(ClockSound.tone(what).data.size() > 1000, "clock tower: %s has a sound" % what)


## Every prop and part has something to say when the mouse is on it.
static func _tells(t: TestRun, _r: Rig) -> void:
	var mute := []
	for type: String in BuilderCatalog.decor.keys() + MachineCatalog.parts.keys():
		var about := PartInfo.about(type)
		if PartInfo.name_of(type) in ["", "Unknown part"] or about.length() < 10 or not about.ends_with(".") or PartInfo.facts(type).size() < 2:
			mute.append([type, about])
	t.check(mute.is_empty(), "hover: all %d props and parts have a text %s" % [BuilderCatalog.decor.size() + MachineCatalog.parts.size(), mute])
	t.check(PartInfo.hours([0, 1, 2, 5]) == "in hours 1 to 3 and 6 of the day" and PartInfo.hours([8, 9]) == "at night", "hover: opening hours in words")
