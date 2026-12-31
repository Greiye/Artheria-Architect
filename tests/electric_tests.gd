## Electricity: dynamos, cables, batteries, relays, and the traps that need them.
extends RefCounted

const State := ElectricSim.State


static func run(t: TestRun) -> void:
	_network(t)
	_battery(t)
	_crystal(t)
	_relay(t)
	_links(t)
	_turret(t)
	_scale(t)


## Parts in a row on the ground, two metres apart.
static func _add(w: BuildWorld, type: String, z := 0.0) -> int:
	return w.place_decor(MachineCatalog.part_json(type, Vector3(w.decor.size() * 2.0, 0, z), 0))


## A crank on a dynamo.
static func _drive(w: BuildWorld) -> Array[int]:
	var c := Vector3(0.25, 0.25, -5.75)
	return [w.place_decor(RotationParts.json("mech_crank", c, Vector3.FORWARD)),
			w.place_decor(RotationParts.json("mech_dynamo", c + Vector3.BACK * 0.5, Vector3.BACK))]


static func _run_for(s: ElectricSim, seconds: float, turning: RotationSim = null, logic: LogicSim = null) -> void:
	for i in roundi(seconds * 20):
		if turning != null:
			turning.update(0.05, logic)
		if logic != null:
			logic.update(0.05)
		s.update(0.05, turning, logic)


static func _network(t: TestRun) -> void:
	var w := BuildWorld.new()
	var ids := _drive(w)
	var floor_id := _add(w, "trap_shock")
	w.cycle_link(ids[1], floor_id)
	var turning := RotationSim.new(w.decor)
	var s := ElectricSim.new(w.decor, w.links)
	_run_for(s, 0.5, turning)
	t.check(not s.live(floor_id) and s.net_of(floor_id).state == State.SHORT, "power: none while the dynamo stands still")
	turning.use(ids[0])
	turning.update(0)
	_run_for(s, 1, turning)
	t.check(s.live(floor_id), "power: comes with the crank")
	_run_for(s, 4, turning)
	t.check(not s.live(floor_id), "power: and goes with it")
	var mill := BuildWorld.new()
	var c := Vector3(0.25, 4.25, 0.25)
	mill.place_decor(RotationParts.json("mech_windmill", c, Vector3.LEFT))
	var dynamo := mill.place_decor(RotationParts.json("mech_dynamo", c + Vector3.RIGHT, Vector3.RIGHT))
	var shocks := []
	for i in 7:
		shocks.append(_add(mill, "trap_shock"))
		mill.cycle_link(dynamo if i == 0 else shocks[i - 1], shocks[i])
	turning = RotationSim.new(mill.decor)
	s = ElectricSim.new(mill.decor, mill.links)
	_run_for(s, 0.2, turning)
	t.check(s.net_of(dynamo).supply == 24 and s.net_of(dynamo).demand == 28 and not s.live(shocks[0]),
			"power: one floor too many and none works")
	mill.remove_decor(shocks[6])
	s = ElectricSim.new(mill.decor, mill.links, s)
	_run_for(s, 0.2, turning)
	t.check(shocks.slice(0, 6).all(s.live), "power: a windmill's dynamo runs six shock floors")


static func _battery(t: TestRun) -> void:
	var w := BuildWorld.new()
	var battery := _add(w, "elec_battery")
	var shock := _add(w, "trap_shock")
	w.cycle_link(battery, shock)
	var s := ElectricSim.new(w.decor, w.links)
	_run_for(s, 37.5)
	t.check(s.live(shock) and absf(s.fullness(battery) - 0.5) < 0.01, "battery: half empty after 37.5 s of one shock floor")
	var solved := s.solves
	_run_for(s, 10)
	t.check(s.solves == solved, "battery: draining costs no solving")
	s = ElectricSim.new(w.decor, w.links, s)
	t.check(absf(s.fullness(battery) - 0.366) < 0.01, "battery: keeps its charge across an edit")
	_run_for(s, 30)
	t.check(not s.live(shock) and s.fullness(battery) == 0, "battery: runs dry")


