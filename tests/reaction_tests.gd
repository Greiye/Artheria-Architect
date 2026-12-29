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
		cells[DoorwayFinder.cell_key(z, y + raise, x) if swap else DoorwayFinder.cell_key(x, y + raise, z)] = "stone"

	func wall_x(x: int, y: int, z: int) -> void: # thin wall along x
		walls[DoorwayFinder.wall_key(z, y + raise, x, 1) if swap else DoorwayFinder.wall_key(x, y + raise, z, 0)] = "stone"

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

	## Do what BuildWorld will do with a plan.
	func settle(r: Reactions, area := Rect2i(-40, -40, 80, 80)) -> Reactions.Plan:
		var p := r.plan(view(), area)
		for old in p.close:
			for k: int in old.before:
				(cells if k >= 0 else walls)[k] = old.before[k]
			r.list.erase(old)
		for s in p.open:
			var made := Reactions.Reaction.new()
			made.site = s
			for k in s.keys:
				var from := cells if k >= 0 else walls
				made.before[k] = from[k]
				from.erase(k)
			r.list.append(made)
		return p


static func run(t: TestRun) -> void:
	for swap: bool in [false, true]:
		for block: bool in [false, true]:
			for raise: int in [0, 3]:
				_doorways(t, swap, block, raise)
	_shapes(t)
	_refusals(t)
	_going_back(t)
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


static func _going_back(t: TestRun) -> void:
	for block: bool in [false, true]:
		var name := "react (%s): " % ("block" if block else "thin")
		var p := _plot()
		p.house(block)
		var cells := p.cells.duplicate()
		var walls := p.walls.duplicate()
		var r := Reactions.new()
		p.paint(-1, -10, 1, 0)
		p.settle(r)
		t.check(r.list.size() == 1 and p.cells.size() + p.walls.size() == cells.size() + walls.size() - 8,
			name + "the doorway is cut")
		t.check(p.settle(r).is_empty(), name + "a second look changes nothing")
		p.paint(-6, -10, 6, -1)
		t.check(p.settle(r).is_empty(), name + "widening the path into a yard leaves the doorway")
		p.paint(-6, -10, 6, 0, false)
		p.settle(r)
		t.check(r.list.is_empty() and p.cells == cells and p.walls == walls, name + "erasing the path puts the wall back")

		p.paint(-1, -10, 1, 0)
		p.settle(r)
		p.paint(-1, 0, 1, 14)
		p.settle(r)
		t.check(r.list.size() == 1 and r.list[0].site.kind == DoorwayFinder.Kind.ARCH, name + "going on through turns the door into an arch")

		# Make plain, as BuildWorld will do it.
		var made := r.list[0]
		t.check(r.at(Vector3(0, 1.5, 0)) == made and r.at(Vector3(3, 1.5, 0)) == null, name + "pointing finds the reaction")
		for k: int in made.before:
			(p.cells if k >= 0 else p.walls)[k] = made.before[k]
		made.plain = true
		t.check(p.settle(r).is_empty() and p.cells == cells and p.walls == walls, name + "a plain spot stays plain")
		p.paint(-1, -10, 1, 14, false)
		p.settle(r)
		p.paint(-1, -10, 1, 0)
		t.check(p.settle(r).is_empty(), name + "even after the path is painted again")

	var p := _plot()
	p.house(false)
	p.paint(-1, -10, 1, 0)
	var r := Reactions.new()
	p.settle(r)
	var key: int = r.list[0].before.keys()[0]
	p.walls[key] = "wood"
	r.hand_edited([key])
	t.check(p.settle(r).is_empty() and p.walls[key] == "wood", "react: a doorway you fill in by hand is yours")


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
