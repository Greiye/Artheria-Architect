# Room detection on small hand-made buildings, plus the two real fixtures.
extends RefCounted


# 5 x 4 m inside thin walls 3 m high, on a floor slab (top at 0.5 m), roofed with blocks.
static func _hut(roof := true, thin := true) -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(0, 0, 10, 8, 1, 6, thin), "iron")
	if roof:
		_slab(w, 7)
	return w

static func _slab(w: BuildWorld, y: int) -> void:
	w.place(_block(0, 0, 10, 8, y), "iron")

static func _block(x0: int, z0: int, x1: int, z1: int, y: int) -> Array[int]:
	return TestRun.block(x0, y, z0, x1, y + 1, z1)

static func _cut(w: BuildWorld, x0: int, z0: int, x1: int, z1: int, y: int, height: int, thin := true) -> void:
	w.carve(BuilderOps.wall_run_keys(x0, z0, x1, z1, y, height, thin))

static func _wall(w: BuildWorld, x0: int, z0: int, x1: int, z1: int, y: int, height: int) -> void:
	w.place(BuilderOps.wall_run_keys(x0, z0, x1, z1, y, height, true), "iron")

static func _put(w: BuildWorld, type: String, x: float, y: float, z: float) -> void:
	w.place_decor(BuilderOps.decor_json(type, Vector3(x, y, z), 0.0))

static func _show(w: BuildWorld) -> String:
	var r := Rooms.new(w)
	r.find()
	return "; ".join(r.list.map(func(q: Rooms.Room) -> String: return "%s %d @%s %sm2" % [q.name, q.stars, q.floor_y, q.area])) \
		+ "|" + ", ".join(r.unhoused.map(func(h: Array) -> String: return "%s: %s" % h))


