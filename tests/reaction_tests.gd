class_name ReactionTests
extends RefCounted
## Reacting pieces: where a path opens a wall, where it doesn't, and going back.

static var _reads := 0


## A small stand-in world; `swap` turns it a quarter so every case runs on both axes.
class Plot:
	var cells := {}
	var walls := {}
	var path := {}
	var swap := false
	var raise := 0
	var boxes: Array[AABB] = []

	func cell(x: int, y: int, z: int) -> void:
		cells[NodeKey.cell(z, y + raise, x) if swap else NodeKey.cell(x, y + raise, z)] = "stone"

	func wall_x(x: int, y: int, z: int) -> void: # thin wall along x
		walls[NodeKey.wall(z, y + raise, x, 1) if swap else NodeKey.wall(x, y + raise, z, 0)] = "stone"

	func paint(x0: int, z0: int, x1: int, z1: int, on := true) -> void:
		for x in range(x0, x1 + 1):
			for z in range(z0, z1 + 1):
				var p := Vector2i(z, x) if swap else Vector2i(x, z)
				if on:
					path[p] = true
				else:
					path.erase(p)

	## Front wall at z = 0 with a floor behind it, `tall` rows on top of the floor.
	func house(block: bool, tall := 6) -> void:
		for x in range(-8, 8):
			for z in range(0, 10):
				cell(x, 0, z)
			for y in range(1, tall + 1):
				if block:
					cell(x, y, 0)
				else:
					wall_x(x, y, 0)

	func garden_wall(tall: int) -> void:
		for x in range(-8, 8):
			for y in tall:
				wall_x(x, y, 0)

	func view() -> DoorwayFinder.View:
		var v := DoorwayFinder.View.new()
		v.cells = cells
		v.walls = walls
		v.is_path = func(x: int, z: int) -> bool:
			ReactionTests._reads += 1
			return path.has(Vector2i(x, z))
		v.ground = func(_x: float, _z: float) -> float: return raise * 0.5
		v.blocked = func(b: AABB) -> bool: return boxes.any(func(o: AABB) -> bool: return o.intersects(b))
		return v

	func find() -> Array[DoorwayFinder.Site]:
		return DoorwayFinder.find(view(), Rect2i(-40, -40, 80, 80))


static func run(t: TestRun) -> void:
	for swap: bool in [false, true]:
		for block: bool in [false, true]:
			for raise: int in [0, 3]:
				_doorways(t, swap, block, raise)
	_shapes(t)
	_refusals(t)
	for block: bool in [false, true]:
		_in_world(t, block)
	_world_cases(t)
	_cost(t)


static func _plot(swap := false, raise := 0) -> Plot:
	var p := Plot.new()
	p.swap = swap
	p.raise = raise
	return p


static func _doorways(t: TestRun, swap: bool, block: bool, raise: int) -> void:
	var name := "react (%s, %s, raised %d): " % ["z" if swap else "x", "block" if block else "thin", raise]
	var p := _plot(swap, raise)
	p.house(block)
	p.paint(-1, -10, 1, 0)
	var got := p.find()
	t.check(got.size() == 1 and got[0].refused.is_empty(), name + "a path up to a house opens one doorway")
	if got.size() != 1:
		return
	var s := got[0]
	t.check(s.kind == DoorwayFinder.Kind.DOOR and s.width == 2 and s.start == -1, name + "1 m door, centred on the path")
	t.check(s.base == raise + 1 and s.rows == 4 and s.keys.size() == 8, name + "it stands on the floor, 2 m tall")
	p.paint(-1, 0, 1, 16)
	got = p.find()
	t.check(got.size() == 1 and got[0].kind == DoorwayFinder.Kind.ARCH, name + "a path that goes on makes an arch")
	# From the other side of the same wall, with nothing in front of the house.
	var q := _plot(swap, raise)
	q.garden_wall(6)
	q.paint(-3, -12, 3, 12)
	got = q.find()
	t.check(got.size() == 1 and got[0].kind == DoorwayFinder.Kind.ARCH and got[0].width == 4,
		name + "a wide path through a wall makes one 2 m arch")


static func _shapes(t: TestRun) -> void:
	var p := _plot()
	p.house(false)
	p.paint(-8, -5, 8, -1)
	t.check(p.find().is_empty(), "react: a path along the wall opens nothing")
	p.paint(-40, -12, 40, -1, false)
	p.paint(-40, -12, 40, -7)
	p.paint(2, -7, 4, 0)
	t.check(p.find().size() == 1, "react: a spur off a road opens a doorway")

	p = _plot()
	p.house(false)
	for x in range(-4, 5): # one round dab touching the wall
		for z in range(-4, 5):
			if x * x + z * z <= 14:
				p.paint(x, z - 4, x, z - 4)
	t.check(p.find().is_empty(), "react: one dab beside the wall opens nothing")

	p = _plot()
	p.house(false)
	for i in range(0, 16): # coming in at 45 degrees
		p.paint(-i - 2, -i, -i + 2, -i)
	t.check(p.find().size() == 1, "react: a slanting path opens a doorway")

	p = _plot()
	p.garden_wall(2)
	p.paint(-1, -10, 1, 10)
	var got := p.find()
	t.check(got.size() == 1 and got[0].kind == DoorwayFinder.Kind.GAP and got[0].keys.size() == 4,
		"react: a path through a low wall leaves a gap")
	p.paint(-1, 1, 1, 10, false)
	t.check(p.find().is_empty(), "react: a path that stops at a garden wall opens nothing")


