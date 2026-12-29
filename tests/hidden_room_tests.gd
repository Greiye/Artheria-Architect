# Room settings and hidden rooms, on hand-made rooms and on a detected one.
class_name HiddenRoomTests
extends RefCounted

const RoomTests := preload("room_tests.gd")


static func _room(x0: int, z0: int, x1: int, z1: int, level := 1) -> Rooms.Room:
	var r := Rooms.Room.new()
	r.floor_y = level * 0.5
	for x in range(x0, x1):
		for z in range(z0, z1):
			r.cells.append(Vector2i(x, z))
			r.space.append(Vector2i(x, z))
			r.ceilings.append(r.floor_y + 2.5)
	return r

static func _door(id: int, x: float, z: float, yaw := 0.0, y := 0.5) -> Dictionary:
	return {id = id, type = "mech_door", pos = {x = x, y = y, z = z}, yaw = yaw}

static func _list(rooms: Array) -> Array[Rooms.Room]:
	var out: Array[Rooms.Room] = []
	out.assign(rooms)
	return out


static func run(t: TestRun) -> void:
	_settings(t)
	_hidden(t)
	_mesh(t)
	_detected(t)
	_tool(t)


static func _settings(t: TestRun) -> void:
	var w := BuildWorld.new()
	var s := RoomSettings.new(w)
	var a := _room(0, 0, 10, 8)
	var b := _room(10, 0, 20, 8)
	var up := _room(0, 0, 10, 8, 8)
	var all := _list([a, b, up])
	s.resolve(all)
	s.set_value(a, "hidden", true)
	s.set_value(a, "mood", {fog = 0.5})
	s.set_value(b, "mood", {fog = 0.1})
	t.check(w.room_settings.size() == 2, "settings: one entry per room")
	t.check(s.get_value(a, "hidden") == true and s.get_value(b, "hidden", false) == false
		and s.get_value(up, "hidden") == null, "settings: stay in their own room and storey")

	s.set_value(a, "mood", {fog = 0.7})
	w.undo()
	t.check(s.get_value(a, "mood").fog == 0.5 and s.get_value(a, "hidden") == true, "settings: undo a change")
	w.undo()
	w.undo()
	s.resolve(all)
	t.check(s.get_value(b, "mood") == null and s.get_value(a, "mood") == null
		and s.get_value(a, "hidden") == true, "settings: undo one step at a time")
	w.undo()
	t.check(w.room_settings.is_empty() and not w.can_undo(), "settings: undo to nothing")
	for i in 3:
		w.redo()
	s.resolve(all)
	t.check(s.get_value(b, "mood").fog == 0.1 and s.get_value(a, "mood").fog == 0.5, "settings: redo")
	s.set_value(b, "mood", null)
	t.check(w.room_settings.size() == 1, "settings: an empty entry goes")
	w.undo()

	# Two features, each with its own RoomSettings, before the next detection.
	var second := RoomSettings.new(w)
	second.resolve(all)
	s.set_value(a, "mood", {fog = 0.6})
	second.set_value(a, "hidden", null)
	t.check(w.room_settings.size() == 2 and s.get_value(a, "mood").fog == 0.6
		and s.get_value(a, "hidden") == null, "settings: two users don't overwrite each other")
	w.undo()
	w.undo()

	var loaded := BuildWorld.new()
	loaded.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(loaded.room_settings == w.room_settings and loaded.extra_fields.is_empty(), "settings: survive a save")
	t.check(RoomSettings.read([1, {}, {at = [1, 2]}, {at = ["a", 0, 0], hidden = true}, {at = [1, 1, 1]}, null]).is_empty(),
		"settings: malformed entries are skipped")
	t.check(not BuildWorld.new().serialize().has("roomSettings"), "settings: no field without any")

	s.resolve(_list([]))
	t.check(w.room_settings.size() == 2 and s.get_value(a, "hidden") == null, "settings: sleep without their room")
	var again := _room(0, 0, 10, 8)
	s.resolve(_list([again]))
	t.check(s.get_value(again, "hidden") == true, "settings: come back with it")
	again.cells.erase(Vector2i(w.room_settings[0].at[0], w.room_settings[0].at[2]))
	s.resolve(_list([again]))
	t.check(s.get_value(again, "hidden") == true, "settings: a pillar on the anchor changes nothing")
	var left := _room(0, 0, 4, 8) # a new wall runs over the anchor
	var right := _room(6, 0, 10, 8)
	var other := BuildWorld.new()
	other.room_settings = [{at = [5, 1, 4], hidden = true, mood = {fog = 0.9}}, {at = [8, 1, 4], mood = {fog = 0.3}}]
	var walled := RoomSettings.new(other)
	walled.resolve(_list([left, right]))
	t.check(walled.get_value(right, "mood").fog == 0.3, "settings: a near entry never overrides a room's own")
	t.check(walled.get_value(right, "hidden") == true and walled.get_value(left, "hidden") == null,
		"settings: a near entry goes to one room only")
	var merged := _room(0, 0, 20, 8)
	s.resolve(_list([merged]))
	t.check(s.get_value(merged, "mood").fog == 0.5, "settings: the first entry wins in a merged room")
	s.set_value(merged, "mood", null)
	t.check(s.get_value(merged, "mood") == null and w.room_settings.size() == 1, "settings: clearing clears both")