static func _crystal(t: TestRun) -> void:
	var w := BuildWorld.new()
	var c := Vector3(0.25, 4.25, 0.25)
	w.place_decor(RotationParts.json("mech_windmill", c, Vector3.LEFT))
	var dynamo := w.place_decor(RotationParts.json("mech_dynamo", c + Vector3.RIGHT, Vector3.RIGHT))
	var crystal := _add(w, "elec_crystal", 2)
	var shock := _add(w, "trap_shock", 2)
	var glyph := _add(w, "logic_glyph", 2)
	t.check(w.cycle_link(dynamo, crystal) == "cable" and w.cycle_link(glyph, crystal) == "", "crystal: a cable for power, a link for its signal")
	var turning := RotationSim.new(w.decor)
	var logic := LogicSim.new(w)
	var s := ElectricSim.new(w.decor, w.links)
	t.check(s.fullness(crystal) == 0, "crystal: starts empty")
	_run_for(s, 6.25, turning, logic)
	t.check(absf(s.fullness(crystal) - 0.5) < 0.02 and s.keeps(crystal), "crystal: 24 power fills half in 6.25 s (%.3f)" % s.fullness(crystal))
	# Off the windmill, with a floor to run.
	w.cycle_link(dynamo, crystal)
	w.cycle_link(crystal, shock)
	logic = LogicSim.new(w, false, logic)
	s = ElectricSim.new(w.decor, w.links, s)
	_run_for(s, 5, null, logic)
	t.check(not s.live(shock) and absf(s.fullness(crystal) - 0.5) < 0.02, "crystal: keeps its power without its signal, also across an edit")
	logic.set_pressed(glyph, true)
	_run_for(s, 0.3, null, logic)
	t.check(s.live(shock), "crystal: gives it on its signal")
	_run_for(s, 18.45, null, logic)
	logic.set_pressed(glyph, false)
	_run_for(s, 5, null, logic)
	t.check(not s.live(shock) and absf(s.fullness(crystal) - 0.25) < 0.02, "crystal: and stops with it (%.3f)" % s.fullness(crystal))
	logic.set_pressed(glyph, true)
	_run_for(s, 25, null, logic)
	t.check(not s.live(shock) and s.fullness(crystal) == 0, "crystal: runs dry")
	for mesh: Mesh in [ElectricView._shard_mesh(), MachineWorks._glyph_mesh()]:
		var triangles: int = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		t.check(triangles <= 240 - 3 * 12, "crystal and glyph plate: at most 240 triangles with their base (%d)" % triangles)
	# Beside a battery: that fills first, and neither loses what it has.
	var both := BuildWorld.new()
	both.place_decor(RotationParts.json("mech_windmill", c, Vector3.LEFT))
	dynamo = both.place_decor(RotationParts.json("mech_dynamo", c + Vector3.RIGHT, Vector3.RIGHT))
	var battery := _add(both, "elec_battery", 2)
	crystal = _add(both, "elec_crystal", 2)
	glyph = _add(both, "logic_glyph", 2)
	both.cycle_link(dynamo, battery)
	both.cycle_link(battery, crystal)
	both.cycle_link(glyph, crystal)
	turning = RotationSim.new(both.decor)
	logic = LogicSim.new(both)
	s = ElectricSim.new(both.decor, both.links)
	s._charge[s._index[battery]] = 150.0
	s._charge[s._index[crystal]] = 60.0
	for net in s.nets:
		net.gives.clear()
		net.keeps.clear()
	s._on[s._index[crystal]] = 0
	s._solve()
	_run_for(s, 5, turning, logic)
	t.check(absf(s.fullness(battery) - 0.9) < 0.02 and absf(s.fullness(crystal) - 0.2) < 0.01, "crystal: waits for the battery")
	_run_for(s, 5, turning, logic)
	t.check(s.fullness(battery) > 0.999 and absf(s.fullness(crystal) - 0.5) < 0.02, "crystal: then takes what is spare (%.3f)" % s.fullness(crystal))
	var solved := s.solves
	_run_for(s, 3, turning, logic)
	t.check(s.solves == solved, "crystal: filling costs no solving")
	logic.set_pressed(glyph, true)
	_run_for(s, 0.1, null, logic)
	t.check(absf(s.fullness(battery) - s.fullness(crystal)) < 0.001 and s.fullness(crystal) > 0.8, "crystal: shares evenly with the battery once on")