static func _refusals(t: TestRun) -> void:
	var p := _plot()
	p.house(false, 4)
	p.paint(-1, -10, 1, 0)
	var got := p.find()
	t.check(got.size() == 1 and not got[0].refused.is_empty(), "react: no doorway without wall above it")

	p = _plot()
	p.house(false)
	p.paint(-1, -10, 1, 0)
	p.boxes = [AABB(Vector3(-0.2, 1, -0.2), Vector3(0.4, 0.4, 0.2))]
	got = p.find()
	t.check(got.size() == 1 and not got[0].refused.is_empty(), "react: a torch on the wall stops it")

	p = _plot()
	p.house(false)
	for x in range(-8, 8):
		for z in range(0, 10):
			p.cell(x, 1, z)
	p.paint(-1, -10, 1, 0)
	got = p.find()
	t.check(got.size() == 1 and not got[0].refused.is_empty(), "react: no doorway onto a floor two steps up")

	p = _plot()
	p.house(false)
	p.paint(7, -10, 9, 0)
	got = p.find()
	t.check(got.all(func(s: DoorwayFinder.Site) -> bool: return s.start + s.width < 8), "react: the building's corner stays")


# ---------- in a real building ----------
const PATH := 4


static func _house(block := false, mat := "stone") -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 1, 6, block == false), mat)
	return w


## One brush stroke along z at x = 0, or erase it.
static func _stroke(w: BuildWorld, z0: float, z1: float, layer := PATH, x := 0.0, radius := 1.0) -> void:
	var z := z0
	while z <= z1:
		w.brush_terrain(Terrain.BrushOp.PAINT, x, z, radius, 1, 0, layer)
		z += 0.25
	w.end_terrain_stroke()


static func _text(w: BuildWorld) -> String:
	return TestRun.canon(w.serialize())


## Blocks, walls and pieces only: what stands.
static func _solid(w: BuildWorld) -> String:
	var save := w.serialize()
	return TestRun.canon({"cells": save.cells, "walls": save.walls, "pieces": save.pieces})


static func _in_world(t: TestRun, block: bool) -> void:
	var name := "react (%s house): " % ("block" if block else "thin")
	var w := _house(block)
	var painted: int = w.mats.keys()[-1]
	for k: int in w.mats:
		if k < 0 or NodeKey.cell_of(k).y > 0:
			painted = k
			w.paint([k], "#aa3311")  # going back must keep the paint
	var start := _solid(w)
	var fresh := _text(w)
	t.check(w.has(painted), name + "stands")
	_stroke(w, -5, -0.5)
	t.check(w.reactions.size() == 1 and w.pieces.size() == 1, name + "a path stroke cuts a doorway and hangs a door")
	if w.reactions.size() != 1:
		return
	var with_door := _text(w)
	var nav := NavGrid.of(w)
	var inside := nav.nearest(Vector3(0, 0.5, 3), 1)
	t.check(inside >= 0 and not nav.path_to(inside, nav.ways_from(nav.nearest(Vector3(0, 0, -3)))).is_empty(),
			name + "people can walk in")
	w.undo()
	t.check(_text(w) == fresh, name + "one undo takes back path and doorway")
	w.redo()
	t.check(_text(w) == with_door, name + "redo brings both back")

	var copy := BuildWorld.new()
	t.check(copy.load_save(JsonText.parse(JsonText.stringify(w.serialize()))) == "" and _text(copy) == with_door,
			name + "the save keeps it")
	_stroke(copy, -6, 0, 0, 0, 3)
	t.check(copy.reactions.is_empty() and _solid(copy) == start, name + "erasing the path after a reload restores the wall")

	var made := w.reaction_at(Vector3(0, 1.5, 0))
	t.check(made != null and w.reaction_at(Vector3(2.5, 1.5, 0)) == null, name + "pointing finds it")
	w.toggle_plain(made)
	t.check(_solid(w) == start, name + "make plain restores the wall, paint included")
	_stroke(w, -5, -0.5, 0)
	_stroke(w, -5, -0.5)
	t.check(_solid(w) == start, name + "a plain spot stays plain when the path is painted again")
	w.toggle_plain(w.reaction_at(Vector3(0, 1.5, 0)))
	t.check(w.reactions.size() == 1 and not w.reactions[0].plain and w.pieces.size() == 1, name + "and can react again")
	w.undo()
	t.check(_solid(w) == start and w.reactions[0].plain, name + "both ways are one undo step")


