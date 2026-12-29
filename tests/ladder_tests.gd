## Stairs, ladders and the building templates.
extends RefCounted


static func run(t: TestRun) -> void:
	var pitch := -PI / 4
	var steps := Ladders.stair_steps(Vector3(2, 0.2, sqrt(8.0)), pitch)
	t.check(steps.size() == 8, "stairs: 2 m of rise is eight steps")
	var ok := true
	for s in steps:
		var middle := s.get_center().z  # the piece's middle is a board's depth below the line
		ok = ok and absf(s.end.y - 0.1 * sqrt(2.0) - middle) < 1e-4
	t.check(ok, "stairs: the walking line runs through the middle of every step")

	var size := Vector3(0.5, 2, 0.1)
	var runs := Ladders.join([[Vector3(0, 3, 0), 0.0, size], [Vector3(0, 1, 0), 0.0, size],
		[Vector3(3, 1, 0), 0.0, size]])
	t.check(runs.size() == 2 and runs[0].hi - runs[0].lo == 4.0, "ladders: two stacked make one 4 m ladder")
	t.check(Ladders.held(runs, Vector3(0.1, 2, 0.4)) == runs[0] and Ladders.held(runs, Vector3(0.1, 2, -0.4)) == runs[0],
		"ladders: held from either side")
	t.check(Ladders.held(runs, Vector3(0.1, 2, 0.8)) == null and Ladders.held(runs, Vector3(0, 4.5, 0.4)) == null,
		"ladders: not from afar, nor above the top")
	var inside := true
	for b in Ladders.ladder_boxes(size):
		inside = inside and AABB(-size / 2, size).grow(1e-4).encloses(b)
	t.check(inside, "ladders: rails and rungs stay inside the piece's box")

	_climbing(t)
	_mesh(t)
	_four_story(t)


static func _way(w: BuildWorld, from: Vector3, to: Vector3) -> PackedVector3Array:
	var nav := NavGrid.of(w, [from, to])
	var ways := nav.ways_from(nav.nearest(from, 0.4))
	var goal := nav.nearest(to, 0.4)
	return nav.path_to(goal, ways) if ways.reaches(goal) else PackedVector3Array()


static func _climbing(t: TestRun) -> void:
	# A slab with its top at 3 m on a wall at the back, and a 1 m hatch against that wall.
	var build := func(hatch: bool) -> BuildWorld:
		var w := BuildWorld.new()
		w.place(BuilderOps.wall_run_keys(-4, 0, 4, 0, 0, 6, true), "iron")
		var slab := []
		for x in range(-4, 4):
			for z in 8:
				if not hatch or x < -1 or x > 0 or z > 1:
					slab.append(NodeKey.cell(x, 5, z))
		w.place(slab, "iron")
		return w
	var below := Vector3(0, 0, 3)
	var up := Vector3(0, 3, 3)
	var w: BuildWorld = build.call(true)
	t.check(_way(w, below, up).is_empty(), "ladders: a hatch alone is no way up")
	w.place_piece("ladder3", "wood", Vector3(0, 1.5, 0.125))
	var path := _way(w, below, up)
	var climbs := 0
	for i in range(1, path.size()):
		var d := path[i] - path[i - 1]
		if absf(d.y) > 0.6:
			climbs += 1 if Vector2(d.x, d.z).length() < 0.01 and path[i].z > 0.3 and path[i].z < 0.7 else 10
	t.check(climbs == 1, "ladders: up through the hatch, straight, in front of the rungs")
	t.check(not _way(w, up, below).is_empty(), "ladders: and down again")
	w = build.call(false)
	w.place_piece("ladder3", "wood", Vector3(0, 1.5, 0.125))
	t.check(_way(w, below, up).is_empty(), "ladders: no hatch, no way through the floor")
	w = build.call(true)
	w.place_piece("ladder", "wood", Vector3(0, 1, 0.125))
	t.check(_way(w, below, up).is_empty(), "ladders: 2 m doesn't reach a floor at 3 m")
	w.place_piece("ladder", "wood", Vector3(0, 3, 0.125))
	t.check(not _way(w, below, up).is_empty(), "ladders: two stacked do")


static func _mesh(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place_piece("stairs", "wood", Vector3(0, 0.86, 0))
	var m := MeshBuilder.build_chunk(w, SupportGraph.chunk_at(Vector3.ZERO))
	t.check(m.triangles() == 8 * 12 and m.solid_faces().size() == 12 * 3, "stairs: eight steps drawn, one ramp to walk on")
	var low := INF
	for v in m.vertices:
		low = minf(low, v.y)
	t.check(low > -0.1, "stairs: steps don't stick into the floor below (%.2f)" % low)
	var data := w.serialize()
	w.load_save(data)
	t.check(w.pieces.size() == 1, "stairs: saved and loaded")


static func _four_story(t: TestRun) -> void:
	var bp := Blueprint.parse(TestRun.read("res://assets/templates/Four-story house.blueprint.json"))
	t.check(bp.error == "", "template: reads as a blueprint")
	for r in 4:
		var part := bp.turn(r)
		var w := BuildWorld.new()
		var fell: Array[int] = []
		var by := Vector3i(-part.footprint.position.x, 0, -part.footprint.position.y)
		t.check(w.stamp_problem(part, by) == "", "template: can be placed, turn %d" % r)
		var ms := TestRun.time(func() -> void: fell.assign(w.stamp(part, by)))
		var weakest := 1.0
		for k in w.all_nodes():
			weakest = minf(weakest, w.ratio(k))
		t.check(fell.is_empty() and weakest > 0.2, "template: stands with strength to spare, turn %d (%.2f)" % [r, weakest])
		var doors := [Vector3(3.5, 0, 10), Vector3(-2, 0, 3.5), Vector3(6.5, 0, -2), Vector3(10, 0, 6.5)]
		var nav := NavGrid.new(w, [doors[r]])
		var nav_ms := TestRun.time(nav.build)
		var ways := nav.ways_from(nav.nearest(doors[r]))
		var total := {}
		var reached := {}
		for n in nav.node_count():
			var y := snappedf(nav.point_of(n).y, 0.5)
			total[y] = total.get(y, 0) + 1
			if ways.reaches(n):
				reached[y] = reached.get(y, 0) + 1
		var whole := true
		for y: float in [0.5, 3.5, 6.5, 9.5, 12.5]:
			whole = whole and reached.get(y, 0) > 700 and reached.get(y, 0) == total[y]
		t.check(whole, "template: from the street to all of every floor and the roof, turn %d" % r)
		for s in Stations.derive(w):
			t.check(nav.spot_for(s, ways) >= 0, "template: the pawn can use the %s, turn %d" % [s.decor_type, r])
		if r == 0:
			print("PERF four-story: stamp %.0f ms, nav %.0f ms" % [ms, nav_ms])
		w.undo()
		t.check(w.all_nodes().is_empty() and w.decor.is_empty(), "template: one undo takes it away, turn %d" % r)
