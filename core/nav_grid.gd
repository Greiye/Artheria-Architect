## Where a person can walk in a building, and the shortest way there.
##
## The plan is sampled every 0.25 m. Each column keeps every height a body can stand
## at (ground, floors, stair treads, ramps), so storeys stack. A spot counts when a
## body of 0.28 m radius and 1.7 m tall fits; neighbours connect when the step between
## them is at most 0.55 m, one block. Doorways, stairs and ramps all follow from that.
## Furniture blocks at any height and is never a floor. Upright ladders link the floors
## they pass, where there is room to climb.
##
## new() copies what it needs from the world, so build() and the searches can run on
## another thread while the world is edited.
class_name NavGrid

const SPACING := 0.25
const RADIUS := 0.28
const HEIGHT := 1.7
const STEP_UP := 0.55
const MARGIN := 3.0  ## walkable ground kept around the building

# What fills a column between two heights: over the spot itself, beside it, or
# furniture. One int each, in millimetres, so sorting gives columns with rising tops.
enum { INSIDE, NEAR, FURNITURE }
const TOP := 1 << 20
const COLUMN := 1 << 38
const ZERO := 1 << 16  ## heights from -65 m to +65 m


## Every way out of one spot: walking distance to each node and the node before it.
class Ways:
	var from: int
	var distance: PackedFloat64Array  ## INF = no way
	var previous: PackedInt32Array

	func reaches(node: int) -> bool:
		return node >= 0 and distance[node] < INF


# The copy.
var _cells: Array
var _walls: Array
var _pieces: Array
var _solids: Array = []  # [AABB, Transform3D or null, kind]
var _terrain: Terrain
var _thin: float
var _cover := Rect2()
var _covers_any := false

# Columns, with an empty rim so neighbours always exist.
var _x0: int
var _z0: int
var _w: int
var _d: int
var _spans := PackedInt64Array()
var _first := PackedInt32Array()  # first node of each column, plus an end mark
var _y := PackedFloat32Array()  # node: height
var _column := PackedInt32Array()  # node: column
var _links := {}  # node: {node at the other end of a ladder: [length, where to climb]}


## closed: boxes nobody walks through, such as shut doors. reach: points the grid must
## cover even if they lie outside. loads: what bearings and pistons carry, a MovingLoad and
## its pose each.
func _init(world: BuildWorld, reach: Array = [], closed: Array = [], loads: Array = []) -> void:
	_cells = world.cells.keys()
	_walls = world.walls.keys()
	_pieces = world.pieces.values()
	_thin = world.thin
	if not world.terrain.is_level():
		_terrain = Terrain.new(world.terrain.size, world.terrain.res, world.terrain.ox, world.terrain.oz)
		_terrain.h = world.terrain.h.duplicate()
		_terrain._raised = 1
	for d: Variant in world.decor:
		var box := DecorShape.bounds(d)
		if DecorShape.has_bounds(box):
			_cover_box(box)
		var def := DecorShape.def_of(d)
		if def != null:
			var at := DecorShape.place(DecorShape.pos_of(d), DecorShape.yaw_of(d))
			for solid: AABB in DecorShape.solid_boxes(d):  # shaped solids are stairs or caves: climbable
				_solids.append([solid, at, FURNITURE if def.solids.is_empty() else INSIDE])
		elif DecorShape.type_of(d) in ["mech_millstone", "mech_sawmill", "mech_press", "mech_mixer", "mech_saw", "mech_ram", "mech_boulder",
				"mech_worker", "mech_crane", "mech_crate", "flow_cask", "mech_water_wheel", "mech_large_water_wheel",
				"steam_boiler", "steam_firebox", "mech_engine", "mech_hourglass", "mech_water_clock", "mech_sluice"]:
			_solids.append([box, Transform3D.IDENTITY, FURNITURE])
	for p: BuildWorld.PieceNode in _pieces:
		_cover_box(p.box)
	for p: Vector3 in reach:
		_cover_box(AABB(p, Vector3.ZERO))
	for s: Array in loads:
		for box: MovingLoad.Box in s[0].boxes:
			var at: Transform3D = s[1] * box.at
			var size := AABB(-box.half, box.half * 2)
			if absf(at.basis.y.y) < 0.999:  # tipped: what it takes up, square to the grid
				size = Transform3D(at.basis, Vector3.ZERO) * size
				at.basis = Basis.IDENTITY
			_solids.append([size, at, INSIDE])
			_cover_box(at * size)
	for box: AABB in closed + world.liquids.no_walk_boxes():
		_solids.append([box, Transform3D.IDENTITY, FURNITURE])


