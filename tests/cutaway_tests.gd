## Automatic cutaway: which room is opened, and what hides it.


static func _look(w: BuildWorld, target: Vector3, eye: Vector3) -> Cutaway:
	var found := Rooms.new(w)
	found.find()
	var cut := Cutaway.new()
	cut.eye = eye
	var stairs: Array[AABB] = []
	for p: BuildWorld.PieceNode in w.pieces.values():
		if Catalog.pieces[p.def_id].kind == "stairs":
			stairs.append(p.box)
	cut.look_into(Cutaway.pick(RoomMood.index(found.list), target, cut), found.list, stairs)
	return cut


## Two rooms of 5 x 5 m one behind the other, two storeys, thin or block walls.
static func _house(thin: bool) -> BuildWorld:
	var w := BuildWorld.new()
	var more := 0 if thin else 1  # a block wall stands on the far side of its line
	for y: int in [0, 7]:
		w.place(TestRun.block(0, y, 0, 10 + more, y + 1, 20 + more), "iron")
		for z: int in [0, 10]:
			w.place(BuilderOps.room_keys(0, z, 10, z + 10, y + 1, 6, thin).filter(
					func(k: int) -> bool: return not w.mats.has(k)), "stone")
	w.place(TestRun.block(0, 14, 0, 10 + more, 15, 20 + more), "iron")
	return w


static func run(t: TestRun) -> void:
	_chooses(t)
	_hides(t)
	_slopes(t)
	_decor(t)


static func _chooses(t: TestRun) -> void:
	var w := _house(true)
	var found := Rooms.new(w)
	found.find()
	var index := RoomMood.index(found.list)
	var none := Cutaway.new()
	t.check(found.list.size() == 4, "cutaway: four rooms in the test house")
	t.check(Cutaway.pick(index, Vector3(2.5, 1, 2.5), none).floor_y == 0.5, "cutaway: the ground floor")
	t.check(Cutaway.pick(index, Vector3(2.5, 5, 2.5), none).floor_y == 4.0, "cutaway: the floor above, from a higher target")
	t.check(Cutaway.pick(index, Vector3(2.5, -5, 2.5), none).floor_y == 0.5, "cutaway: from below, the lowest")
	t.check(Cutaway.pick(index, Vector3(-3, 1, 2.5), none) == null, "cutaway: none outside")
	var cut := Cutaway.new()
	cut.look_into(Cutaway.pick(index, Vector3(2.5, 1, 2.5), none))
	t.check(Cutaway.pick(index, Vector3(-0.4, 1, 2.5), cut) == cut.room, "cutaway: just outside, the room stays open")
	t.check(Cutaway.next_storey(found.list, 0.5, 1) == 4.0 and Cutaway.next_storey(found.list, 4.0, -1) == 0.5
			and Cutaway.next_storey(found.list, 4.0, 1) == null, "cutaway: storeys up and down")


