## The ready-made machines: each stands, runs and comes apart, whichever way it is turned.
extends RefCounted

const OFF := Vector3i(3, 0, -7)  ## cells; away from the origin


## A placed machine with every sim running, as in the builder.
class Shop:
	var w := BuildWorld.new()
	var fell: Array[int] = []
	var logic: LogicSim
	var turning: RotationSim
	var power: ElectricSim
	var movers: Movers
	var clock: Clockwork

	func _init(b: Blueprint, r: int) -> void:
		var part := b.turn(r)
		if w.stamp_problem(part, OFF) == "":
			fell = w.stamp(part, OFF)
		start()

	func start() -> void:
		logic = LogicSim.new(w, false, logic)
		turning = RotationSim.new(w.decor, w.links, turning)
		power = ElectricSim.new(w.decor, w.links, power)
		movers = Movers.new(turning, w.decor, w.links, w, movers)
		clock = Clockwork.new(turning, w.decor, null, w, clock)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			turning.update(1 / 60.0, logic)
			movers.update(1 / 60.0, [], logic)
			clock.update(1 / 60.0, [], [], logic)
			logic.update(1 / 60.0)
			power.update(1 / 60.0, turning, logic)

	func of(type: String) -> Array[int]:
		var ids: Array[int] = []
		for d: Dictionary in w.decor:
			if d.type == type:
				ids.append(DecorShape.id_of(d))
		return ids

	func use(type: String, i := 0) -> void:
		var id := of(type)[i]
		if not logic.use(id) and not turning.use(id):
			clock.use(id)

	func rpm(type: String) -> float:
		return absf(turning.rpm[turning.first[turning._index[of(type)[0]]]])


static func run(t: TestRun) -> void:
	for name: String in ExampleMachines.ABOUT:
		_stands(t, name)
	var works := {
		"Night lamp": _night_lamp, "Blinking lights": _blinking_lights, "Combination lock": _combination_lock,
		"Airlock": _airlock, "Hand mill": _hand_mill, "Treadwheel saw": _treadwheel_saw, "Crank gate": _crank_gate, "Counterweight bridge": _counterweight_bridge,
		"Windmill lift": _windmill_lift, "Trapped chest": _trapped_chest, "Shock floor": _shock_floor,
	}
	t.check(works.keys() == ExampleMachines.ABOUT.keys(), "examples: every one is tested")
	for name: String in works:
		for r in 4:
			var ok: String = works[name].call(Shop.new(ExampleMachines.find(name), r))
			t.check(ok == "", "%s: works at turn %d %s" % [name, r, ok])


static func _stands(t: TestRun, name: String) -> void:
	var b := ExampleMachines.find(name)
	var parts := b.world.decor.size()
	var links := b.world.links.size()
	t.check(ExampleMachines.find(name) == b and Blueprint.parse(b.to_text()).error == "", "%s: is a blueprint" % name)
	for r in 4:
		var shop := Shop.new(b, r)
		var w := shop.w
		t.check(shop.fell.is_empty() and w.cells.size() == b.world.cells.size() and w.decor.size() == parts
				and w.links.size() == links, "%s: placed whole, turn %d" % [name, r])
		var clashes := []
		for i in w.decor.size():
			for j in i:
				var p: Dictionary = w.decor[i]
				var q: Dictionary = w.decor[j]
				if RotationParts.clash(p, q) if RotationParts.is_part(p.type) or RotationParts.is_part(q.type) \
						else DecorShape.bounds(p).grow(-0.005).intersects(DecorShape.bounds(q).grow(-0.005)):
					clashes.append([p.type, q.type])
		t.check(clashes.is_empty(), "%s: no two parts in one place, turn %d %s" % [name, r, clashes])
		t.check(w.decor.all(func(d: Variant) -> bool: return MachineCatalog.def_of(d) == null or w.mounted(d)),
				"%s: every part holds on to something, turn %d" % [name, r])
		for n in shop.turning.nets:
			t.check(n.state == RotationSim.State.OK, "%s: nothing jams, turn %d" % [name, r])
		# Copied out of a building it is whole again.
		var copy := Blueprint.make(w, w.all_nodes(), name)
		t.check(copy.world.decor.size() == parts and copy.world.links.size() == links, "%s: can be copied, turn %d" % [name, r])
		w.undo()
		t.check(w.decor.is_empty() and w.all_nodes().is_empty(), "%s: one undo takes it away, turn %d" % [name, r])
	# Any one part comes out and leaves the rest.
	for d: Dictionary in b.world.decor:
		var w := Shop.new(b, 0).w
		w.remove_decor(DecorShape.id_of(d))
		t.check(w.decor.size() == parts - 1, "%s: the %s comes out alone (%d of %d left)" % [name, d.type, w.decor.size(), parts])


# Each returns "" or what went wrong.
static func _night_lamp(s: Shop) -> String:
	var lamp := s.of("torch")[0]
	s.run(0.5)
	if s.logic.light_on(lamp):
		return "burns by day"
	s.logic.set_night(true)
	s.run(0.5)
	if not s.logic.light_on(lamp):
		return "dark at night"
	s.use("logic_lever")
	s.run(0.5)
	return "the lever does nothing" if s.logic.light_on(lamp) else ""