## Copy and build in one go.
static func of(world: BuildWorld, reach: Array = [], closed: Array = []) -> NavGrid:
	var grid := NavGrid.new(world, reach, closed)
	grid.build()
	return grid


func _cover_box(box: AABB) -> void:
	var r := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	_cover = _cover.merge(r) if _covers_any else r
	_covers_any = true


func node_count() -> int:
	return _y.size()


func build() -> void:
	var boxes := _boxes()
	for box in boxes:
		_cover_box(box)
	_x0 = floori((_cover.position.x - MARGIN) / SPACING) - 1
	_z0 = floori((_cover.position.y - MARGIN) / SPACING) - 1
	_w = ceili((_cover.end.x + MARGIN) / SPACING) - _x0 + 2
	_d = ceili((_cover.end.y + MARGIN) / SPACING) - _z0 + 2
	for box in boxes:
		_add_box(box, INSIDE)
	var ladders := Ladders.runs(_pieces)
	for p: BuildWorld.PieceNode in _pieces:
		if Ladders.upright(p):
			_add_turned(AABB(-p.size / 2, p.size), p.at, FURNITURE)
		elif not Catalog.pieces[p.def_id].passable:
			_add_piece(p)
	for s: Array in _solids:
		_add_turned(s[0], s[1], s[2])
	_spans.sort()
	_make_nodes()
	for ladder in ladders:
		_link_ladder(ladder, ladder.front)
		_link_ladder(ladder, -ladder.front)
	_cells = []
	_walls = []
	_pieces = []


## Blocks and walls as few large boxes: stacked first, then joined side by side.
func _boxes() -> Array[AABB]:
	const C := Catalog.CELL
	var boxes: Array[AABB] = []
	var plans := [PackedInt64Array(), PackedInt64Array(), PackedInt64Array()]  # cells, walls along x, along z
	for k: int in _cells:
		plans[0].append(k >> 9 << 24 | k & 511)  # column above, level as u
	for k: int in _walls:
		var b := (-k - 1) >> 1
		plans[1 if k & 1 else 2].append(b >> 9 << 24 | b & 511)
	for kind in 3:
		var flat := PackedInt64Array()  # equal bottom and height as group; z as v, x as u
		var r := GridMerge.rects(plans[kind])
		for i in range(0, r.size(), 3):
			var x := r[i] >> 35
			var z := r[i] >> 24 & 2047
			var group := ((r[i] & 511) << 10 | r[i + 1]) << 24
			# Walls only join along their own line, so u is the way they run.
			flat.append(group | (z << 12 | x if kind < 2 else x << 12 | z))
		r = GridMerge.rects(flat)
		for i in range(0, r.size(), 3):
			var u := ((r[i] & 4095) - 1024) * C
			var v := ((r[i] >> 12 & 4095) - 1024) * C
			var low := ((r[i] >> 34) - 128) * C
			var high := (r[i] >> 24 & 1023) * C
			if kind == 0:
				boxes.append(AABB(Vector3(u, low, v), Vector3(r[i + 1] * C, high, r[i + 2] * C)))
				continue
			for line in r[i + 2]:
				if kind == 1:
					boxes.append(AABB(Vector3(u, low, v + line * C - _thin / 2), Vector3(r[i + 1] * C, high, _thin)))
				else:
					boxes.append(AABB(Vector3(v + line * C - _thin / 2, low, u), Vector3(_thin, high, r[i + 1] * C)))
	return boxes


