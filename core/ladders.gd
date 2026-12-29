## Ladders and stair steps: the shapes drawn for them, and where a body can climb.
## No Node types. A ladder is a piece standing upright; several stacked on the same spot
## are one ladder. Its local z is the way through it, so it can be climbed from either side.
class_name Ladders

const REACH := 0.4 ## from the rungs to the middle of the climber
const _RAIL := 0.05
const _RUNG_GAP := 0.25
const _STEP := 0.25


## One climbable line, from lo to hi.
class Run:
	var x: float
	var z: float
	var front: Vector3 ## level unit vector out of the rungs; the other side is -front
	var half_width: float
	var lo: float
	var hi: float


## Rails and rungs of a ladder of this size, in piece space.
static func ladder_boxes(size: Vector3) -> Array[AABB]:
	var out: Array[AABB] = []
	var h := size * 0.5
	for side: float in [-h.x, h.x - _RAIL]:
		out.append(AABB(Vector3(side, -h.y, -h.z), Vector3(_RAIL, size.y, size.z)))
	var y := _RUNG_GAP * 0.5
	while y < size.y:
		out.append(AABB(Vector3(-h.x + _RAIL, y - h.y - 0.02, -0.02),
			Vector3(size.x - 2.0 * _RAIL, 0.04, 0.04)))
		y += _RUNG_GAP
	return out


## Steps of a stairs piece as level boxes, rising towards +z around the piece's
## middle. The top of the tilted board is the line feet follow and runs through the middle
## of every step, so walkers never float or sink far.
static func stair_steps(size: Vector3, pitch: float) -> Array[AABB]:
	var out: Array[AABB] = []
	var run := size.z * cos(pitch)
	var rise := size.z * -sin(pitch)
	var count := maxi(1, roundi(rise / _STEP))
	var up := rise / count
	var along := run / count
	var foot := size.y * 0.5 / cos(pitch) - rise * 0.5
	for i in count:
		var top := foot + (i + 0.5) * up
		var bottom := maxf(foot, top - up * 1.2)
		out.append(AABB(Vector3(-size.x * 0.5, bottom, -run * 0.5 + i * along), Vector3(size.x, top - bottom, along)))
	return out


static func upright(p: SupportGraph.PieceNode) -> bool:
	return Catalog.pieces[p.def_id].shape == "ladder" and absf(p.at.basis.y.y) > 0.999


## The ladders among some pieces. Tilted ones are boards, not ladders.
static func runs(pieces: Array) -> Array[Run]:
	var found := []
	for p: SupportGraph.PieceNode in pieces:
		if upright(p):
			found.append([p.pos, p.yaw, Catalog.pieces[p.def_id].size])
	return join(found)


## Join ladders given as [position, yaw, size] into runs.
static func join(ladders: Array) -> Array[Run]:
	var out: Array[Run] = []
	var sorted := ladders.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y - a[2].y * 0.5 < b[0].y - b[2].y * 0.5)
	for l: Array in sorted:
		var pos: Vector3 = l[0]
		var size: Vector3 = l[2]
		var front := Vector3(sin(l[1]), 0, cos(l[1]))
		var lo := pos.y - size.y * 0.5
		var joined := false
		for r in out:
			if absf(r.x - pos.x) < 0.15 and absf(r.z - pos.z) < 0.15 \
					and absf(r.front.dot(front)) > 0.99 and lo <= r.hi + 0.15:
				r.hi = maxf(r.hi, lo + size.y)
				joined = true
				break
		if joined:
			continue
		var run := Run.new()
		run.x = pos.x
		run.z = pos.z
		run.front = front
		run.half_width = size.x * 0.5
		run.lo = lo
		run.hi = lo + size.y
		out.append(run)
	return out


## The ladder a body with its feet here has in its hands, or null. It holds on a little past
## the top, so it can step off onto the floor there.
static func held(runs: Array[Run], feet: Vector3) -> Run:
	for r in runs:
		var d := Vector3(feet.x - r.x, 0, feet.z - r.z)
		if absf(d.dot(r.front)) <= REACH + 0.2 and absf(d.cross(r.front).y) <= r.half_width + 0.1 \
				and feet.y >= r.lo - 0.3 and feet.y <= r.hi + 0.2:
			return r
	return null