static func _blinking_lights(s: Shop) -> String:
	var lamps := s.of("torch")
	var flips := 0
	var was := s.logic.light_on(lamps[0])
	for i in 80:
		s.run(0.1)
		flips += int(s.logic.light_on(lamps[0]) != was)
		was = s.logic.light_on(lamps[0])
	if flips < 6 or flips > 9:
		return "%d flips in 8 s" % flips
	s.use("logic_lever")
	s.run(2)
	was = s.logic.light_on(lamps[0])
	for i in 30:
		s.run(0.1)
		if s.logic.light_on(lamps[0]) != was:
			return "does not stop"
	return ""


static func _combination_lock(s: Shop) -> String:
	var door := s.of("mech_door")[0]
	for code in 8:
		for i in 3:
			if s.logic.signal_of(s.of("logic_lever")[i]) != bool(code >> i & 1):
				s.use("logic_lever", i)
		s.run(1.5)
		if s.logic.openness(door) != (1.0 if code == 0b101 else 0.0):
			return "wrong for code %d" % code
	return ""


static func _airlock(s: Shop) -> String:
	var doors := s.of("mech_door")
	s.run(1)
	for i in 3:
		var first := s.logic.openness(doors[0])
		if first + s.logic.openness(doors[1]) != 1 or (i == 0 and first != 1):
			return "not one door open"
		s.use("logic_button", i)
		s.run(2.5)
		if s.logic.openness(doors[0]) == first:
			return "button %d does nothing" % i
	return ""


static func _hand_mill(s: Shop) -> String:
	s.use("mech_crank")
	s.run(1)
	return "" if absf(s.rpm("mech_millstone") - 6) < 0.01 else "the stone turns at %.1f" % s.rpm("mech_millstone")


static func _treadwheel_saw(s: Shop) -> String:
	if s.rpm("mech_saw") != 0:
		return "turns by itself"
	s.turning.set_worked(s.of("mech_treadwheel")[0], true)
	s.run(0.5)
	return "" if absf(s.rpm("mech_saw") - 16) < 0.01 else "the saw turns at %.1f" % s.rpm("mech_saw")


static func _crank_gate(s: Shop) -> String:
	var gate := s.of("mech_portcullis")[0]
	for i in 2:
		s.use("mech_crank")
		s.run(4.5)
	if s.logic.openness(gate) != 1:
		return "raised %.2f" % s.logic.openness(gate)
	s.use("logic_lever")
	for i in 2:
		s.use("mech_crank")
		s.run(4.5)
	return "" if s.logic.openness(gate) == 0 else "lowered to %.2f" % s.logic.openness(gate)


static func _counterweight_bridge(s: Shop) -> String:
	var up := func() -> float: return s.movers.find(s.of("mech_bridge")[0]).pos
	s.run(1)
	if up.call() != 0:
		return "up before the stone drops"
	s.use("mech_weight")
	s.run(16)
	if up.call() != 1:
		return "the stone only raises it to %.2f" % up.call()
	for i in 2:
		s.use("mech_crank")
		s.run(5)
	if up.call() != 0:
		return "the crank leaves it at %.2f" % up.call()
	s.use("mech_weight")
	s.run(16)
	return "" if up.call() == 1 else "the stone was not wound up"


static func _windmill_lift(s: Shop) -> String:
	var lift := s.movers.movers[0]
	for want: Array in [[-1, 0.0], [0, 3.0], [1, 0.0], [1, 3.0]]:
		if want[0] >= 0:
			s.use("logic_lever", want[0])
		s.run(12)
		if absf(lift.pos - want[1]) > 0.01:
			return "at %.2f, not %.0f" % [lift.pos, want[1]]
	return ""


static func _trapped_chest(s: Shop) -> String:
	var traps := s.of("trap_spikes") + s.of("trap_flame")
	s.run(1)
	s.use("logic_lever")
	s.run(0.2)
	s.use("logic_chest")
	s.run(2)
	if traps.any(func(id: int) -> bool: return s.logic.strikes_of(id) > 0):
		return "not safe with the lever on"
	s.use("logic_chest")
	s.use("logic_lever")
	s.run(1)
	s.use("logic_chest")
	s.run(1)
	return "" if traps.all(func(id: int) -> bool: return s.logic.strikes_of(id) > 0) else "does not strike"


static func _shock_floor(s: Shop) -> String:
	var plates := s.of("trap_shock")
	var live := func() -> int: return plates.filter(s.power.live).size()
	s.run(0.2)
	if live.call() != 0:
		return "live with the lever off"
	s.use("logic_lever")
	s.run(1)
	if live.call() != 2:
		return "%d live" % live.call()
	s.run(45)
	if live.call() != 0:
		return "the battery never runs dry"
	s.use("mech_crank")
	s.run(2)
	return "" if live.call() == 2 else "the crank does not bring it back"