static func _span(lo: float, hi: float, kind: int) -> int:
	return (roundi(hi * 1000) + ZERO) * TOP | (roundi(lo * 1000) + ZERO) << 2 | kind


## A box square to the grid. Kind INSIDE becomes NEAR where only the body's rim meets it.
func _add_box(box: AABB, kind: int) -> void:
	var a := box.position
	var b := box.end
	var over := _span(a.y, b.y, kind)
	var beside := _span(a.y, b.y, NEAR if kind == INSIDE else kind)
	const R := RADIUS - 1e-6
	for z in range(maxi(1, ceili((a.z - R) / SPACING) - _z0), mini(_d - 2, floori((b.z + R) / SPACING) - _z0) + 1):
		var wz := (z + _z0) * SPACING
		var gap := maxf(0, maxf(a.z - wz, wz - b.z))
		var reach := sqrt(maxf(0, R * R - gap * gap))
		var row := z * _w
		var from := maxi(1, ceili((a.x - reach) / SPACING) - _x0)
		var to := mini(_w - 2, floori((b.x + reach) / SPACING) - _x0)
		var in_from := to + 1
		var in_to := to
		if gap < 1e-5:
			in_from = maxi(1, ceili((a.x - 1e-5) / SPACING) - _x0)
			in_to = mini(_w - 2, floori((b.x + 1e-5) / SPACING) - _x0)
			for x in range(in_from, in_to + 1):
				_spans.append((row + x) * COLUMN | over)
		for x in range(from, in_from):
			_spans.append((row + x) * COLUMN | beside)
		for x in range(in_to + 1, to + 1):
			_spans.append((row + x) * COLUMN | beside)


## A box turned about the vertical.
func _add_turned(box: AABB, at: Transform3D, kind: int) -> void:
	var world_box := at * box
	if absf(at.basis.x.x) < 1e-4 or absf(at.basis.x.z) < 1e-4:
		_add_box(world_box, kind)
		return
	var over := _span(world_box.position.y, world_box.end.y, kind)
	var beside := _span(world_box.position.y, world_box.end.y, NEAR if kind == INSIDE else kind)
	var back := at.affine_inverse()
	var centre := box.get_center()
	var half := box.size / 2
	for column in _columns(world_box):
		var p := back * Vector3((column % _w + _x0) * SPACING, at.origin.y, (column / _w + _z0) * SPACING) - centre
		var dx := maxf(0, absf(p.x) - half.x)
		var dz := maxf(0, absf(p.z) - half.z)
		var gap := dx * dx + dz * dz
		if gap < RADIUS * RADIUS:
			_spans.append(column * COLUMN | (over if gap < 1e-9 else beside))


func _columns(box: AABB, reach := RADIUS) -> PackedInt32Array:
	var found := PackedInt32Array()
	for z in range(maxi(1, ceili((box.position.z - reach) / SPACING) - _z0),
			mini(_d - 2, floori((box.end.z + reach) / SPACING) - _z0) + 1):
		for x in range(maxi(1, ceili((box.position.x - reach) / SPACING) - _x0),
				mini(_w - 2, floori((box.end.x + reach) / SPACING) - _x0) + 1):
			found.append(z * _w + x)
	return found


# Tilted boards: test the body's centre and two rings around it.
static var _rings := _make_rings()


static func _make_rings() -> PackedVector2Array:
	var points := PackedVector2Array()
	for r: float in [RADIUS - 0.001, RADIUS / 2]:
		for i in 8:
			points.append(Vector2.from_angle(i * PI / 4) * r)
	return points