## The hut of the room tests with a door in its south wall, found, copied and exported.
static func _detected(t: TestRun) -> void:
	var w := RoomTests._hut()
	RoomTests._cut(w, 2, 0, 4, 0, 1, 4)
	w.place_decor(MachineCatalog.part_json("mech_door", Vector3(1.5, 0.5, 0), 0.0))
	var found := Rooms.new(w)
	found.find()
	var s := RoomSettings.new(w)
	s.resolve(found.list)
	t.check(found.list.size() == 1, "hidden: the hut is a room")
	if found.list.is_empty():
		return
	s.set_value(found.list[0], "hidden", true)
	var h := HiddenRooms.new()
	h.update(found.list, s, w.decor)
	t.check(h.doors_of(found.list[0]).size() == 1, "hidden: a real door belongs to a real room")
	t.check(HiddenRoomView.mesh_of(found.list[0], found.list).get_aabb().end.y == 3.5, "hidden: cover reaches the real ceiling")

	var file := BuildingExport.BuildingFile.new()
	file.world = w
	var text := BuildingExport.export_text(file)
	var out: Dictionary = JsonText.parse(text)
	t.check(out.rooms.size() == 1 and out.rooms[0].hidden == true
		and out.rooms[0].doors == [DecorShape.id_of(w.decor[0])], "hidden: the building file says so")
	t.check(BuildingExport.export_text(BuildingExport.parse(text)) == text, "hidden: and still does after a reload")

	var keys: Array = w.cells.keys() + w.walls.keys()
	var part := Blueprint.parse(Blueprint.make(w, keys, "Hut").to_text())
	for r in 4:
		var there := BuildWorld.new()
		there.stamp(part.turn(r), Vector3i(20, 0, 30))
		var rooms := Rooms.new(there)
		rooms.find()
		var set_there := RoomSettings.new(there)
		set_there.resolve(rooms.list)
		var copy := HiddenRooms.new()
		copy.update(rooms.list, set_there, there.decor)
		t.check(copy.rooms.size() == 1 and copy.doors.size() == 1, "hidden: a blueprint keeps it at turn %d" % r)
		there.undo()
		t.check(there.room_settings.is_empty(), "hidden: undoing the stamp takes it away at turn %d" % r)


