## Settings of machine parts: speed, strength, times and keys.
extends RefCounted


static func run(t: TestRun) -> void:
	var w := BuildWorld.new()
	var crank := w.place_decor(RotationParts.json("mech_crank", Vector3(0.25, 0.75, 0.25), Vector3.RIGHT))
	var run_it := func() -> RotationSim:
		var sim := RotationSim.new(w.decor)
		sim.use(crank)
		sim.update(1 / 60.0)
		return sim
	t.check(run_it.call().speed_of(crank) == 24.0, "settings: a crank turns at 24 rpm")
	w.set_decor_field(crank, "rpm", 8.0)
	w.set_decor_field(crank, "power", 96.0)
	var sim: RotationSim = run_it.call()
	t.check(sim.speed_of(crank) == 8.0 and sim.describe(crank).contains("of 96 power"), "settings: its own speed and strength (%s)" % sim.describe(crank))
	w.set_decor_field(crank, "rpm", "fast")
	t.check(run_it.call().speed_of(crank) == 24.0, "settings: nonsense in a save counts as nothing")

	var door := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(4, 0, 0), 0))
	var open_after := func(seconds: float) -> float:
		var logic := LogicSim.new(w)
		logic.use(door)
		for i in roundi(seconds * 20):
			logic.update(0.05)
		return logic.openness(door)
	t.check(open_after.call(0.7) == 1.0, "settings: a door opens in 0.6 s")
	w.set_decor_field(door, "travel", 3.0)
	t.check(absf(open_after.call(1.5) - 0.5) < 0.05, "settings: or in 3 s")

	var spikes := w.place_decor(MachineCatalog.part_json("trap_spikes", Vector3(8, 0, 0), 0))
	var saw := w.place_decor(RotationParts.json("mech_saw", Vector3(12.25, 0.75, 0.25), Vector3.RIGHT))
	w.set_decor_fields([spikes, saw], "hurt", 80.0)
	var hits := Traps.hazards(w).map(func(h: Dictionary) -> float: return h.get("hit", h.get("damage", 0.0)))
	t.check(hits == [80.0, 80.0], "settings: strength reaches the list of dangers %s" % [hits])
	w.undo()
	t.check(Traps.hurt_of(w.decor_by_id(spikes)) == 35.0 and Traps.hurt_of(w.decor_by_id(saw)) == 40.0, "settings: several parts, one undo step")

	var bad := []
	for type: String in MachineCatalog.parts:
		for s in PartSettings.of({"type": type}):
			if s.values[s.now] != s.standard or s.saved(s.now) != null or s.texts.size() != s.values.size():
				bad.append([type, s.field])
	t.check(bad.is_empty(), "settings: every part starts at its standard, which isn't saved %s" % [bad])
	var now := PartSettings.of({"type": "mech_windmill", "rpm": 13.0})[0]
	t.check(now.texts[now.now] == "13 rpm", "settings: a value between the steps is kept")