func _add_piece(p: BuildWorld.PieceNode) -> void:
	var def := Catalog.pieces[p.def_id]
	if def.shape == "box" and absf(p.at.basis.y.y) > 1 - 1e-6:
		_add_turned(AABB(-p.size / 2, p.size), p.at, INSIDE)
		return
	var columns := _columns(p.box)
	for part: PieceShape.Part in PieceShape.of(p):
		for column in columns:
			var x := (column % _w + _x0) * SPACING
			var z := (column / _w + _z0) * SPACING
			var mid := PieceShape.column(p.at, part, x, z)
			if mid != PieceShape.MISS:
				_spans.append(column * COLUMN | _span(mid.x, mid.y, INSIDE))
			var lo := INF
			var hi := -INF
			for r in _rings:
				var s := PieceShape.column(p.at, part, x + r.x, z + r.y)
				lo = minf(lo, s.x)
				hi = maxf(hi, s.y)
			if hi > lo:
				_spans.append(column * COLUMN | _span(lo, hi, NEAR))


func _make_nodes() -> void:
	_first.resize(_w * _d + 1)
	var at := 0
	var end := _spans.size()
	for column in _w * _d:
		_first[column] = _y.size()
		var x := column % _w
		if x == 0 or x == _w - 1 or column < _w or column >= _w * (_d - 1):
			continue
		var soil := 0.0
		if _terrain != null:
			soil = _terrain.height_at((x + _x0) * SPACING, (column / _w + _z0) * SPACING)
		if at == end or _spans[at] >= (column + 1) * COLUMN:  # open ground
			_y.append(soil)
			_column.append(column)
			continue
		var from := at
		while at < end and _spans[at] < (column + 1) * COLUMN:
			at += 1
		var level := roundi(soil * 1000)
		var last := -ZERO
		if _fits(from, at, level):
			_y.append(soil)
			_column.append(column)
			last = level
		for i in range(from, at):
			var s := _spans[i]
			var top := (s >> 20 & 262143) - ZERO
			if s & 3 == INSIDE and top > level + 10 and top > last + 10 and _fits(from, at, top):
				_y.append(top / 1000.0)
				_column.append(column)
				last = top
	_first[_w * _d] = _y.size()


## Can a body stand at this height (mm) among a column's spans?
func _fits(from: int, to: int, level: int) -> bool:
	for i in range(to - 1, from - 1, -1):
		var s := _spans[i]
		var top := (s >> 20 & 262143) - ZERO
		if top <= level + 20:
			return true  # tops only get lower from here
		if (s >> 2 & 262143) - ZERO >= level + 1700:
			continue
		# A block beside the feet may be stepped onto; anything else has to clear them.
		if s & 3 != NEAR or top > level + 550:
			return false
	return true


# ---------- ladders ----------
## Link the floors one side of a ladder passes, each to the next one up.
func _link_ladder(ladder: Ladders.Run, front: Vector3) -> void:
	var foot := Vector3(ladder.x, ladder.lo, ladder.z)
	var ideal := foot + front * Ladders.REACH
	# The climber's column: the closest one on this side with nothing in the way.
	var shafts := []
	for column in _columns(AABB(ideal, Vector3.ZERO), 0.25):
		var at := _over(column, ladder.lo)
		if (at - foot).dot(front) >= 0.3:
			shafts.append([at.distance_squared_to(ideal), column])
	shafts.sort()
	for shaft: Array in shafts:
		if _link_shaft(ladder, shaft[1]):
			return


