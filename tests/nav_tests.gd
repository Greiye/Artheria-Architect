## Walking: doors, stairs, furniture and headroom, on small hand-made buildings.
extends RefCounted


## 4 x 4 m on the ground, thin walls 3 m high, no floor.
static func _room() -> BuildWorld:
	var w := BuildWorld.new()
	for s: Array in [[-4, -4, 4, -4], [-4, 4, 4, 4], [-4, -4, -4, 4], [4, -4, 4, 4]]:
		w.place(BuilderOps.wall_run_keys(s[0], s[1], s[2], s[3], 0, 6, true), "stone")
	return w


## The way between two points; empty when there is none.
static func _walk(w: BuildWorld, from: Vector3, to: Vector3, closed: Array = []) -> PackedVector3Array:
	var nav := NavGrid.of(w, [from, to], closed)
	var a := nav.nearest(from, 0.4)
	var b := nav.nearest(to, 0.4)
	if a < 0 or b < 0:
		return []
	var ways := nav.ways_from(a)
	return nav.path_to(b, ways) if ways.reaches(b) else PackedVector3Array()


static func _length(path: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(1, path.size()):
		sum += path[i].distance_to(path[i - 1])
	return sum


static func _clips(w: BuildWorld, path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		for s in 51:
			var p := path[i - 1].lerp(path[i], s / 50.0) + Vector3.UP
			for k in w.walls:
				if w.box_of(k).has_point(p):
					return true
	return false


static func run(t: TestRun) -> void:
	var inside := Vector3.ZERO
	var outside := Vector3(0, 0, -5)
	var w := _room()
	t.check(_walk(w, inside, outside).is_empty(), "walk: a sealed room has no way out")
	w.carve(BuilderOps.wall_run_keys(-1, 4, 1, 4, 0, 4, true))  # 1 m door in the far wall
	var path := _walk(w, inside, outside)
	t.check(_length(path) > 9 and not _clips(w, path)
			and Array(path).any(func(p: Vector3) -> bool: return absf(p.z - 2) < 0.3),
			"walk: out by the door and round the house (%.1f m)" % _length(path))
	w.place_piece("doorFrame", "wood", Vector3(0, 1, 2))
	t.check(not _walk(w, inside, outside).is_empty(), "walk: a door frame leaves the doorway open")
	t.check(_walk(w, inside, outside, [AABB(Vector3(-0.5, 0, 1.95), Vector3(1, 2, 0.1))]).is_empty(),
			"walk: a shut door blocks it")
	# The same doorway with a machine door on a lever.
	var door := w.place_decor(MachineCatalog.part_json("mech_door", Vector3(0, 0, 2), 0))
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1.5, 0, 0), 0))
	w.cycle_link(lever, door)
	var sim := LogicSim.new(w)
	t.check(_walk(w, inside, outside, sim.shut_doors().values()).is_empty(), "walk: a machine door blocks while shut")
	sim.use(lever)
	for i in 40:
		sim.update(0.05)
	t.check(sim.shut_doors().is_empty() and not _walk(w, inside, outside).is_empty(), "walk: the lever opens the way")
	w.remove_decor(door)
	w.place_decor(BuilderOps.decor_json("chest", Vector3(0, 0, 1.4), 0))
	t.check(_walk(w, inside, outside).is_empty(), "walk: a chest in the doorway blocks it, low as it is")

	w = _room()
	w.carve(BuilderOps.wall_run_keys(-1, 4, 0, 4, 0, 4, true))
	t.check(_walk(w, inside, outside).is_empty(), "walk: half a metre is too narrow")
	w = _room()
	w.carve(BuilderOps.wall_run_keys(-1, 4, 1, 4, 0, 3, true))
	t.check(_walk(w, inside, outside).is_empty(), "walk: 1.5 m is too low")

	# An upper floor at 2 m, reached by a stairs piece, by block stairs, or not at all.
	var below := Vector3(0, 0, -3)
	var up := Vector3(0, 2, 2)
	t.check(_walk(_storey(), below, up).is_empty(), "walk: no stairs, no way up")
	w = _storey()
	w.place_piece("stairs", "wood", Vector3(0, 0.86, 0))
	path = _walk(w, below, up)
	var smooth := not path.is_empty()
	for i in range(1, path.size()):
		var d := path[i] - path[i - 1]
		smooth = smooth and (absf(d.y) < 0.3 or absf(d.y - d.z) < 0.3)
	t.check(smooth, "walk: up a stairs piece, along its slope")
	w = _storey()
	w.place(BuilderOps.stamp_keys(BuilderCatalog.stamps["stairsStamp"], Vector3i(-2, 0, -2), 0), "stone")
	t.check(not _walk(w, below, up).is_empty(), "walk: up block stairs")
	t.check(NavGrid.of(_storey()).nearest(Vector3(0, 0, 2.5), 0.1) < 0, "walk: 1.5 m under the slab is too low")
	w = BuildWorld.new()
	w.place_decor(BuilderOps.decor_json("tavernStairs", Vector3.ZERO, 0))
	t.check(not _walk(w, Vector3(0, 0, 2.5), Vector3(0, 1.5, -1)).is_empty(), "walk: up the tavern stairs model")

	w = BuildWorld.new()
	for j in w.terrain.n:
		for i in w.terrain.n:
			var x := w.terrain.ox + i * w.terrain.res
			w.terrain.edit(w.terrain.index(i, j), 0.0 if x < 0 else x / 2 if x < 4 else 6.0, 0, {})
	var hill := NavGrid.of(w, [Vector3(-6, 0, 0), Vector3(6, 0, 0)])
	var climb := hill.ways_from(hill.nearest(Vector3(-6, 0, 0)))
	t.check(climb.reaches(hill.nearest(Vector3(3, 1.5, 0))) and not climb.reaches(hill.nearest(Vector3(6, 6, 0))),
			"walk: up a slope in the ground, not up a cliff")

	# Stand on the right side of the wall, and report a station nobody can get to.
	w = _room()
	w.place_decor(BuilderOps.decor_json("bed", Vector3(0, 0, 0.75), 0))  # foot 0.25 m from the wall
	var bed := Stations.derive(w)[0]
	var nav := NavGrid.of(w, [outside])
	t.check(nav.spot_for(bed, nav.ways_from(nav.nearest(outside))) < 0, "walk: a bed can't be used through the wall")
	var spot := nav.spot_for(bed, nav.ways_from(nav.nearest(Vector3(-1.5, 0, -1.5), 0.3)))
	t.check(spot >= 0 and absf(nav.point_of(spot).x) < 1.9 and nav.point_of(spot).z < 1.9,
			"walk: with its foot against the wall, the bed is used from the side")

	for name: String in ["tavern", "parkour-yard"]:
		w = BuildingExport.parse(TestRun.fixture(name)).world
		var made: Array[NavGrid] = []
		var copy := TestRun.time(func() -> void: made.append(NavGrid.new(w)))
		nav = made[0]
		var built := TestRun.time(nav.build)
		var start := nav.nearest(Vector3(0, 0.5, -7))
		var found: Array[NavGrid.Ways] = []
		var flood := TestRun.time(func() -> void: found.append(nav.ways_from(start)))
		print("PERF %s: nav nodes=%d copy %.1f ms, build %.1f ms, ways %.1f ms" % [
				name, nav.node_count(), copy, built, flood])
		if name == "tavern":
			t.check(found[0].reaches(nav.nearest(Vector3(0, 0.5, 3))), "walk: into the tavern's common room")


## A post and a slab whose top is at 2 m.
static func _storey() -> BuildWorld:
	var w := BuildWorld.new()
	w.place(TestRun.block(3, 0, 7, 4, 3, 8), "iron")
	w.place(TestRun.block(-4, 3, 2, 4, 4, 8), "iron")
	return w
