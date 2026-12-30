## Parts and lights that turn to suit the floor, wall or ceiling they are placed on.
extends RefCounted

const FACES := {"floor": Vector3.UP, "wall": Vector3.BACK, "ceiling": Vector3.DOWN}


static func run(t: TestRun) -> void:
	_places(t)
	_strikes(t)
	_sees(t)
	_turns(t)
	_exports(t)
	_lights(t)
	_blocks(t)


## Types that go on every surface.
static func _types() -> Array:
	return MachineCatalog.parts.keys().filter(func(type: String) -> bool:
		var def := MachineCatalog.parts[type]
		return not def.floor_only and def.kind != MachineCatalog.Kind.ROTATING)


## A room of block walls, 4 m wide inside and `high` cells to the ceiling.
static func _room(high := 6) -> BuildWorld:
	var w := BuildWorld.new()
	w.place(TestRun.block(-5, -1, -5, 5, 0, 5), "iron")
	w.place(BuilderOps.wall_run_keys(-5, -5, 5, -5, 0, high + 1, false), "iron")
	w.place(TestRun.block(-5, high, -5, 5, high + 1, 5), "iron")
	return w


static func _add(w: BuildWorld, type: String, face: String, at: Vector3, yaw := 0.0) -> Dictionary:
	w.place_decor(MachineCatalog.face_json(type, at, face, yaw))
	return w.decor[-1]


static func _places(t: TestRun) -> void:
	var off := []
	var loose := []
	var w := _room()
	var spots := {"floor": Vector3(0, 0, 0), "wall": Vector3(0, 1.5, -2), "ceiling": Vector3(0, 3, 0)}
	for type: String in _types():
		var s := MachineCatalog.parts[type].size
		for face: String in FACES:
			var d := MachineCatalog.face_json(type, spots[face], face, 0)
			var out: Vector3 = FACES[face]
			var box := PartShape.saved_bounds(d)
			var gap: float = (box.get_center() - spots[face]).dot(out) - box.size.dot(out.abs()) / 2
			var drawn := MachineCatalog.frame(d) * AABB(Vector3(-s.x / 2, 0, -s.z / 2), s)
			if absf(gap) > 1e-3 or not drawn.position.is_equal_approx(box.position) or not drawn.size.is_equal_approx(box.size):
				off.append([type, face])
			if not w.mounted(d):
				loose.append([type, face])
	t.check(_types().size() >= 18 and off.is_empty(), "faces: every part lies against its surface %s" % str(off))
	t.check(loose.is_empty(), "faces: and holds on to it %s" % str(loose))
	var front := func(type: String, face: String) -> Vector3:
		return MachineCatalog.frame(MachineCatalog.face_json(type, Vector3.ZERO, face, 0)).basis.z.round()
	t.check(FACES.keys().all(func(f: String) -> bool: return front.call("logic_lever", f) == FACES[f] and front.call("trap_flame", f) == FACES[f]),
			"faces: levers and jets point away from the surface")
	var same := MachineCatalog.face_json("logic_and", Vector3(1, 1, 1), "wall", PI / 2)
	same.erase("face")
	t.check(TestRun.canon(same) == TestRun.canon(MachineCatalog.part_json("logic_and", Vector3(1, 1 - 0.175, 1), PI / 2, true)),
			"faces: on a wall as it always was")
	var lever := _add(w, "logic_lever", "ceiling", spots.ceiling)
	w.carve(TestRun.block(-5, 6, -5, 5, 7, 5))
	t.check(w.decor_by_id(lever.id) == null, "faces: a lever goes with its ceiling")


static func _strikes(t: TestRun) -> void:
	var w := _room()
	var dart := Traps.zone(w, _add(w, "trap_darts", "floor", Vector3(1, 0, 1)))
	t.check(absf(dart.end.y - 3) < 0.06 and dart.size.x < 0.3, "faces: a dart from the floor flies up to the ceiling")
	var fire := Traps.zone(w, _add(w, "trap_flame", "ceiling", Vector3(-1, 3, 0)))
	t.check(Traps.touches(fire, Vector3(-1, 0, 0)) and not Traps.touches(fire, Vector3(1, 0, 0)), "faces: a jet overhead burns who is under it")
	var spikes := Traps.zone(w, _add(w, "trap_spikes", "wall", Vector3(0, 1, -2)))
	t.check(Traps.touches(spikes, Vector3(0, 0, -1.5)) and not Traps.touches(spikes, Vector3(0, 0, -0.8)), "faces: wall spikes reach 0.7 m")
	var low := _room(4)
	var above := Traps.zone(low, _add(low, "trap_spikes", "ceiling", Vector3(0, 2, 0)))
	t.check(Traps.touches(above, Vector3.ZERO), "faces: spikes under a low ceiling hit")
	var plate := Traps.electric_zone(_add(w, "trap_shock", "wall", Vector3(1, 1, -2)))
	t.check(Traps.touches(plate, Vector3(1, 0, -1.6)) and not Traps.touches(plate, Vector3(1, 0, -1)), "faces: a shock plate on a wall")