func _link_shaft(ladder: Ladders.Run, shaft: int) -> bool:
	const NEAR_BY := 0.8
	const SLACK := 0.3
	var at := _over(shaft, 0)
	var landings := []  # [height, distance, node]
	for column in _columns(AABB(at, Vector3.ZERO), NEAR_BY):
		var away := _over(column, 0).distance_to(at)
		if away > NEAR_BY:
			continue
		for n in range(_first[column], _first[column + 1]):
			if _y[n] >= ladder.lo - SLACK and _y[n] <= ladder.hi + SLACK:
				landings.append([_y[n], away, n])
	landings.sort()
	var floors := []  # the closest landing of each floor
	for landing: Array in landings:
		if not _in_sight(point_of(landing[2]), Vector3(at.x, landing[0], at.z)):
			continue
		if floors.is_empty() or landing[0] - floors[-1][0] > STEP_UP:
			floors.append(landing)
		elif landing[1] < floors[-1][1]:
			floors[-1] = landing
	var linked := false
	for i in range(1, floors.size()):
		var low: Array = floors[i - 1]
		var high: Array = floors[i]
		if high[0] - low[0] <= STEP_UP or not _clear(shaft, low[0], high[0] + HEIGHT) \
				or not _in_sight(Vector3(at.x, low[0], at.z), Vector3(ladder.x, low[0], ladder.z)):  # behind a wall
			continue
		var length: float = low[1] + high[1] + (high[0] - low[0]) * 2 + 1  # climbing is slow
		for ends: Array in [[low[2], high[2]], [high[2], low[2]]]:
			var ways: Dictionary = _links.get_or_add(ends[0], {})
			if not ways.has(ends[1]) or ways[ends[1]][0] > length:
				ways[ends[1]] = [length, at]
		linked = true
	return linked


func _over(column: int, y: float) -> Vector3:
	return Vector3((column % _w + _x0) * SPACING, y, (column / _w + _z0) * SPACING)


## Is a column empty between two heights?
func _clear(column: int, from: float, to: float) -> bool:
	var low := roundi(from * 1000) + 20
	var high := roundi(to * 1000)
	var at := _spans.bsearch(column * COLUMN)
	while at < _spans.size() and _spans[at] < (column + 1) * COLUMN:
		var s := _spans[at]
		if (s >> 20 & 262143) - ZERO > low and (s >> 2 & 262143) - ZERO < high:
			return false
		at += 1
	return true


# ---------- finding ways ----------
func point_of(node: int) -> Vector3:
	var column := _column[node]
	return Vector3((column % _w + _x0) * SPACING, _y[node], (column / _w + _z0) * SPACING)


func _column_at(x: float, z: float) -> int:
	var cx := roundi(x / SPACING) - _x0
	var cz := roundi(z / SPACING) - _z0
	return -1 if cx < 0 or cz < 0 or cx >= _w or cz >= _d else cz * _w + cx


## Closest node to a point, or -1. Height counts double, so someone upstairs is not
## matched with the floor below.
func nearest(at: Vector3, within := INF) -> int:
	var best := -1
	var best_d := within * within
	var cx := roundi(at.x / SPACING) - _x0
	var cz := roundi(at.z / SPACING) - _z0
	# Square rings outward, until a ring lies further off than the best so far.
	var last := maxi(maxi(cx, _w - cx), maxi(cz, _d - cz))
	for ring in last + 1:
		if ring > 0 and pow((ring - 0.5) * SPACING, 2) > best_d:
			break
		for z in range(maxi(0, cz - ring), mini(_d - 1, cz + ring) + 1):
			var stride := 1 if absi(z - cz) == ring else maxi(1, 2 * ring)
			for x in range(cx - ring, cx + ring + 1, stride):
				if x < 0 or x >= _w:
					continue
				for n in range(_first[z * _w + x], _first[z * _w + x + 1]):
					var p := point_of(n) - at
					var d := p.x * p.x + p.z * p.z + 4 * p.y * p.y
					if d <= best_d:
						best_d = d
						best = n
	return best


