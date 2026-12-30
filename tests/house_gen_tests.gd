## Generated buildings: they stand, every room can be reached, the furniture can be used.
extends RefCounted


static func run(t: TestRun) -> void:
	var first := HouseGen.make("tenement", HouseGen.SIZES.Medium, 2, 7)
	t.check(first.to_text() == HouseGen.make("tenement", HouseGen.SIZES.Medium, 2, 7).to_text(), "house: a seed always gives the same one")
	t.check(first.to_text() != HouseGen.make("tenement", HouseGen.SIZES.Medium, 2, 8).to_text(), "house: another seed, another house")
	var back := Blueprint.parse(first.to_text())
	t.check(back.error == "" and back.world.decor.size() == first.world.decor.size() and back.ground == 1, "house: is an ordinary blueprint")
	var slowest := 0.0
	for theme: String in HouseGen.THEMES:
		for size: String in HouseGen.SIZES:
			for floors: int in [1, 2]:
				var fallen := []
				var cut_off := []
				var useless := []
				var bare := []
				var weakest := 1.0
				for number in 4:
					var gen := HouseGen.new(theme, HouseGen.SIZES[size], floors, 100 + number)
					slowest = maxf(slowest, TestRun.time(func() -> void: HouseGen.make(theme, HouseGen.SIZES[size], floors, 100 + number)))
					var part := gen._b.turn(number)
					var w := BuildWorld.new()
					var by := Vector3i(0, -1, 0)
					if w.stamp_problem(part, by) != "" or not w.stamp(part, by).is_empty() or w.links.size() > 0:
						fallen.append(number)
					for k in w.all_nodes():
						weakest = minf(weakest, w.ratio(k))
					var door: Dictionary = w.markers[0]
					var out: Vector2 = {"n": Vector2.UP, "s": Vector2.DOWN, "w": Vector2.LEFT, "e": Vector2.RIGHT}[door.side]
					var start := Vector3(door.x + out.x, 0, door.z + out.y)
					var nav := NavGrid.of(w, [start])
					var ways := nav.ways_from(nav.nearest(start))
					for r in gen.rooms:
						if r.placed.is_empty():
							bare.append([number, r.kind])
						for inside in r.doors:
							var middle := QuarterTurn.point(inside.position.x + 1, inside.position.y + 1, number) * 0.5
							var n := nav.nearest(Vector3(middle.x, r.floor * 3.5, middle.y), 0.6)
							if n < 0 or not ways.reaches(n):
								cut_off.append([number, r.kind, r.floor])
					for s in Stations.derive(w):
						if nav.spot_for(s, ways) < 0:
							useless.append([number, s.decor_type, s.pos])
				var what := "house: %s, %s, %d high" % [theme, size, floors]
				t.check(fallen.is_empty() and weakest > 0.1, "%s: stands (%.2f) %s" % [what, weakest, fallen])
				t.check(cut_off.is_empty(), "%s: every doorway can be reached %s" % [what, cut_off])
				t.check(useless.is_empty(), "%s: every station can be used %s" % [what, useless])
				t.check(bare.is_empty(), "%s: every room is furnished %s" % [what, bare])
	print("PERF house: slowest of 72 made in %.0f ms" % slowest)