## The switch and play mode, with the real detector, panel and logic.
static func _tool(t: TestRun) -> void:
	var w := RoomTests._hut()
	RoomTests._cut(w, 2, 0, 4, 0, 1, 4)
	var view := RoomView.new()
	var panel := RoomPanel.new(view)
	var tool := HiddenRoomTool.new(view, panel)
	var look := func() -> void:
		var found := Rooms.new(w)
		found.find()
		view.rooms = found
		view.changed.emit()
		tool.setup(w, LogicSim.new(w))
	look.call()
	panel.select(view.rooms.list[0])
	t.check(not tool.switch.button_pressed, "hidden: switch starts off")
	tool.switch.button_pressed = true # as a click does
	t.check(w.room_settings.size() == 1 and tool.note.text.begins_with("No door"), "hidden: switch marks it, asks for a door")
	var door := MachineCatalog.part_json("mech_door", Vector3(1.5, 0.5, 0), 0.0)
	var door_id := w.place_decor(door)
	var lever := w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(4, 0.5, -1), 0.0))
	w.cycle_link(lever, door_id)
	look.call()
	t.check(tool.switch.button_pressed and tool.note.text.begins_with("1 door"), "hidden: panel follows an edit (%s)" % tool.note.text)
	t.check(tool.covers() == 0, "hidden: no cover while building")
	var sim := tool._sim
	tool.playing = true
	tool.check_doors()
	t.check(tool.covers() == 1, "hidden: covered in play")
	sim.use(lever)
	sim.update(0.3)
	tool.check_doors()
	t.check(tool.covers() == 0, "hidden: lever opens the door, the room shows")
	tool.playing = false
	sim.use(lever)
	sim.update(0.5)
	sim.update(0.5)
	tool.playing = true
	tool.check_doors()
	t.check(tool.covers() == 1, "hidden: covered again on the next play")
	tool.playing = false
	w.undo() # the link
	w.undo() # the lever
	w.undo() # the door
	w.undo() # the switch
	look.call()
	t.check(not tool.switch.button_pressed, "hidden: undo turns the switch off")
	tool.free()
	panel.free()
	view.free()


static func _hidden(t: TestRun) -> void:
	# a | b | c in a row along x, with up above a.
	var a := _room(0, 0, 10, 8)
	var b := _room(10, 0, 20, 8)
	var c := _room(20, 0, 30, 8)
	var up := _room(0, 0, 10, 8, 8)
	var all := _list([a, b, c, up])
	var s := RoomSettings.new(BuildWorld.new())
	s.resolve(all)
	for room in [b, c, up]:
		s.set_value(room, "hidden", true)
	s.set_value(a, "mood", {fog = 0.2})
	var side := PI / 2
	var decor := [_door(1, 5, 2, side), _door(2, 10, 2, side), _door(3, 2, 0), {id = 4, type = "torch"},
		_door(5, 0, 2, side, 4.0), null]
	var h := HiddenRooms.new()
	h.update(all, s, decor)
	t.check(h.rooms == _list([b, c, up]), "hidden: only the marked rooms")
	t.check(h.doors_of(b) == ([1, 2] as Array[int]) and h.doors_of(c) == ([2] as Array[int])
		and h.doors_of(up) == ([5] as Array[int]), "hidden: doors belong to the rooms on their two sides")
	t.check(h.covers_part(decor[1]) and not h.covers_part(decor[0]), "hidden: a door between two hidden rooms is hidden too")
	t.check(h.covers_point(Vector3(7, 1.8, 2)) and not h.covers_point(Vector3(2, 1.8, 2))
		and h.covers_point(Vector3(2, 4.2, 2)) and not h.covers_point(Vector3(7, 9, 2)), "hidden: knows what is inside")
	t.check(h.door_at(1, 0.0).is_empty() and h.door_at(3, 1.0).is_empty(), "hidden: shut or unrelated doors reveal nothing")
	t.check(h.door_at(1, 0.1) == _list([b]) and h.is_revealed(b) and not h.is_revealed(c), "hidden: a door reveals its room")
	t.check(not h.covers_part(decor[1]) and not h.covers_point(Vector3(7, 1.8, 2)), "hidden: what is inside shows with it")
	t.check(h.door_at(1, 0.5).is_empty(), "hidden: only once")
	h.door_at(1, 0.0)
	t.check(h.is_revealed(b), "hidden: stays revealed when the door shuts")
	var b2 := _room(10, 0, 20, 8)
	all = _list([a, b2, c, up])
	s.resolve(all)
	h.update(all, s, decor)
	t.check(h.is_revealed(b2) and not h.is_revealed(c), "hidden: stays revealed after an edit elsewhere")
	t.check(h.door_at(2, 1.0) == _list([c]), "hidden: door to door")
	h.reset()
	t.check(h.enter(Vector3(2, 0.5, 2)) == null and h.enter(Vector3(7, 0.5, 2)) == b2 and h.is_revealed(b2)
		and h.enter(Vector3(7, 0.5, 2)) == null, "hidden: the player reveals the room they get into")
	h.reset()
	t.check(not h.is_revealed(b2) and not h.is_revealed(c), "hidden: covered again when play restarts")

	# A block wall is half a metre thick: the door stands in the middle of it.
	var far := _room(11, 0, 20, 8)
	t.check(HiddenRooms.rooms_beside(_door(9, 5.25, 2, side), _list([far])) == _list([far]), "hidden: door in a block wall")

	var items := [{name = "A"}, {name = "B"}, {name = "C"}, {name = "Up"}]
	h.add_to_export(items, all, s)
	t.check(items[0] == {name = "A", mood = {fog = 0.2}}, "hidden: export leaves other rooms as they are")
	t.check(items[1] == {name = "B", hidden = true, doors = [1, 2] as Array[int]}, "hidden: export names the doors")