func ways_from(start: int) -> Ways:
	var distance := PackedFloat64Array()
	distance.resize(_y.size())
	distance.fill(INF)
	var previous := PackedInt32Array()
	previous.resize(_y.size())
	previous.fill(-1)
	distance[start] = 0
	var around := PackedInt32Array([-1, 1, -_w, _w, -_w - 1, -_w + 1, _w - 1, _w + 1])
	# Every step is 0.25 m or longer, so nodes in the same 0.25 m of distance can't
	# shorten each other's way: one list per 0.25 m takes the place of a heap.
	var queue: Array[PackedInt32Array] = [PackedInt32Array([start])]
	var level := 0
	while level < queue.size():
		var nodes := queue[level]
		for n in nodes:
			var d := distance[n]
			if int(d * 4 + 1e-6) != level:
				continue  # found a shorter way since
			var y := _y[n]
			var column := _column[n]
			for i in 8:
				var next := column + around[i]
				for m in range(_first[next], _first[next + 1]):
					var rise := absf(_y[m] - y)
					if rise > STEP_UP:
						continue
					var far := d + (0.25 if i < 4 else 0.35355) + rise * 0.5
					if far < distance[m]:
						distance[m] = far
						previous[m] = n
						var slot := int(far * 4 + 1e-6)
						while queue.size() <= slot:
							queue.append(PackedInt32Array())
						queue[slot].append(m)
			if not _links.is_empty() and _links.has(n):
				for m: int in _links[n]:
					var far: float = d + _links[n][m][0]
					if far < distance[m]:
						distance[m] = far
						previous[m] = n
						var slot := int(far * 4 + 1e-6)
						while queue.size() <= slot:
							queue.append(PackedInt32Array())
						queue[slot].append(m)
		level += 1
	var ways := Ways.new()
	ways.from = start
	ways.distance = distance
	ways.previous = previous
	return ways


## Where to stand to use a station: the reachable spot closest to its approach point,
## on the same side of any wall as the furniture. -1 = no way.
func spot_for(station: Stations.Station, ways: Ways) -> int:
	const REACH := 1.5
	var a := station.approach
	var best := -1
	var best_d := REACH * REACH
	for column in _columns(AABB(a, Vector3.ZERO), REACH):
		var d := Vector2((column % _w + _x0) * SPACING - a.x, (column / _w + _z0) * SPACING - a.z).length_squared()
		if d > best_d:
			continue
		for n in range(_first[column], _first[column + 1]):
			if absf(_y[n] - a.y) <= 0.6 and ways.reaches(n) and _in_sight(point_of(n), station.pos):
				best = n
				best_d = d
	return best


func _in_sight(from: Vector3, to: Vector3) -> bool:
	var eye := roundi((from.y + 1.2) * 1000)
	var steps := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.1)
	var last := -1
	for i in range(1, steps):
		var p := from.lerp(to, i / float(steps))
		var column := _column_at(p.x, p.z)
		if column < 0 or column == last:
			continue
		last = column
		var at := _spans.bsearch(column * COLUMN)
		while at < _spans.size() and _spans[at] < (column + 1) * COLUMN:
			var s := _spans[at]
			if s & 3 == INSIDE and (s >> 2 & 262143) - ZERO < eye and (s >> 20 & 262143) - ZERO > eye:
				return false
			at += 1
	return true


## Corner points from the start to a reached node, straightened where the ground
## between them is clear and even. Straight up or down is a ladder.
func path_to(node: int, ways: Ways) -> PackedVector3Array:
	var raw := PackedVector3Array()
	var n := node
	while n >= 0:
		raw.append(point_of(n))
		var before := ways.previous[n]
		if before >= 0 and absf(_y[n] - _y[before]) > STEP_UP:  # only a ladder does that
			var climb: Vector3 = _links[before][n][1]
			raw.append(Vector3(climb.x, _y[n], climb.z))
			raw.append(Vector3(climb.x, _y[before], climb.z))
		n = before
	raw.reverse()
	var path := PackedVector3Array([raw[0]])
	var i := 0
	while i < raw.size() - 1:
		var j := i + 1
		while j + 1 < raw.size() and absf(raw[j + 1].y - raw[j].y) <= STEP_UP and _walkable(raw[i], raw[j + 1]):
			j += 1
		path.append(raw[j])
		i = j
	return path


func _walkable(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.1))
	for i in steps + 1:
		var p := a.lerp(b, i / float(steps))
		var column := _column_at(p.x, p.z)
		if column < 0:
			return false
		var level := false
		for n in range(_first[column], _first[column + 1]):
			level = level or absf(_y[n] - p.y) < 0.14
		if not level:
			return false
	return true
