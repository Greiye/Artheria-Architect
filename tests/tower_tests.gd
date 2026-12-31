## Round walls: they close, stand, join straight walls, let people in and survive a save.
extends RefCounted


static func _tower(width: int, storeys: int, mat := "stone") -> BuildWorld:
	var w := BuildWorld.new()
	for i in storeys:
		w.place_round(RoundTower.tower(width, mat, Vector3(0, i * 3.0, 0), 3.0, i == 0))
	return w


## The panel of a storey that faces a way, in quarter turns.
static func _id(w: BuildWorld, turns: int, y := 0.0) -> int:
	for id in w.pieces:
		if absf(w.pieces[id].yaw - turns * PI / 2) < 0.01 and absf(RoundTower.centre_of(w.pieces[id]).y - y) < 0.01:
			return id
	return -1


static func run(t: TestRun) -> void:
	for width in RoundTower.WIDTHS:
		_ring(t, width)
	_joins(t)
	_edits(t)
	_saves(t)
	var scene := Scenes.make("towers").world
	var before := scene.mats.size()
	scene.recompute()
	scene.place([], "stone")
	t.check(before > 0 and scene.pieces.size() == 55 and scene.mats.size() == before, "towers: the example stands (%d)" % scene.pieces.size())
	var fort := Scenes.make("fortress").world
	var blocks := fort.mats.size()
	var pieces := fort.pieces.size()
	fort.recompute()
	fort.place([], "stone")
	t.check(pieces == 118 and fort.pieces.size() == pieces and fort.mats.size() == blocks, "fortress: stands (%d of %d)" % [fort.pieces.size(), pieces])


static func _ring(t: TestRun, width: int) -> void:
	var name := "tower %d m: " % width
	var w := _tower(width, 3)
	var many := RoundTower.sides(width) * 3
	var floors := RoundTower.floor_keys(width, Vector3.ZERO).size()
	t.check(w.pieces.size() == many and w.cells.size() == 3 * floors, name + "three storeys stand (%d, %d)" % [w.pieces.size(), w.cells.size()])
	t.check(BuilderOps.cost(w) > 0 and w.pieces[1].box.size.x > 0, name + "has a price")

	# No gap in the wall or the floor, and no block outside.
	var half := width / 2.0
	var open := 0
	var bare := 0
	for i in 720:
		var way := Vector3(sin(i * TAU / 720), 0, cos(i * TAU / 720))
		var in_wall := func(d: float) -> bool: return w.pieces.values().any(func(p: BuildWorld.PieceNode) -> bool:
			return AABB(-p.size / 2, p.size).has_point(p.at.affine_inverse() * (way * d + Vector3.UP)))
		if not in_wall.call(half - RoundTower.THICK / 2):
			open += 1
		var d := 0.02
		while not in_wall.call(d):
			var at := way * d + Vector3(0, 0.25, 0)
			if not w.cells.has(NodeKey.cell(floori(at.x * 2), 0, floori(at.z * 2))):
				bare += 1
			d += 0.05
	t.check(open == 0, name + "the ring is closed (%d)" % open)
	t.check(bare == 0, name + "the floor reaches the wall everywhere (%d)" % bare)
	for k in w.cells:
		var c := w.box_of(k)
		for i in 4:
			var at := Vector2(c.position.x + (i & 1) * 0.5, c.position.z + (i >> 1) * 0.5)
			for side in RoundTower.sides(width):
				if at.dot(Vector2.from_angle(side * TAU / RoundTower.sides(width))) > half:
					t.check(false, name + "a floor block sticks out")
					return

	# A door lets people in, a slit doesn't, and the room stays a room.
	var out := Vector3(0, 0, half + 1.5)
	var inside := Vector3(0, 0.5, 0)
	t.check(preload("nav_tests.gd")._walk(w, out, inside).is_empty(), name + "no way in without a door")
	w.swap_piece(_id(w, 0), "round%dDoor" % width)
	t.check(not preload("nav_tests.gd")._walk(w, out, inside).is_empty(), name + "a way in through the door")
	w.swap_piece(_id(w, 1, 3), "round%dSlit" % width)
	var rooms := Rooms.new(w)
	rooms.find()
	t.check(rooms.list.size() == 2, name + "a room on each roofed storey (%d: %s)" % [rooms.list.size(), rooms.list.map(func(r: Rooms.Room) -> float: return r.area)])
	t.check(w.pieces.size() == many, name + "nothing falls over a door or slit")
	w.carve([NodeKey.piece(_id(w, 2, 3))])
	t.check(w.pieces.size() == many - 1, name + "a panel can go and the rest stays (%d)" % w.pieces.size())
	for opening: String in ["", "Door", "Slit"]:
		var one := BuildWorld.new()
		one.raw_set(NodeKey.piece(1), BuildWorld.PieceNode.new("round%d%s" % [width, opening], "stone", Vector3(0, 1.5, 0), PI / 6))
		t.check(TestRun.faces_out(MeshBuilder.build_chunk(one, one.chunks.keys()[0])), name + "drawn from outside " + opening)