static func _relay(t: TestRun) -> void:
	var w := BuildWorld.new()
	var battery := _add(w, "elec_battery")
	var relay := _add(w, "elec_relay")
	var shock := _add(w, "trap_shock")
	var lever := _add(w, "logic_lever")
	w.cycle_link(battery, relay)
	w.cycle_link(relay, shock)
	w.cycle_link(lever, relay)
	var logic := LogicSim.new(w)
	var s := ElectricSim.new(w.decor, w.links)
	_run_for(s, 0.3, null, logic)
	t.check(not s.live(shock), "relay: open without its signal")
	logic.use(lever)
	_run_for(s, 0.3, null, logic)
	t.check(s.live(shock), "relay: closed on its signal")
	w.set_decor_field(relay, "inv", true)
	logic = LogicSim.new(w, false, logic)
	s = ElectricSim.new(w.decor, w.links, s)
	_run_for(s, 0.3, null, logic)
	t.check(not s.live(shock), "relay: inverted, its signal cuts the power")
	w.cycle_link(lever, relay)
	w.cycle_link(lever, shock)
	w.set_decor_field(relay, "inv", null)
	logic = LogicSim.new(w, false, logic)
	s = ElectricSim.new(w.decor, w.links, s)
	_run_for(s, 0.3, null, logic)
	var on := s.live(shock)
	logic.use(lever)
	_run_for(s, 0.3, null, logic)
	t.check(on and not s.live(shock) and s.net_of(battery).demand == 0, "shock floor: switched by its own link, draws nothing when off")


static func _links(t: TestRun) -> void:
	var w := BuildWorld.new()
	var a := _add(w, "elec_battery")
	var b := _add(w, "elec_insulator")
	var lever := _add(w, "logic_lever")
	for i in 5:
		_add(w, "logic_lever")
	var far := _add(w, "elec_relay")
	t.check(w.cycle_link(a, b) == "cable", "cable: between electrical parts")
	t.check(w.cycle_link(b, a) == null and w.links.is_empty(), "cable: linked again either way, it comes off")
	t.check(w.link_problem(a, far) != "" and w.link_problem(a, lever) != "", "cable: not too far, not to a lever")
	t.check(w.link_problem(lever, a) != "" and w.link_problem(lever, far) == "", "cable: a lever links to a relay, not a battery")
	w.cycle_link(a, b)
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(copy.links.size() == 1 and copy.links[0].port == "cable", "cable: saved")
	w.remove_decor(b)
	t.check(w.links.is_empty(), "cable: goes with its part")


static func _turret(t: TestRun) -> void:
	var w := BuildWorld.new()
	var id := w.place_decor(MachineCatalog.part_json("trap_turret", Vector3.ZERO, 0))
	var gun := Turret.new(w.decor_by_id(id))
	t.check(gun.sight(w, Vector3(2, 0, 5)) != Vector3.ZERO, "turret: sees a body in front")
	t.check(gun.sight(w, Vector3(0, 0, -3)) == Vector3.ZERO and gun.sight(w, Vector3(0, 0, 11)) == Vector3.ZERO,
			"turret: not behind it or too far away")
	var way := gun.sight(w, Vector3(4, 0, 1))
	var first := -1.0
	for i in 180:
		if gun.update(1 / 60.0, way) and first < 0:
			first = i / 60.0
	t.check(first > 0.6 and first < 1.5 and gun.shots >= 2 and gun.shots <= 4, "turret: turns, then shoots at its pace")
	w.place(BuilderOps.wall_run_keys(-6, 4, 6, 4, 0, 6, true), "stone")
	t.check(gun.sight(w, Vector3(0, 0, 5)) == Vector3.ZERO, "turret: a wall hides you")
	var all := Traps.hazards(w)
	t.check(all.size() == 1 and all[0].powered and all[0].hit == 10, "turret: listed as plain numbers")


static func _scale(t: TestRun) -> void:
	var decor := []
	var links := []
	for house in 365:
		var base := decor.size()
		for type: String in ["elec_battery", "elec_relay", "trap_shock", "trap_turret"]:
			var d := MachineCatalog.part_json(type, Vector3(decor.size() * 2.0, 0, house), 0)
			d.id = decor.size() + 1
			decor.append(d)
		for i in 3:
			links.append(MachineSite.LogicLink.new(base + i + 1, base + i + 2, "cable"))
	var start := Time.get_ticks_usec()
	var s := ElectricSim.new(decor, links)
	var built := (Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	for i in 200:
		s.update(0.016)
	var idle := (Time.get_ticks_usec() - start) / 200.0
	print("PERF 365 electrical networks: build %.1f ms, idle %.1f us a frame" % [built, idle])
	t.check(idle < 500 and s.solves == 1, "power: idle networks aren't solved again")