static func _sees(t: TestRun) -> void:
	var w := _room()
	var gun := Turret.new(_add(w, "trap_turret", "ceiling", Vector3(0, 3, 0)))
	t.check(absf(gun.at.y - (3 - Turret.MUZZLE)) < 1e-3, "faces: a turret hangs from the ceiling")
	t.check(gun.sight(w, Vector3(0, 0, 1.5)) != Vector3.ZERO and gun.sight(w, Vector3(0, 0, -1.5)) == Vector3.ZERO,
			"faces: and sees who is in front of it")


static func _turns(t: TestRun) -> void:
	var w := _room()
	for type: String in ["trap_darts", "elec_insulator", "trap_spikes"]:
		for face: String in FACES:
			_add(w, type, face, {"floor": Vector3(1, 0, 0), "wall": Vector3(1, 1, -2), "ceiling": Vector3(1, 3, 0)}[face])
	var b := Blueprint.make(w, w.cells.keys(), "x")
	var bad := []
	for r in 4:
		for d: Dictionary in b.turn(r).world.decor:
			var s := MachineCatalog.parts[d.type].size
			var drawn := MachineCatalog.frame(d) * AABB(Vector3(-s.x / 2, 0, -s.z / 2), s)
			if not drawn.position.is_equal_approx(PartShape.saved_bounds(d).position) or not d.has("face"):
				bad.append([r, d.type, d.get("face")])
	t.check(b.world.decor.size() == 9 and bad.is_empty(), "faces: blueprints keep and turn them %s" % str(bad))


static func _exports(t: TestRun) -> void:
	var w := _room()
	var dart := _add(w, "trap_darts", "ceiling", Vector3(1, 3, 1))
	var spikes := _add(w, "trap_spikes", "wall", Vector3(0, 1, -2))
	var again := BuildWorld.new()
	again.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(again.decor_by_id(spikes.id).face == "wall", "faces: saved")
	var site := BakedSite.read(JsonText.parse(JsonText.stringify(MachineTable.bake(w))))
	t.check(absf(site.reaches[dart.id] - 2.8) < 0.06, "faces: a game knows how far a dart falls")
	t.check(Traps.zone(site, site.part(dart.id)).is_equal_approx(Traps.zone(w, dart)), "faces: and strikes the same place")
	t.check(site.floors[spikes.id].is_equal_approx(Color(Catalog.materials.iron.color)), "faces: wall spikes look like the wall")
	var thin := BuildWorld.new()
	thin.place(BuilderOps.wall_run_keys(-4, 0, 4, 0, 0, 6, true), "brick")
	var on := MachineCatalog.face_json("trap_spikes", Vector3(0.5, 1, 0.075), "wall", 0)
	t.check(MachineTable.surface_at(thin, MachineCatalog.behind(on)) == ["brick", null], "faces: also a thin one")


static func _lights(t: TestRun) -> void:
	for type: String in BuilderCatalog.HOLDERS:
		for face: String in BuilderCatalog.HOLDERS[type]:
			var at: Vector3 = DecorShape.holder(type, face).at
			var box := DecorShape.bounds(BuilderOps.decor_json(type, at, 0, face))
			var gap: float = box.position.y if face == "floor" else box.end.y if face == "ceiling" else box.position.z
			t.check(absf(gap) < 1e-3, "%s on a %s: its post or bracket touches it (%.3f)" % [type, face, gap])
	var on_post := BuilderOps.decor_json("torch", Vector3(2, 1.2, 2), 0, "floor")
	t.check(absf(Cutaway.anchor(on_post).z - 2) < 0.3, "lights: on a post they belong to the room, not to a wall")
	var arm := BuilderOps.decor_json("lantern", Vector3(2, 1.5, 2.3), 0, "wall")
	t.check(Cutaway.anchor(arm).z < 2.1, "lights: on a bracket they belong to the wall")


static func _blocks(t: TestRun) -> void:
	var w := BuildWorld.new()
	var stone: Catalog.MaterialDef = Catalog.materials.stone
	var a := FloorDrag.block(w, Vector3(0.3, 0, 0.3), 4, -1, stone)
	t.check(a.ok() and a.keys.size() == 16 and a.from == Vector3i(0, -1, 0), "floor block: 2 x 2 m on its own grid")
	w.place(a.keys, "stone")
	var b := FloorDrag.block(w, Vector3(-0.1, 0, 0.3), 4, -1, stone)
	t.check(b.keys.size() == 16 and b.from.x == -4, "floor block: the next one joins up")
	t.check(FloorDrag.block(w, Vector3(1, 0, 1), 8, -1, stone).keys.size() == 48, "floor block: a larger one fills what is empty")
	t.check(not FloorDrag.block(w, Vector3(9, 3, 9), 4, 6, stone).ok(), "floor block: not in mid-air")
