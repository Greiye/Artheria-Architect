## Boilers, fireboxes and steam engines: machines/steam.gd and what uses it.
extends RefCounted

const X := Vector3.RIGHT
const Z := Vector3.BACK


## A firebox on the ground with boilers on it, run as MachineWorks does.
class Rig:
	var w := BuildWorld.new()
	var works := MachineWorks.new()
	var boilers: Array[int] = []
	var fire := 0
	var hurt := []
	var basins: Basins

	func _init(high := 1, firebox := true) -> void:
		if firebox:
			fire = w.place_decor(FlowParts.json("steam_firebox", Vector3(0, 0.25, 0)))
		for i in high:
			boilers.append(w.place_decor(FlowParts.json("steam_boiler", Vector3(0, 1 + i, 0))))
		works.harmed.connect(func(_id: int, body: int, harm: String, amount: float, _first: bool) -> void:
			hurt.append([body, harm, amount]))

	## side: which way the engine sticks out from the boiler. low: cells above the ground.
	func engine(side: Vector3, along := 0, low := 0) -> int:
		var dir := Vector3.UP.cross(-side)
		return w.place_decor(RotationParts.json("mech_engine",
				side * 1.25 + dir.abs() * (0.25 + along * 0.5) + Vector3.UP * (0.75 + low * 0.5), dir))

	func set_up() -> void:
		works.set_up(w)

	func play() -> void:
		set_up()
		basins = Basins.new(w)
		works.flow.start(basins.find)

	func run(seconds: float, feet := PackedVector3Array(), safe := 0) -> void:
		var who := PackedInt64Array(range(feet.size()))
		for i in roundi(seconds * 20):
			works.step(0.05, who, feet, safe)

	func state() -> Steam.State:
		return works.steam.boilers[0].state

	func water() -> Vessel:
		return works.flow.intake(boilers[0])[0]


static func run(t: TestRun) -> void:
	_placing(t)
	_heat(t)
	_sharing(t)
	_signal(t)
	_uses_up(t)
	_bursts(t)
	_edits(t)
	_export(t)
	_scene(t)


static func _placing(t: TestRun) -> void:
	var ok := []
	for n: Vector3 in [X, -X, Z, -Z]:
		var s := RotationParts.shape_of(RotationParts.place("mech_engine", n * 0.5 + Vector3.UP * 0.6, n))
		ok.append(s.face.is_equal_approx(-n) and is_equal_approx(s.centre.dot(n), 1.25) and is_equal_approx(s.centre.y, 0.75))
	t.check(not false in ok, "engine: clicked on any side of a boiler, its cylinder points at it %s" % [ok])
	t.check(RotationParts.place("mech_engine", Vector3.ZERO, Vector3.DOWN).is_empty(), "engine: not on a ceiling")
	var box := PartShape.saved_bounds(FlowParts.place("steam_boiler", Vector3(0, 0.5, 0), Vector3.UP))
	t.check(box.is_equal_approx(AABB(Vector3(-0.5, 0.5, -0.5), Vector3.ONE)), "boiler: stands square on a firebox")
	box = PartShape.saved_bounds(FlowParts.place("steam_firebox", Vector3(0, 0.5, 0), Vector3.DOWN))
	t.check(box.is_equal_approx(AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 0.5, 1))), "firebox: fits under a boiler")


static func _heat(t: TestRun) -> void:
	var r := Rig.new()
	var e := r.engine(X)
	r.set_up()
	t.check(r.works.turning.speed_of(e) != 0 and r.works.turning.net_of(e).power == 256, "steam: runs in the editor when all is there")
	r.w.set_decor_field(r.boilers[0], "holds", null)
	r.set_up()
	t.check(r.works.turning.speed_of(e) == 0 and "water" in r.works.steam.describe(e), "steam: an empty boiler gives none, and says why")
	r.w.set_decor_field(r.boilers[0], "holds", "water")
	r.w.set_decor_field(r.fire, "holds", null)
	r.set_up()
	t.check(r.works.turning.speed_of(e) == 0 and "timber" in r.works.steam.describe(e), "steam: nor does a cold one")
	r.works.free()

	var over := Rig.new(1, false)
	var lone := over.engine(X)
	over.set_up()
	t.check(over.works.turning.speed_of(lone) == 0, "steam: a boiler over nothing is cold")
	over.w.pour_liquid([NodeKey.cell(0, 0, 0)], 0)
	over.set_up()
	t.check(over.state() == Steam.State.COLD, "steam: water under it doesn't heat it")
	over.w.pour_liquid([NodeKey.cell(0, 0, 0)], 1)
	over.set_up()
	t.check(over.works.turning.speed_of(lone) != 0, "steam: lava under it does")
	var far := over.w.place_decor(RotationParts.json("mech_engine", Vector3(5.25, 0.75, 0.25), Z))
	over.set_up()
	t.check(over.works.turning.speed_of(far) == 0 and "boiler" in over.works.steam.describe(far), "steam: an engine without a boiler stands still")
	over.works.free()