static func _mesh(t: TestRun) -> void:
	# An L: 4 x 4 cells and 2 x 2 more. Outline 24 cell edges, 6 rows.
	var l := _room(0, 0, 4, 4)
	var more := _room(4, 0, 6, 2)
	l.cells.append_array(more.cells)
	l.space.append_array(more.space)
	l.ceilings.append_array(more.ceilings)
	var mesh := HiddenRoomView.mesh_of(l)
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.check(points.size() == (4 + 20) * 6, "hidden: cover has strips on top and sides round the edge (%d)" % points.size())
	var facing := true
	for i in range(0, points.size(), 3):
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		if n.y < -0.5:
			facing = false
		elif absf(n.y) < 0.5: # a step outwards leaves the room, a step back stays in
			var m := (points[i] + points[i + 1] + points[i + 2]) / 3.0
			var out := m + n * 0.2
			var back := m - n * 0.2
			if l.cells.has(Vector2i(floori(out.x * 2), floori(out.z * 2))) \
					or not l.cells.has(Vector2i(floori(back.x * 2), floori(back.z * 2))):
				facing = false
	t.check(facing, "hidden: cover faces outwards")

	# Two cells side by side, one lower: two tops, six outer sides and the step between.
	var step := _room(0, 0, 2, 1)
	step.ceilings[1] = 2.0
	points = HiddenRoomView.mesh_of(step).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.check(points.size() == 9 * 6, "hidden: cover follows a ceiling that drops (%d)" % points.size())
	step.ceilings[1] = INF
	points = HiddenRoomView.mesh_of(step).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.check(points.size() == 9 * 6 and points[0].is_finite(), "hidden: cover has a top under open sky")

	# A stair hole: the ceiling there is the upper storey's.
	var below := _room(0, 0, 2, 1)
	below.ceilings[1] = 6.0
	var above := _room(0, 0, 2, 1, 7)
	points = HiddenRoomView.mesh_of(below, _list([below, above])).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var highest := 0.0
	for p in points:
		highest = maxf(highest, p.y)
	t.check(highest == 3.5, "hidden: cover stops at the storey above (%s)" % highest)