static func run(t: TestRun) -> void:
	var is_like := func(w: BuildWorld, want: String, name: String) -> void:
		var got := _show(w)
		t.check(got == want, "rooms: %s (%s)" % [name, got])
	const ONE := "Room 0 @0.5 20.0m2|"

	is_like.call(_hut(), ONE, "sealed box")
	for door: Array in [[2, 4, ONE, "1 m doorway"], [4, 4, ONE, "2 m doorway"], [5, 4, "|", "2.5 m opening is no doorway"], [2, 6, "|", "gap without a wall above"]]:
		var w := _hut()
		_cut(w, 3, 8, 3 + door[0], 8, 1, door[1])
		is_like.call(w, door[2], door[3])
	var w := _hut()
	_cut(w, 1, 8, 9, 8, 3, 2)
	is_like.call(w, ONE, "4 m wide window")
	w = _hut(false)
	_put(w, "stove", 2, 0.5, 2)
	is_like.call(w, "|Stove: no roof", "no roof")
	w = _hut()
	_cut(w, 3, 8, 8, 8, 1, 4)
	_put(w, "stove", 2, 0.5, 2)
	is_like.call(w, "|Stove: open on one side", "open side")
	w = _hut()
	_put(w, "stove", 8, 0, 8)
	is_like.call(w, ONE + "Stove: outside", "stove in the yard")
	w = _hut()
	_put(w, "bed", 2, 4, 2)
	is_like.call(w, ONE + "Bed: outside", "bed on the roof is not in the room below")

	# Block walls stand on the grid cells at z = 0 and 8, x = 0 and 10: 9 x 7 cells inside.
	w = _hut(false, false)
	w.place(_block(0, 0, 11, 9, 7), "iron")
	is_like.call(w, "Room 0 @0.5 15.75m2|", "block walls")
	_cut(w, 3, 8, 5, 8, 1, 4, false)
	is_like.call(w, "Room 0 @0.5 15.75m2|", "doorway through blocks")
	_cut(w, 3, 8, 8, 8, 1, 4, false)
	is_like.call(w, "|", "wide opening through blocks")

	w = _hut()
	_wall(w, 5, 0, 5, 8, 1, 6)
	_cut(w, 5, 3, 5, 5, 1, 4)
	is_like.call(w, "Room 0 @0.5 10.0m2; Room 0 @0.5 10.0m2|", "an inner door splits two rooms")
	_cut(w, 5, 3, 5, 5, 1, 6)
	is_like.call(w, ONE, "a gap to the ceiling joins them")
	for on: bool in [false, true]:
		w = _hut()
		_wall(w, 5, 0, 5, 8, 1, 6)
		_cut(w, 5, 2, 5, 6, 1, 6)
		var gate := MachineCatalog.part_json("mech_portcullis", Vector3(2.5, 0.5, 2), PI / 2)
		if on:
			gate["on"] = true
		w.place_decor(gate)
		is_like.call(w, "Room 0 @0.5 10.0m2; Room 0 @0.5 10.0m2|", "a full-height portcullis splits two rooms, on = %s" % on)
	w = _hut()
	_wall(w, 5, 0, 5, 8, 1, 2)
	is_like.call(w, ONE, "half wall inside")
	w = _hut()
	w.place(_block(5, 0, 6, 8, 6), "iron")
	is_like.call(w, ONE, "ceiling beam")

	w = _hut()
	for side: Array in [[0, 0, 10, 0], [0, 8, 10, 8], [0, 0, 0, 8], [10, 0, 10, 8]]:
		_wall(w, side[0], side[1], side[2], side[3], 8, 6)
	_slab(w, 14)
	w.carve(_block(2, 2, 4, 6, 7))
	w.place(_block(7, 2, 8, 4, 1), "iron")
	var r := Rooms.new(w)
	r.find()
	t.check(r.list.size() == 2 and r.list.all(func(q: Rooms.Room) -> bool: return q.space.size() == 80)
		and r.list.any(func(q: Rooms.Room) -> bool: return q.floor_y == 0.5 and q.ceilings.size() == 80 and q.ceilings.count(3.5) == 72 and q.ceilings.count(7.0) == 8),
		"rooms: space covers the stair hole and low blocks, and each has its ceiling")
	w.undo()
	_put(w, "bed", 4, 4, 2)
	is_like.call(w, "Bedroom 1 @4.0 18.0m2; Room 0 @0.5 20.0m2|", "two storeys and a stair hole")

	w = _hut(false)
	w.place_roof(RoofDef.make(false, Rect2(0, 0, 5, 4), 3.5, 60))
	is_like.call(w, ONE, "under a smooth roof")
	_slab(w, 7)
	is_like.call(w, "Room 0 @0.5 20.0m2; Room 0 @4.0 15.0m2|", "attic inside a smooth roof")
	w = BuildWorld.new()
	w.dig_cellar(0, 0, 10, 8, 5, "stone")
	_slab(w, 0)
	is_like.call(w, "Room 0 @-2.5 12.0m2|", "cellar")

	for row: Array in [["bed", "Bedroom 1"], ["bed chest rug torch", "Bedroom 3"], ["stove", "Kitchen 1"],
			["tavernCauldron storageShelf barrel", "Kitchen 2"], ["table chair", "Dining room 1"],
			["table chair chair chair", "Dining room 2"], ["chest chest chest", "Storeroom 1"], ["chest chest", "Room 0"],
			["storageShelf", "Storeroom 1"], ["storageShelf barrel barrel lantern", "Storeroom 3"],
			["forge workbench barrel", "Smithy 2"], ["doctorTable torch pot", "Infirmary 3"], ["workbench", "Workshop 1"],
			["bookshelf bookshelf", "Library 1"], ["bookshelf", "Room 0"], ["tavernBarCounter propKeg tavernStool", "Taproom 2"],
			["bakeOven table sack", "Bakery 2"], ["altar pew candelabra", "Chapel 3"], ["loom", "Weaving room 1"],
			["alchemyTable bookshelf", "Laboratory 1"], ["scribeDesk chair", "Scriptorium 1"], ["butcherBlock hangingMeat barrel", "Butchery 2"],
			["bed stove table", "Cottage room 1"], ["stove table chair hearth", "Dining room 2"], ["chair barrel", "Room 0"]]:
		var furniture: Array[String] = []
		furniture.assign(row[0].split(" "))
		var v := RoomTypes.judge(furniture, 20.0)
		var got := "%s %d" % [v.type.get("name", "Room"), v.stars]
		t.check(got == row[1], "rooms: %s = %s (%s)" % [row[0], row[1], got])
	for kinds: Array in RoomTypes.KINDS.values():
		for type: String in kinds:
			t.check(BuilderCatalog.decor.has(type), "rooms: %s is in the catalog" % type)

	var file := BuildingExport.BuildingFile.new()
	file.world = _hut()
	_put(file.world, "stove", 2, 0.5, 2)
	var out := BuildingExport.to_json(file)
	t.check(out.rooms.size() == 1 and out.rooms[0].type == "kitchen" and out.rooms[0].stations == [1]
			and out.rooms[0].min == [0.0, 0.0] and out.rooms[0].max == [5.0, 4.0], "rooms: exported with their stations")
	var back := BuildingExport.parse(JsonText.stringify(out))
	back.world.remove_decor(1)
	t.check(BuildingExport.to_json(back).rooms[0].type == "room", "rooms: a re-export works them out again")

	for row: Array in [["tavern", 3, 1034.5], ["parkour-yard", 14, 180.0]]:
		w = BuildingExport.parse(TestRun.fixture(row[0])).world
		var r2: Array[Rooms] = []
		var copy := TestRun.time(func() -> void: r2.append(Rooms.new(w)))
		var find := TestRun.time(r2[0].find)
		var names := r2[0].list.map(func(q: Rooms.Room) -> String: return "%s %d %.2f" % [q.name, q.stars, q.area])
		print("PERF rooms: %s copy %.1f ms, find %.1f ms off the main thread: %s" % [row[0], copy, find, ", ".join(names)])
		t.check(r2[0].list.size() == row[1] and copy < 20 and find < 500, "rooms: %s has %d rooms" % [row[0], row[1]])

	_panel(t)


static func _panel(t: TestRun) -> void:
	var view := RoomView.new()
	var panel := RoomPanel.new(view)
	var heard: Array = []
	panel.room_selected.connect(func(r: Rooms.Room) -> void: heard.append(r))
	var look := func(w: BuildWorld) -> void:
		view.rooms = Rooms.new(w)
		view.rooms.find()
		view.changed.emit()
	var w := _hut()
	_wall(w, 5, 0, 5, 8, 1, 6)
	look.call(w)
	t.check(panel._list.get_child_count() == 2 and not panel.rows.visible, "room panel: lists both rooms, none selected")
	var left := view.rooms.list.filter(func(r: Rooms.Room) -> bool: return r.cells[0].x == 0)[0] as Rooms.Room
	panel.select(left)
	t.check(heard == [left] and panel.rows.visible, "room panel: selecting shows its rows")
	_put(w, "stove", 1, 0.5, 2)
	look.call(w)
	t.check(heard.size() == 2 and panel.selected.name == "Kitchen" and panel.selected.cells[0].x == 0,
			"room panel: the selection follows the room through an edit")
	w.carve(_block(0, 0, 10, 8, 7))
	look.call(w)
	t.check(heard.back() == null and not panel.rows.visible, "room panel: a lost room is deselected")
	panel.free()
	view.free()