static func _sharing(t: TestRun) -> void:
	for high in [1, 2, 3]:
		var r := Rig.new(high)
		var one := r.engine(X)
		var two := r.engine(-X)
		r.set_up()
		var want := minf(1, high / 2.0)
		t.check(absf(r.works.turning.speed_of(one)) == 16 * want and r.works.turning.net_of(two).power == 256 * want,
				"steam: two engines on %d boilers get %d%%" % [high, want * 100])
		t.check(r.works.flow.stacks.size() == 1 and is_equal_approx(r.water().volume, 0.6 * high), "steam: %d boilers share their water" % high)
		r.works.free()
	var tall := Rig.new(4)
	tall.set_up()
	t.check(tall.works.steam.boilers.size() == 2 and tall.works.steam.boilers[1].state == Steam.State.COLD, "steam: a fourth boiler stays cold")
	tall.works.free()


static func _signal(t: TestRun) -> void:
	var demo := PartDemo.scene_of("mech_engine")
	var shown := RotationSim.new(demo.parts, demo.links)
	var signals := PartDemo.Signals.new()
	var speeds := []
	for i in demo.lines.size():
		demo.act.call(shown, signals, i)
		shown.update(0.05, signals)
		speeds.append(absf(shown.speed_of(3)))
	t.check(speeds == [16.0, 0.0, 16.0], "engine: its demo stops it once %s" % [speeds])
	var r := Rig.new()
	var e := r.engine(X)
	r.w.place(TestRun.block(8, 0, 8, 9, 4, 9), "stone")
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(4.25, 1, 4.5), 0, true))
	r.w.cycle_link(lever, e)
	r.set_up()
	r.run(0.1)
	t.check(r.works.turning.speed_of(e) == 0, "steam: a linked engine waits for its signal")
	r.works.use(lever)
	r.run(0.2)
	t.check(r.works.turning.speed_of(e) != 0, "steam: and runs while it is on")
	r.works.use(lever)
	r.play()
	r.run(30)
	t.check(r.water().volume == r.water().capacity, "steam: an engine that is shut off uses no water")
	r.works.free()


static func _uses_up(t: TestRun) -> void:
	var r := Rig.new()
	var e := r.engine(X)
	r.play()
	r.run(40)
	var fuel := r.works.flow.intake(r.fire)[0]
	t.check(absf(r.water().volume - 0.4) < 0.01 and absf(fuel.volume - 0.1) < 0.005,
			"steam: 40 s take 200 l of water and 100 l of timber (%.3f, %.3f left)" % [r.water().volume, fuel.volume])
	r.run(45)
	t.check(r.state() == Steam.State.COLD and r.works.turning.speed_of(e) == 0, "steam: out of timber it goes cold, and doesn't burst")
	r.works.flow.give(r.fire, "timber", 0.05)
	r.run(1)
	t.check(r.works.turning.speed_of(e) != 0, "steam: more timber starts it again")
	r.works.flow.stop()
	r.run(0.5)
	t.check(r.water().volume == r.water().capacity and r.state() == Steam.State.RUNNING, "steam: full again after Play")
	r.works.free()


## Over lava, with little water: dry in no time.
static func _dry_soon() -> Rig:
	var r := Rig.new(1, false)
	r.w.pour_liquid([NodeKey.cell(0, 0, 0)], 1)
	r.engine(X)
	r.play()
	r.water().take(0.59)
	return r