static func _world_cases(t: TestRun) -> void:
	var w := _house()
	_stroke(w, -5, -0.5)
	var hole: Array = w.reactions[0].before.keys()
	w.place(hole, "wood")
	t.check(w.reactions[0].plain and w.has(hole[0]), "react: a doorway filled in by hand stays filled")
	_stroke(w, -5, -0.5, 0)
	t.check(w.mats[hole[0]] == BuildWorld.mat_index["wood"], "react: and erasing the path leaves that wall alone")

	w = _house()
	_stroke(w, -5, -0.5)
	w.carve(w.mats.keys())
	t.check(w.reactions.is_empty() and w.pieces.is_empty(), "react: a torn down house leaves nothing behind")
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 1, 6, true), "wood")
	t.check(w.reactions.size() == 1, "react: a house built where a path ends gets its doorway")

	w = _house()
	w.react = false
	_stroke(w, -5, -0.5)
	t.check(w.reactions.is_empty() and w.walls.size() == 12 * 4 * 6, "react: switched off, a path only paints")

	w = _house()
	w.place_decor(BuilderOps.decor_json("torch", Vector3(0, 1.6, -0.08), PI))
	_stroke(w, -5, -0.5)
	t.check(w.reactions.is_empty() and w.react_notes.size() == 1, "react: a torch in the way is left alone, with a reason")

	w = BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 0, 6, true), "stone")  # as the Room tool builds it
	_stroke(w, -5, -0.5)
	t.check(w.reactions.size() == 1 and w.reactions[0].site.base == 0, "react: a room with its floor level with the ground")

	# A ledge the wall can just carry, but not over a doorway.
	w = _house()
	var ledge := [NodeKey.cell(0, 6, -1), NodeKey.cell(0, 6, -2), NodeKey.cell(0, 6, -3)]
	w.place(ledge, "stone")
	var before := _solid(w)
	var held := w.support.duplicate()
	_stroke(w, -5, -0.5)
	t.check(w.has(ledge[2]) and _solid(w) == before and w.react_notes.size() == 1,
			"react: no doorway where part of the building would fall")
	t.check(w.support == held, "react: and support is as it was")

	w = _house()
	_stroke(w, -5, -0.5)
	var part := Blueprint.make(w, w.mats.keys(), "House").turn(0)
	w.stamp(part, Vector3i(20, 0, 0))
	t.check(w.reactions.size() == 1 and w.pieces.size() == 2, "react: a stamped copy keeps the door as an ordinary one")
	var file := BuildingExport.BuildingFile.new()
	file.name = "House"
	file.world = w
	var out: Dictionary = BuildingExport.to_json(file).world
	t.check(not out.has("reactions") and out.pieces.size() == 2, "react: exports carry the door, not the bookkeeping")

	w = _house()
	_stroke(w, -6, 9, PATH, 0, 3)
	t.check(w.reactions.size() == 2 and w.pieces.is_empty()
			and w.reactions.all(func(r: Reactions.Reaction) -> bool: return r.site.kind == DoorwayFinder.Kind.ARCH),
			"react: a wide path through the house makes an arch in both walls")

	for bad: Variant in [3, [3], [{}], [{"kind": "door", "at": [1]}],
			[{"kind": "door", "at": [0, 0, 1, 0, -1, 2, 1, 4], "before": [[1]]}],
			[{"kind": "door", "at": [0, 0, 1, 0, -1, 2, 1, 4], "before": [[0, 1, 0, 0, "cheese", 0, 0]]}]]:
		t.check(Reactions.from_json(bad).is_empty(), "react: a damaged entry is dropped")


static func _cost(t: TestRun) -> void:
	var p := _plot()
	p.house(false)
	p.paint(-1, -10, 1, 0)
	var area := Rect2i(-3, -12, 7, 14)
	_reads = 0
	var few := DoorwayFinder.find(p.view(), area).size()
	var before := _reads
	for x in range(100, 200): # a town next door
		for z in 60:
			p.cell(x, 0, z)
	_reads = 0
	var again := DoorwayFinder.find(p.view(), area).size()
	t.check(few == again and _reads == before, "react: the cost follows the edit, not the building (%d path reads)" % before)
	_reads = 0
	var t1 := Time.get_ticks_usec()
	DoorwayFinder.find(p.view(), area)
	print("  PERF react: a 5 m path up to a house, %.2f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	p.paint(-40, -40, 40, 40)
	_reads = 0
	var t0 := Time.get_ticks_usec()
	DoorwayFinder.find(p.view(), Rect2i(-40, -40, 81, 81))
	print("  PERF react: whole 40 x 40 m square painted, %d reads, %.1f ms" % [_reads, (Time.get_ticks_usec() - t0) / 1000.0])
	var file := BuildingExport.parse(TestRun.fixture("tavern"))
	var w := file.world
	var k: int = w.walls.keys()[0]
	print("  PERF react: tavern, one wall out %.2f ms with no path, " % TestRun.time(w.carve.bind([k])))
	w.undo()
	_stroke(w, -39, -34)
	print("  PERF react: %.2f ms with a path in the world" % TestRun.time(w.carve.bind([k])))