static func _hides(t: TestRun) -> void:
	for thin: bool in [true, false]:
		var name := "cutaway, %s walls: " % ("thin" if thin else "block")
		# The back room, seen from in front and a little to the right: over the front room.
		var cut := _look(_house(thin), Vector3(2.5, 1, 2.5), Vector3(5, 12, 22))
		t.check(cut.floor_y == 0.5 and cut.top == 3.5, name + "floor and ceiling")
		var out := -0.075 if thin else 0.0  # the two faces of a wall, from its line
		var into := 0.075 if thin else 0.5
		t.check(cut.hides(Vector3(2.5, 2.5, 5 + into)) and cut.hides(Vector3(2.5, 2.5, 5 + out)), name + "both faces of the near wall go")
		t.check(not cut.hides(Vector3(2.5, 0.7, 5 + into)), name + "its stub stays")
		t.check(not cut.hides(Vector3(2.5, 2.5, into)) and not cut.hides(Vector3(2.5, 2.5, out)), name + "the far wall stays")
		t.check(not cut.hides(Vector3(into, 2.5, 2.5)), name + "and the side wall across")
		t.check(cut.hides(Vector3(2.5, 3.5, 2.5)) and cut.hides(Vector3(2.5, 5, 0)), name + "ceiling and storey above go")
		t.check(cut.hides(Vector3(2.5, 4, 7)), name + "so does the front room's ceiling, which is in the way")
		t.check(not cut.hides(Vector3(2.5, 0.5, 2.5)) and not cut.hides(Vector3(2.5, 2, 2.5)), name + "nothing in the room goes")
		cut.eye = Vector3(2.5, 12, -20)
		t.check(cut.hides(Vector3(2.5, 2.5, out)) and cut.hides(Vector3(2.5, 2.5, into)) and not cut.hides(Vector3(2.5, 2.5, 5 + out)),
				name + "from the other side the other wall")
		t.check(not cut.hides(Vector3(2.5, 4, 7)), name + "the front room is whole again")
		cut.eye = Vector3(2.5, 2, 2.5)
		t.check(not cut.hides(Vector3(2.5, 3.5, 2.5)) and not cut.hides(Vector3(2.5, 2.5, into)), name + "from inside, walls and ceiling stay")
		cut.look_into(null)
		t.check(not cut.hides(Vector3(2.5, 5, 2.5)), name + "no room, nothing goes")

	var w := BuildWorld.new()
	w.dig_cellar(-6, -6, 6, 6, 6, "stone")
	w.place(TestRun.block(-6, -1, -6, 6, 0, 6), "wood")
	var cellar := _look(w, Vector3(0, -2, 0), Vector3(0, 10, 15))
	t.check(cellar.room != null and cellar.hides_ground(Vector3(0, 0, 4)) and not cellar.hides_ground(Vector3(0, 0, -3.5))
			and not cellar.hides_ground(Vector3(0, 0, 12)), "cutaway: the ground in front of a cellar opens, the rest stays")


static func _slopes(t: TestRun) -> void:
	var seed := Scenes.make("seed").world
	var cut := _look(seed, Vector3(0, 1, 0), Vector3(12, 14, 14))
	var near := 0
	var far := 0
	var pieces := 0
	for p: BuildWorld.PieceNode in seed.pieces.values():
		if Catalog.pieces[p.def_id].kind != "roof" or Catalog.pieces[p.def_id].shape != "box" or absf(p.pos.z) < 0.4 or absf(p.pos.x) > 3:
			continue
		pieces += 1
		var under := p.at * Vector3(0, -Catalog.pieces[p.def_id].size.y / 2, 0)
		if under.z > 0:
			near += int(cut.hides(under))
		else:
			far += int(not cut.hides(under))
	t.check(pieces > 0 and near > 0 and near + far == pieces, "cutaway: the near slope goes, the far one stays (%d + %d of %d)" % [near, far, pieces])

	var tall := Scenes.make("fourstory").world
	cut = _look(tall, Vector3(0, 4, 0), Vector3(12.7, 17, 20.7))
	t.check(cut.hides(Vector3(4.9, 5, -2)), "cutaway: a thin wall seen at a slant goes too")
	t.check(TestRun.time(func() -> void:
		for i in 1000:
			cut.hides(Vector3(5, 5, 5))) < 100, "cutaway: 1000 points in under 100 ms")


static func _decor(t: TestRun) -> void:
	var cut := _look(_house(true), Vector3(2.5, 1, 2.5), Vector3(5, 12, 22))
	var torch := func(z: float, yaw: float) -> Dictionary: return BuilderOps.decor_json("torch", Vector3(2.5, 2, z), yaw)
	t.check(cut.hides_decor(torch.call(4.925, PI)), "cutaway: a torch goes with the near wall it hangs on")
	t.check(not cut.hides_decor(torch.call(0.075, 0.0)), "cutaway: one on the far wall stays")
	t.check(not cut.hides_decor(BuilderOps.decor_json("table", Vector3(2.5, 0.5, 4), 0)), "cutaway: furniture in the room stays")
	t.check(cut.hides_decor(BuilderOps.decor_json("table", Vector3(2.5, 4, 2.5), 0)), "cutaway: furniture upstairs goes")
	t.check(cut.hides_decor(MachineCatalog.part_json("mech_door", Vector3(2.5, 0.5, 5), 0)), "cutaway: so does a door in the near wall")