static func _bursts(t: TestRun) -> void:
	var r := _dry_soon()
	var heard := []
	r.works.droned.connect(func(_id: int, what: String, _from: Node3D) -> void: heard.append(what))
	r.works.heard.connect(func(_id: int, what: String, _at: Vector3) -> void: heard.append(what))
	r.run(6)
	t.check(r.state() == Steam.State.DRY and heard == ["whistle"], "burst: a dry boiler whistles first %s" % [heard])
	r.works.flow.give(r.boilers[0], "water", 0.02)
	r.run(1)
	t.check(r.state() == Steam.State.RUNNING and heard == ["whistle", ""], "burst: water in time saves it")
	r.run(6)
	t.check(r.hurt.is_empty(), "burst: nobody is hurt before it")
	r.w.place(TestRun.block(-2, 0, 2, 2, 5, 3), "stone")
	r.works.set_up(r.w)
	# The pawn beside it, someone near, someone far, someone behind the wall.
	var feet := PackedVector3Array([Vector3(-1, 0, 0), Vector3(-1.5, 0, 0), Vector3(-6, 0, 0), Vector3(0, 0, 2)])
	r.run(12, feet, 1)
	t.check(r.state() == Steam.State.BURST and heard.count("burst") == 1, "burst: ten seconds later it goes, once")
	t.check(r.hurt == [[1, "fire", 60.0]], "burst: hurts who is near, not who is far, safe or behind a wall %s" % [r.hurt])
	t.check(r.works.turning.speed_of(r.works.steam.boilers[0].engines[0]) == 0, "burst: its engine stops")
	r.works.flow.give(r.boilers[0], "water", 0.1)
	r.run(1)
	t.check(r.state() == Steam.State.BURST, "burst: water doesn't mend it")
	r.works.flow.stop()
	r.run(0.5)
	t.check(r.state() == Steam.State.RUNNING, "burst: whole again after Play")
	r.works.free()
	var empty := Rig.new()
	empty.w.set_decor_field(empty.boilers[0], "holds", null)
	empty.play()
	empty.run(15)
	t.check(empty.state() == Steam.State.EMPTY, "burst: one that never had water doesn't")
	empty.works.free()


static func _edits(t: TestRun) -> void:
	var r := Rig.new(2)
	r.engine(X)
	r.play()
	r.run(40)
	var before := r.water().volume
	r.w.place([NodeKey.cell(9, 0, 9)], "stone")
	r.set_up()
	t.check(is_equal_approx(r.water().volume, before) and before < 1.05, "steam: an edit in Play keeps the water")
	r.w.place_decor(FlowParts.json("steam_boiler", Vector3(0, 3, 0)))
	r.set_up()
	t.check(is_equal_approx(r.water().volume, before + 0.6), "steam: a third boiler brings its own")
	r.works.free()


static func _export(t: TestRun) -> void:
	var r := _dry_soon()
	var id := r.works.steam.boilers[0].engines[0]
	var table := MachineTable.bake(r.w)
	r.works.free()
	var game := MachineWorks.new()
	t.check(game.load_table(JsonText.stringify(table)) and game.steam.boilers[0].lava, "steam: a game knows there is lava under it")
	for i in 4000:
		game.step(0.05, PackedInt64Array(), PackedVector3Array())
	t.check(game.turning.speed_of(id) != 0, "steam: and it never runs dry there")
	game.free()


static func _scene(t: TestRun) -> void:
	var r := Rig.new(0, false)
	r.w = Scenes.make("steam").world
	r.play()
	var works := r.works
	var decor: Array = r.w.decor
	t.check(decor.all(func(d: Variant) -> bool: return r.w.mounted(d)), "engine house: every part holds on to something")
	var clashing := []
	for i in decor.size():
		for j in i:
			if (RotationParts.is_part(decor[i].type) or RotationParts.is_part(decor[j].type)) and RotationParts.clash(decor[i], decor[j]):
				clashing.append([decor[i].type, decor[j].type])
	t.check(clashing.is_empty(), "engine house: nothing is in the way of anything %s" % [clashing])
	t.check(works.steam.boilers.size() == 2, "engine house: a stack and a single boiler")
	var still := []
	for i in 20 * 180:
		works.step(0.05, PackedInt64Array(), PackedVector3Array())
	for part in works.turning.ids.size():
		if works.turning.rpm[works.turning.first[part]] == 0:
			still.append(works.turning.shapes[part].type)
	t.check(still == ["mech_engine", "mech_speed_gauge"], "engine house: after three minutes all turns but the engine without a pump %s" % [still])
	var big := works.steam.boilers[0]
	t.check(big.state == Steam.State.RUNNING and big.water.volume > 1 and big.fuel.volume > 0.1,
			"engine house: the stack feeds itself (%.2f water, %.2f timber)" % [big.water.volume, big.fuel.volume])
	t.check(works.steam.boilers[1].state == Steam.State.BURST, "engine house: the other one has burst")
	r.works.free()