static func _joins(t: TestRun) -> void:
	for turns in 4:
		var w := BuildWorld.new()
		w.place_round(RoundTower.corner(6, "stone", Vector3(2, 0, 2), 3, turns))
		t.check(w.pieces.size() == 4, "corner: four panels")
		var box := w.pieces[1].box
		for p: BuildWorld.PieceNode in w.pieces.values():
			box = box.merge(p.box)
		var a := Vector2(sin(turns * PI / 2), cos(turns * PI / 2))
		var b := Vector2(sin(turns * PI / 2 + PI / 2), cos(turns * PI / 2 + PI / 2))
		for way: Vector2 in [a, b]:  # its two ends lie 3 m from the middle, on the grid
			var edge := box.end if way.x + way.y > 0.5 else box.position
			t.check(absf((Vector2(edge.x, edge.z) - Vector2(2, 2)).dot(way) - 3) < 1e-3, "corner: ends flush with a straight wall")
	# A straight wall in mid-air holds on to a round one.
	var w := _tower(6, 1)
	w.place([NodeKey.cell(6, 4, 0)], "stone")
	t.check(w.has(NodeKey.cell(6, 4, 0)), "tower: a straight wall leans on it")


static func _edits(t: TestRun) -> void:
	var w := BuildWorld.new()
	var plan := RoundTower.tower(6, "stone", Vector3.ZERO, 3, true)
	t.check(RoundTower.problem(w, plan) == "", "tower: free ground")
	w.place_round(plan)
	t.check(RoundTower.problem(w, plan) != "", "tower: not twice in one place")
	t.check(RoundTower.problem(w, RoundTower.tower(6, "stone", Vector3(0, 3, 0), 3, false)) == "", "tower: the next storey fits")
	w.paint([NodeKey.piece(1)], "#123456")
	w.swap_piece(1, "round6Door")
	t.check(w.pieces[1].def_id == "round6Door" and w.pieces[1].paint == "#123456", "tower: a door keeps the paint")
	for i in 3:
		w.undo()
	t.check(w.mats.is_empty(), "tower: one undo step to build it")


static func _saves(t: TestRun) -> void:
	var w := _tower(6, 2)
	w.place_round(RoundTower.corner(4, "brick", Vector3(9, 0, 0), 1, 0))
	w.swap_piece(_id(w, 0), "round6Door")
	var saved := w.serialize()
	var again := BuildWorld.new()
	t.check(again.load_save(JSON.parse_string(JSON.stringify(saved))) == "", "tower: loads")
	t.check(TestRun.canon(again.serialize()) == TestRun.canon(saved), "tower: a save keeps everything")
	var door: Array = saved.pieces.filter(func(row: Array) -> bool: return row[1] == "round6Door")[0]
	t.check(door[-1].shape == "compound" and door[-1].parts.size() == 4 and door[-1].solids.size() == 4, "tower: a door carries its boxes for the games")
	var low: Array = saved.pieces.filter(func(row: Array) -> bool: return row[1] == "round4")[0]
	t.check(low[-1].parts == [[0.0, 0.0, 0.0, low[-1].size[0], 1.0, low[-1].size[2]]], "tower: so does a plain one, at its height (%s)" % [low[-1]])
	var old := BuildWorld.new()
	old.place_piece("roundTower", "stone", Vector3(0, 1.5, 0))
	t.check(old.pieces.size() == 1, "tower: the old square one still loads")
