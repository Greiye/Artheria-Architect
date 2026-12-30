## What is under the cursor: block, wall, piece, decor, smooth roof or ground. Walks
## the ray from cell to cell, so a click finds the exact face it points at.
class_name Picker

const REACH := 600.0
enum See { ALL, NO_WIRE, BUILT }  ## which decor stops the ray; BUILT: none

const NOTHING := 0  ## Hit.key when it is no node; that cell is 512 m away


class Hit:
	var point: Vector3
	var normal := Vector3.UP
	var key := NOTHING
	var decor_id := 0
	var roof := -1
	var liquid := NOTHING
	var ground := false
	var riding := false  ## on what a bearing or piston carries; decor_id is that part


## Set by Machines: what they carry is clicked where it is now.
var movers: Movers
var _world: BuildWorld
var _decor: Array[AABB] = []
var _decor_ids: Array[int] = []
var _wires: Dictionary[int, bool] = {}
var _anchors: Array[Vector3] = []
var _cutaway := Cutaway.new()


func use(world: BuildWorld) -> void:
	_world = world


## What it hides can't be clicked.
func heed(cutaway: Cutaway) -> void:
	_cutaway = cutaway


## Call when the decor changed.
func sync(world: BuildWorld) -> void:
	use(world)
	_decor.clear()
	_decor_ids.clear()
	_wires.clear()
	_anchors.clear()
	for d: Variant in world.decor:
		var box := DecorShape.bounds(d)
		if not DecorShape.has_bounds(box):
			continue
		if Wires.is_wire(d):
			_wires[DecorShape.id_of(d)] = true
		# Between the corners of a large cog and around a shaft there is room for other parts.
		var boxes: Array[AABB] = [box]
		if RotationParts.is_part(d.type):
			boxes = RotationParts.boxes(d)
		for b in boxes:
			_decor.append(b)
			_decor_ids.append(DecorShape.id_of(d))
			_anchors.append(Cutaway.anchor(d))


## A crate was carried off: it is picked where it is now.
func move_decor(id: int, box: AABB) -> void:
	var i := _decor_ids.find(id)
	if i >= 0:
		_decor[i] = box


func box_of_decor(id: int) -> AABB:
	var i := _decor_ids.find(id)
	if i >= 0 and DecorShape.type_of(_world.decor_by_id(id)) == "mech_crate":
		return _decor[i]
	return DecorShape.bounds(_world.decor_by_id(id))


## The nearest thing along a ray, or null. Nothing above the cut is hit but the
## ground, which is never cut. Without liquids the ray goes through them.
func cast(o: Vector3, d: Vector3, cut := INF, ground_only := false, liquids := false, see := See.NO_WIRE) -> Hit:
	var hit: Hit = null
	var best := _world.terrain.raycast(o, d, REACH)
	if best < INF and not _cutaway.hides_ground(o + d * best):
		hit = Hit.new()
		hit.ground = true
	else:
		best = REACH
	var skip := 0.0
	if o.y > cut and d.y < -1e-4:
		skip = (cut - 0.001 - o.y) / d.y
	if ground_only or skip >= best:
		return _placed(hit, o, d, best)

	if cut == INF:
		var roofs := _world.roofs_by_index()
		for i in roofs:
			var t := roofs[i].raycast(o, d, best)
			if t < best and not _cutaway.hides(o + d * t):
				best = t
				hit = Hit.new()
				hit.roof = i
	var from := o + d * skip
	var box := DecorShape.NONE
	for id in _world.pieces:
		var p := _world.pieces[id]
		var t := _enter(p.box, from, d) + skip
		if p.slanted and t < best:  # its box is mostly air
			var back := p.at.affine_inverse()
			t = _enter(AABB(-p.size / 2, p.size), back * from, back.basis * d) + skip
		if t < best and not _cutaway.hides(o + d * t):
			best = t
			box = _world.pieces[id].box
			hit = Hit.new()
			hit.key = NodeKey.piece(id)
	for i in _decor.size():
		if see == See.BUILT or see == See.NO_WIRE and _wires.has(_decor_ids[i]):
			continue
		var t := _enter(_decor[i], from, d) + skip
		if t < best and not _cutaway.hides(_anchors[i]):
			best = t
			box = _decor[i]
			hit = Hit.new()
			hit.decor_id = _decor_ids[i]

	if movers != null:
		for mover in movers.movers:
			if mover.load == null:
				continue
			var back := Movers.pose(mover).affine_inverse()
			var met := mover.load.ray(back * from, back.basis * d)
			if not met.is_empty() and met[0] + skip < best and not _cutaway.hides(o + d * (met[0] + skip)):
				best = met[0] + skip
				box = DecorShape.NONE
				hit = Hit.new()
				hit.decor_id = mover.id
				hit.riding = true
				hit.normal = back.basis.inverse() * met[1]

	# Cells one by one, with the four walls around each.
	const C := Catalog.CELL
	var cell := Vector3i((from / C).floor())
	var stride := Vector3i(d.sign())
	var next := Vector3(INF, INF, INF)  # distance to the next cell on each axis
	var span := Vector3(INF, INF, INF)
	for a in 3:
		if d[a] != 0:
			next[a] = skip + ((cell[a] + int(stride[a] > 0)) * C - from[a]) / d[a]
			span[a] = C / absf(d[a])
	var mats := _world.mats
	var t_in := skip
	var found := 0
	while t_in < best:
		if cell.y >= -128 and cell.y < 383 and absi(cell.x) < 1000 and absi(cell.z) < 1000:
			var k := NodeKey.cell(cell.x, cell.y, cell.z)
			if mats.has(k) and not _cutaway.hides(o + d * t_in):
				best = t_in
				found = k
				break
			for w: int in [-2 * k - 1, -2 * k - 2, -2 * (k + NodeKey.DZ) - 1, -2 * (k + NodeKey.DX) - 2]:
				if mats.has(w):
					var t := _enter(_world.box_of(w), from, d) + skip
					if t < best and not _cutaway.hides(o + d * t):
						best = t
						found = w
		var a := next.min_axis_index()
		t_in = next[a]
		next[a] += span[a]
		cell[a] += stride[a]
	if found != 0:
		hit = Hit.new()
		hit.key = found
		box = _world.box_of(found)
	if liquids:
		var wet := _world.liquids.raycast(from, d, best - skip)
		if not wet.is_empty() and not _cutaway.hides(from + d * wet.t):
			best = wet.t + skip
			hit = Hit.new()
			hit.liquid = wet.key
			box = _world.liquids.box_of(wet.key)
	_placed(hit, o, d, best)
	# A ray that starts inside, where the cut runs through a box, comes from above.
	if DecorShape.has_bounds(box) and hit.roof < 0 and best > skip:
		hit.normal = _face(box, hit.point, d)
	return hit


static func _placed(hit: Hit, o: Vector3, d: Vector3, t: float) -> Hit:
	if hit != null:
		hit.point = o + d * t
	return hit


static func _enter(box: AABB, o: Vector3, d: Vector3) -> float:
	var p: Variant = box.intersects_ray(o, d)
	return INF if p == null else maxf(0, (p - o).dot(d))


## Which face of a box a ray came in by: the one the point lies on, facing the ray.
static func _face(box: AABB, p: Vector3, d: Vector3) -> Vector3:
	var normal := Vector3.UP
	var least := INF
	for a in 3:
		if absf(d[a]) < 1e-8:
			continue
		var gap := absf(p[a] - (box.position[a] if d[a] > 0 else box.end[a]))
		if gap < least:
			least = gap
			normal = Vector3.ZERO
			normal[a] = -signf(d[a])
	return normal
