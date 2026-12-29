# Room moods and the day cycle, on hand-made rooms: no detection needed.
class_name MoodTests
extends RefCounted


static func _room(cells: Array[Vector2i], floor_y: float, ceiling: Callable) -> Rooms.Room:
	var r := Rooms.Room.new()
	r.floor_y = floor_y
	for c in cells:
		r.cells.append(c)
		r.space.append(c)
		r.ceilings.append(ceiling.call(c))
	return r

static func _rect(x0: int, z0: int, x1: int, z1: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(x0, x1):
		for z in range(z0, z1):
			out.append(Vector2i(x, z))
	return out

static func _volume(boxes: Array[AABB]) -> float:
	var sum := 0.0
	for b in boxes:
		sum += b.get_volume()
	return sum


static func run(t: TestRun) -> void:
	_moods(t)
	_boxes(t)
	_where(t)
	_day(t)
	_real(t)


static func _moods(t: TestRun) -> void:
	for p in RoomMood.PRESETS:
		var mood := RoomMood.clean(p.mood)
		t.check(mood.size() == p.mood.size() and RoomMood.name_of(mood) == p.name, "mood: preset " + p.name)
		t.check(RoomMood.clean(JSON.parse_string(JSON.stringify(mood))) == mood, "mood: %s survives a save" % p.name)
	t.check(RoomMood.clean(null).is_empty() and RoomMood.clean({fog = 3, light = "red?", sound = "../x"}).is_empty(),
		"mood: nonsense from a file is dropped")
	var odd := RoomMood.clean({light = "#ff0000", bright = 99, thick = 0.2, extra = 1})
	t.check(odd == {light = "ff0000", bright = 1.5}, "mood: limits, and no numbers for a part that is off")
	t.check(RoomMood.clean({sound = "wind"}).volume == 0.6, "mood: missing numbers get a default")
	t.check(RoomMood.name_of(odd) == "Custom" and RoomMood.name_of({}) == "", "mood: names")


static func _boxes(t: TestRun) -> void:
	var flat := func(_c: Vector2i) -> float: return 3.5
	var plain := RoomMood.boxes(_room(_rect(-4, 0, 6, 8), 0.5, flat))
	t.check(plain == [AABB(Vector3(-2, 0.5, 0), Vector3(5, 3, 4))], "boxes: a plain room is one box")
	var corner := RoomMood.boxes(_room(_rect(0, 0, 4, 4) + _rect(4, 0, 8, 2), 0.0, flat))
	t.check(corner.size() == 2 and is_equal_approx(_volume(corner), 24 * 0.25 * 3.5), "boxes: an L shape is two")
	# An 8 m gable at 45 degrees over a 2 m wall.
	var gable := func(c: Vector2i) -> float: return 2.0 + 4.0 - absf(c.x * 0.5 + 0.25)
	var attic := _room(_rect(-8, 0, 8, 12), 0.0, gable)
	var slopes := RoomMood.boxes(attic)
	var under := true
	for b in slopes:
		for c in attic.space:
			var mid := Vector2(c.x * 0.5 + 0.25, c.y * 0.5 + 0.25)
			if Rect2(b.position.x, b.position.z, b.size.x, b.size.z).has_point(mid):
				under = under and b.end.y <= gable.call(c) - 0.249
	t.check(slopes.size() <= 8 and under, "boxes: stay under a sloped roof, %d for a gable" % slopes.size())
	var yard := RoomMood.boxes(_room(_rect(0, 0, 2, 2), 1.0, func(_c: Vector2i) -> float: return INF))
	t.check(yard[0].size.y == RoomMood.OPEN_SKY, "boxes: no ceiling")


static func _where(t: TestRun) -> void:
	var low := _room(_rect(0, 0, 4, 4), 0.0, func(_c: Vector2i) -> float: return 2.5)
	var high := _room(_rect(0, 0, 4, 4), 3.0, func(_c: Vector2i) -> float: return 5.5)
	var rooms: Array[Rooms.Room] = [low, high]
	var by_column := RoomMood.index(rooms)
	t.check(RoomMood.room_at(by_column, Vector3(1, 1.6, 1)) == low
		and RoomMood.room_at(by_column, Vector3(1, 4.6, 1)) == high, "room at a point: storeys")
	t.check(RoomMood.room_at(by_column, Vector3(-0.1, 1.6, 1)) == null
		and RoomMood.room_at(by_column, Vector3(1, 2.6, 1)) == null, "room at a point: outside, and between floors")


static func _day(t: TestRun) -> void:
	var ok := true
	var smooth := true
	var before := DayCycle.at(0.0)
	for i in range(1, 481):
		var s := DayCycle.at(i * 0.05)
		ok = ok and s.direction.y > 0.05 and s.direction.is_normalized() and s.energy >= 0.0 and s.has("zenith")
		smooth = smooth and absf(s.energy - before.energy) < 0.12 \
			and absf(s.ambient_energy - before.ambient_energy) < 0.03
		# Sun and moon swap sides only while the light is out.
		if s.direction.angle_to(before.direction) > 0.3:
			smooth = smooth and minf(s.energy, before.energy) < 0.02
		before = s
	t.check(ok, "day: the light always comes from above")
	t.check(smooth, "day: no jumps in brightness")
	var night := true
	for seg in DayCycle.SEGMENTS:
		night = night and (DayCycle.at(DayCycle.hour_of(seg)).day < 0.5) == (seg >= 8)
	t.check(night, "day: segments 8 to 15 are night, as for the pawn and the night sensor")


# Rooms as detected in the two example buildings: boxes stay inside the room, and a
# mood comes back from a save.
static func _real(t: TestRun) -> void:
	for name: String in ["tavern", "parkour-yard"]:
		var world: BuildWorld = BuildingExport.parse(TestRun.fixture(name)).world
		var found := Rooms.new(world)
		found.find()
		var settings := RoomSettings.new(world)
		settings.resolve(found.list)
		var inside := true
		var filled := 1.0
		var count := 0
		for room in found.list:
			var ceiling := {}
			for i in room.space.size():
				ceiling[room.space[i]] = room.ceilings[i]
			var boxes := RoomMood.boxes(room)
			count += boxes.size()
			var area := 0.0
			for b in boxes:
				area += b.size.x * b.size.z
				for x in range(roundi(b.position.x * 2), roundi(b.end.x * 2)):
					for z in range(roundi(b.position.z * 2), roundi(b.end.z * 2)):
						inside = inside and b.end.y <= ceiling.get(Vector2i(x, z), -INF) + 0.001
			filled = minf(filled, area / (room.space.size() * 0.25))
		t.check(inside and is_equal_approx(filled, 1.0), "mood: %s, boxes fill the rooms and stay inside" % name)
		t.check(count <= 64, "mood: %s, %d rooms take %d boxes" % [name, found.list.size(), count])
		print("  %s: %d rooms, %d boxes" % [name, found.list.size(), count])
		var mood := RoomMood.clean(RoomMood.PRESETS[1].mood)
		settings.set_value(found.list[0], RoomMood.KEY, mood)
		var again := BuildWorld.new()
		again.load_save(JsonText.parse(JsonText.stringify(world.serialize())))
		var loaded := RoomSettings.new(again)
		loaded.resolve(found.list)
		t.check(RoomMood.clean(loaded.get_value(found.list[0], RoomMood.KEY)) == mood, "mood: %s, survives a save" % name)
