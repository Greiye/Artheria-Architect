## Automatic cutaway: which room the camera looks at, and what of the building hides it.
## Nothing here changes the world. The shaders ask the same questions for each pixel
## (demo/shaders/cutaway.gdshaderinc): keep the two alike, or clicks land on hidden walls.
##
## Two things go: all above the room's ceiling, over the room and a metre around it, and
## whatever stands between the eye and the room, down to a low stub.
class_name Cutaway

const C := Catalog.CELL
const STUB := 0.35  ## what stays of a wall, above the room's floor
const AROUND := 2  ## cells beside the room that lose their roof too: walls and eaves
const WALL := 0.2  ## a wall and what is fixed to it reach this far into a room
const SLACK := 0.03  ## a ceiling's own underside is in the room when the eye is under it
const OUTSIDE := -1000.0  ## ceiling of a column that isn't in the room
const OPEN_SKY := 3.0  ## height where there is no ceiling
const STEEPEST := 1.0  ## a larger step between two ceilings is no slope
const FAR := 0.25  ## how deep in the wall the anchor of what hangs on it lies

var room: Rooms.Room = null  ## null = nothing is cut
var eye := Vector3.ZERO
var floor_y := 0.0
var top := 0.0  ## of the room: its usual ceiling
var origin := Vector2i.ZERO  ## column of the first entry in `ceilings`
var size := Vector2i.ZERO
## By row (z), then x. r = underside of the ceiling in the middle, or OUTSIDE; g = 1 in the
## room and beside it; b, a = how the ceiling rises along x and z.
var columns := PackedColorArray()


# ---------- which room ----------
## The room to look into when the camera turns about p. Of several storeys the highest
## with its floor below p. On a wall or just outside, the room before stays.
static func pick(by_column: Dictionary, p: Vector3, before: Cutaway) -> Rooms.Room:
	var best: Rooms.Room = null
	for entry: Array in by_column.get(Vector2i(floori(p.x / C), floori(p.z / C)), []):
		var r: Rooms.Room = entry[0]
		if best == null:
			best = r
		elif r.floor_y <= p.y + 0.3:
			if best.floor_y > p.y + 0.3 or r.floor_y > best.floor_y:
				best = r
		elif r.floor_y < best.floor_y:
			best = r
	if best == null and before.room != null and before._is_around(p):
		return before.room
	return best


## Floor of the next storey up (way 1) or down (-1), or null at the last one.
static func next_storey(rooms: Array[Rooms.Room], y: float, way: int) -> Variant:
	var best: Variant = null
	for r in rooms:
		if (r.floor_y - y) * way > 0.3 and (best == null or (r.floor_y - best) * way < 0):
			best = r.floor_y
	return best


## others: the rooms of the building; up a stair hole this one ends at their floor.
## stairs: boxes of stair pieces. Detection leaves out the columns they block.
func look_into(r: Rooms.Room, others: Array[Rooms.Room] = [], stairs: Array[AABB] = []) -> void:
	room = r
	if r == null:
		size = Vector2i.ZERO
		return
	floor_y = r.floor_y
	var over := {}
	for i in r.space.size():
		over[r.space[i]] = r.ceilings[i] if is_finite(r.ceilings[i]) else floor_y + OPEN_SKY
	for other in others:
		if other.floor_y > floor_y:
			for c in other.space:
				if over.get(c, OUTSIDE) > other.floor_y:
					over[c] = other.floor_y
	top = _usual(over)
	for box in stairs:
		if box.position.y < top - 0.3 and box.end.y > floor_y + 0.3:
			_add_stairs(over, box)
	var lo: Vector2i = r.space[0]
	var hi := lo
	for c: Vector2i in over:
		lo = lo.min(c)
		hi = hi.max(c)
	origin = lo - Vector2i.ONE * AROUND
	size = hi - lo + Vector2i.ONE * (2 * AROUND + 1)
	columns.resize(size.x * size.y)
	columns.fill(Color(OUTSIDE, 0, 0, 0))
	for c: Vector2i in over:
		var at := c - origin
		for z in range(at.y - AROUND, at.y + AROUND + 1):
			for x in range(at.x - AROUND, at.x + AROUND + 1):
				columns[z * size.x + x].g = 1
	for c: Vector2i in over:
		var at := c - origin
		columns[at.y * size.x + at.x] = Color(minf(over[c], top), 1, _slope(over, c, Vector2i.RIGHT), _slope(over, c, Vector2i.DOWN))


func _add_stairs(over: Dictionary, box: AABB) -> void:
	var found: Array[Vector2i] = []
	var beside := false
	for x in range(floori(box.position.x / C + 0.1), ceili(box.end.x / C - 0.1)):
		for z in range(floori(box.position.z / C + 0.1), ceili(box.end.z / C - 0.1)):
			found.append(Vector2i(x, z))
			beside = beside or over.has(found[-1])
	if beside:
		for c in found:
			if not over.has(c):
				over[c] = top


## The height most of the ceiling has; under a slope, where none has much, the highest.
static func _usual(over: Dictionary) -> float:
	var count := {}
	var best: float = over.values()[0]
	var highest := -INF
	for c: Vector2i in over:
		var y: float = over[c]
		count[y] = count.get(y, 0) + 1
		highest = maxf(highest, y + (absf(_slope(over, c, Vector2i.RIGHT)) + absf(_slope(over, c, Vector2i.DOWN))) * C / 2)
		if count[y] > count[best]:
			best = y
	return best if count[best] * 5 >= over.size() * 2 else highest


## Rise of the ceiling per metre along an axis. A beam or a step is no slope.
static func _slope(over: Dictionary, c: Vector2i, along: Vector2i) -> float:
	var rises: Array[float] = []
	for rise: float in [over[c] - over.get(c - along, INF), over.get(c + along, INF) - over[c]]:
		if absf(rise) <= STEEPEST:
			rises.append(rise)
		elif is_finite(rise):
			rises.append(0.0)
	if rises.is_empty() or rises[0] * rises[-1] <= 0:
		return 0.0
	return (rises[0] if absf(rises[0]) < absf(rises[-1]) else rises[-1]) / C


# ---------- what is hidden ----------
func hides(p: Vector3) -> bool:
	return room != null and (is_above(p) or hides_ground(p))


## The ground beside a cellar's ceiling stays, or the sky shows through.
func hides_ground(p: Vector3) -> bool:
	return room != null and p.y > floor_y + STUB and _blocks(p)


## Over the room. A ceiling's underside goes with it, unless the eye is below.
func is_above(p: Vector3) -> bool:
	return room != null and p.y > top + (-0.02 if eye.y > top else 0.02) and _is_around(p)


## Decor goes or stays whole, by one point: see anchor.
func hides_decor(d: Variant) -> bool:
	return room != null and hides(anchor(d))


## What hangs on a wall goes with the wall: its point lies in there.
static func anchor(d: Dictionary) -> Vector3:
	var def := DecorShape.def_of(d)
	var pos := DecorShape.pos_of(d)
	var yaw := DecorShape.yaw_of(d)
	var face := DecorShape.face_of(d)
	if face == "floor" or face == "ceiling":  # stands or hangs in the room, whatever it was made for
		return DecorShape.bounds(d).get_center()
	if def == null:
		var part := MachineCatalog.def_of(d)
		var box := DecorShape.bounds(d)
		if DecorShape.has_bounds(box):
			pos = box.get_center()
		if part == null or part.moves:
			return pos
	elif def.rule == "ceiling" and face != "wall":
		return pos + Vector3.DOWN * 0.2
	elif def.rule != "wall" and face != "wall":
		return pos + Vector3.UP * 0.5
	return pos - Vector3(sin(yaw), 0, cos(yaw)) * FAR


func _at(x: int, z: int) -> Color:
	x -= origin.x
	z -= origin.y
	return Color(OUTSIDE, 0, 0, 0) if x < 0 or z < 0 or x >= size.x or z >= size.y else columns[z * size.x + x]


## Ceiling of a column at a point, OUTSIDE when it isn't in the room.
func _ceiling(x: int, z: int, at: Vector3) -> float:
	var c := _at(x, z)
	return c.r + (at.x - (x + 0.5) * C) * c.b + (at.z - (z + 0.5) * C) * c.a


func _is_around(p: Vector3) -> bool:
	return _at(floori(p.x / C), floori(p.z / C)).g > 0


func _is_in(p: Vector3) -> bool:
	var x := floori(p.x / C)
	var z := floori(p.z / C)
	return p.y + (SLACK if eye.y > _ceiling(x, z, eye) else -SLACK) < _ceiling(x, z, p)


## Does the eye see the room behind p?
func _blocks(p: Vector3) -> bool:
	var d := p - eye
	# Walls are thicker than the line they stand on. Inside, but next to the edge on the
	# eye's side: part of a near wall. Outside, next to the edge: part of a far one.
	var x_in := _is_in(p - Vector3(signf(d.x) * WALL, 0, 0))
	var z_in := _is_in(p - Vector3(0, 0, signf(d.z) * WALL))
	if _is_in(p):
		return not (x_in and z_in)
	if x_in or z_in:
		return false
	# Where the ray is within the room's box, as multiples of d.
	var lo := Vector3(origin.x * C, floor_y, origin.y * C)
	var hi := Vector3((origin.x + size.x) * C, top, (origin.y + size.y) * C)
	var from := 0.0
	var to := 1e6
	for a in 3:
		if absf(d[a]) < 1e-5:
			d[a] = 1e-5
		var t0 := (lo[a] - p[a]) / d[a]
		var t1 := (hi[a] - p[a]) / d[a]
		from = maxf(from, minf(t0, t1))
		to = minf(to, maxf(t0, t1))
	if from >= to:
		return false
	# Column by column.
	var at := p + d * (from + 1e-5)
	var x := floori(at.x / C)
	var z := floori(at.z / C)
	var step := Vector2i(1 if d.x > 0 else -1, 1 if d.z > 0 else -1)
	var next := Vector2(((x + int(step.x > 0)) * C - p.x) / d.x, ((z + int(step.y > 0)) * C - p.z) / d.z)
	var span := Vector2(C / absf(d.x), C / absf(d.z))
	for i in size.x + size.y:
		var out := minf(minf(next.x, next.y), to)
		var a := p + d * from
		var b := p + d * out
		if a.y < _ceiling(x, z, a) or b.y < _ceiling(x, z, b):
			return true
		if out >= to:
			return false
		from = out
		if next.x < next.y:
			next.x += span.x
			x += step.x
		else:
			next.y += span.y
			z += step.y
	return false
