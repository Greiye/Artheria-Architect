## Editable heightfield: heights and a ground layer per vertex on a 0.5 m lattice,
## same save fields as the web version. BuildWorld uses height_at for grounding and
## records the changes for undo. The outermost vertices never move, so the edited
## area always meets the flat ground around it without a gap.
class_name Terrain

enum BrushOp { RAISE, LOWER, FLATTEN, SMOOTH, PAINT }

const LAYERS: Array[Dictionary] = [
	{id = "grass", name = "Grass", color = "#5c8042"},  # matches the flat ground around it
	{id = "dirt", name = "Dirt", color = "#7a5a3b"},
	{id = "sand", name = "Sand", color = "#c8b27a"},
	{id = "stone", name = "Rock", color = "#7d7f78"},
	{id = "path", name = "Path", color = "#9a8466"},
	{id = "moss", name = "Moss", color = "#3f5e34"},
]
const MIN_HEIGHT := -20.0
const MAX_HEIGHT := 40.0

static var _versions := 0

var size: float
var res: float
## Vertices per side.
var n: int
var ox: float
var oz: float
var h: PackedFloat32Array
var layer: PackedByteArray
## Unique across all terrains, so a renderer can compare it alone.
var version: int
## Vertices changed since the renderer last cleared this.
var dirty: Dictionary[int, bool] = {}
var _raised := 0  # vertices with a height
var _painted := 0


func _init(p_size := 80.0, p_res := 0.5, p_ox := NAN, p_oz := NAN) -> void:
	size = p_size
	res = p_res
	n = roundi(size / res) + 1
	ox = -size / 2 if is_nan(p_ox) else p_ox
	oz = -size / 2 if is_nan(p_oz) else p_oz
	h.resize(n * n)
	layer.resize(n * n)
	_bump()


func _bump() -> void:
	_versions += 1
	version = _versions


## No height anywhere: lookups can skip the lattice.
func is_level() -> bool:
	return _raised == 0


## Level and unpainted: nothing worth saving.
func is_untouched() -> bool:
	return _raised == 0 and _painted == 0


func is_unpainted() -> bool:
	return _painted == 0


func index(i: int, j: int) -> int:
	return j * n + i


## Bilinear height; 0 outside the edited area.
func height_at(x: float, z: float) -> float:
	if _raised == 0:
		return 0.0
	var fx := (x - ox) / res
	var fz := (z - oz) / res
	if not (fx >= 0 and fz >= 0 and fx <= n - 1 and fz <= n - 1):
		return 0.0
	var i := mini(n - 2, int(fx))
	var j := mini(n - 2, int(fz))
	var u := fx - i
	var at := j * n + i
	return lerpf(lerpf(h[at], h[at + 1], u), lerpf(h[at + n], h[at + n + 1], u), fz - j)


## Highest ground under a box footprint: corners and centre.
func highest_under(box: AABB) -> float:
	if _raised == 0:
		return 0.0
	var a := box.position
	var b := box.end
	return maxf(height_at((a.x + b.x) / 2, (a.z + b.z) / 2), maxf(
			maxf(height_at(a.x, a.z), height_at(b.x, a.z)), maxf(height_at(a.x, b.z), height_at(b.x, b.z))))


## (lowest, highest) ground over a rectangle in 0.5 m cells.
func range_over_cells(x0: int, z0: int, x1: int, z1: int) -> Vector2:
	if _raised == 0:
		return Vector2.ZERO
	var lo := INF
	var hi := -INF
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			var y := height_at(x * Catalog.CELL, z * Catalog.CELL)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return Vector2(lo, hi)


## Distance along a ray to the ground, or INF.
func raycast(o: Vector3, d: Vector3, max_t: float) -> float:
	if _raised == 0:
		if d.y >= -1e-4:
			return INF
		var t0 := -o.y / d.y
		return t0 if t0 > 0 and t0 <= max_t else INF
	if _above(o, d, 0) < 0:
		return INF  # the eye is underground
	# Nothing reaches higher than the highest vertex: start there.
	var top := maxf(0, _highest())
	var t := 0.0
	if o.y > top:
		if d.y >= -1e-4:
			return INF
		t = (top - o.y) / d.y
	var prev := t
	while t <= max_t:
		t += 0.1
		if _above(o, d, t) <= 0:
			var lo := prev
			var hi := t
			for i in 12:
				var mid := (lo + hi) / 2
				if _above(o, d, mid) <= 0:
					hi = mid
				else:
					lo = mid
			return hi
		prev = t
	return INF


func _above(o: Vector3, d: Vector3, t: float) -> float:
	return o.y + d.y * t - height_at(o.x + d.x * t, o.z + d.z * t)


var _highest_version := -1
var _highest_value := 0.0


func _highest() -> float:
	if _highest_version != version:
		_highest_version = version
		var sorted := h.duplicate()
		sorted.sort()
		_highest_value = sorted[-1]
	return _highest_value


## Apply one dab. Changed vertices are merged into edits (vertex: h0, layer0, h1,
## layer1), keeping each vertex's first "before", so a whole stroke is one diff.
func brush(op: BrushOp, x: float, z: float, radius: float, strength: float, target: float,
		paint: int, edits: Dictionary) -> bool:
	var i0 := maxi(1, floori((x - radius - ox) / res))
	var i1 := mini(n - 2, ceili((x + radius - ox) / res))
	var j0 := maxi(1, floori((z - radius - oz) / res))
	var j1 := mini(n - 2, ceili((z + radius - oz) / res))
	var src := h.duplicate() if op == BrushOp.SMOOTH else h
	var changed := false
	for j in range(j0, j1 + 1):
		var dz := oz + j * res - z
		for i in range(i0, i1 + 1):
			var dx := ox + i * res - x
			var dist := sqrt(dx * dx + dz * dz)
			if dist > radius:
				continue
			var f := 0.5 + 0.5 * cos(PI * dist / radius)
			var id := j * n + i
			var y := h[id]
			var l := layer[id]
			match op:
				BrushOp.RAISE:
					y += strength * f
				BrushOp.LOWER:
					y -= strength * f
				BrushOp.FLATTEN:
					y += (target - y) * minf(1, strength * 2 * f)
				BrushOp.SMOOTH:
					var sum := (src[id - n - 1] + src[id - n] + src[id - n + 1] + src[id - 1] + src[id]
							+ src[id + 1] + src[id + n - 1] + src[id + n] + src[id + n + 1])
					y += (sum / 9 - y) * minf(1, strength * 2 * f)
				BrushOp.PAINT:
					if f > 0.3:
						l = paint
			if edit(id, clampf(y, MIN_HEIGHT, MAX_HEIGHT), l, edits):
				changed = true
	return changed


## Set one vertex and record it.
func edit(id: int, height: float, paint: int, edits: Dictionary) -> bool:
	var h0 := h[id]
	var l0 := layer[id]
	_set_vertex(id, height, paint)
	if h[id] == h0 and paint == l0:
		return false
	var e: Vector4 = edits.get(id, Vector4(h0, l0, 0, 0))
	e.z = h[id]
	e.w = paint
	edits[id] = e
	_bump()
	return true


func _set_vertex(id: int, height: float, paint: int) -> void:
	_raised -= int(h[id] != 0)
	_painted -= int(layer[id] != 0)
	h[id] = height
	layer[id] = paint
	_raised += int(h[id] != 0)
	_painted += int(paint != 0)
	dirty[id] = true


func apply(edits: Dictionary, forward: bool) -> void:
	for id: int in edits:
		var e: Vector4 = edits[id]
		if forward:
			_set_vertex(id, e.z, int(e.w))
		else:
			_set_vertex(id, e.x, int(e.y))
	_bump()


## Where edits (see brush) moved the ground, one square around them included.
func area_of(edits: Dictionary) -> AABB:
	if edits.is_empty():
		return AABB()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for id: int in edits:
		var e: Vector4 = edits[id]
		@warning_ignore("integer_division")
		var foot := Vector3(ox + (id % n) * res, minf(e.x, e.z), oz + (id / n) * res)
		lo = lo.min(foot)
		hi = hi.max(Vector3(foot.x, maxf(e.x, e.z), foot.z))
	return AABB(lo, hi - lo).grow(res + 0.1)


func to_json() -> Dictionary:
	var heights := []
	heights.resize(h.size())
	for i in h.size():
		heights[i] = roundf(h[i] * 1000) / 1000
	return {"size": size, "res": res, "ox": ox, "oz": oz, "h": heights, "layer": Array(layer)}


## Null when the field is not a terrain this reader understands.
static func from_json(o: Variant) -> Terrain:
	if not o is Dictionary or not o.get("h") is Array or not o.get("layer") is Array:
		return null
	for key: String in ["size", "res", "ox", "oz"]:
		if not JsonText.is_num(o.get(key)):
			return null
	var r := float(o.res)
	if not (r > 0 and o.size / r >= 2 and o.size / r <= 2048):
		return null
	var t := Terrain.new(o.size, r, o.ox, o.oz)
	var heights: Array = o.h
	var layers: Array = o.layer
	if heights.size() != t.h.size() or layers.size() != t.h.size():
		return null
	for i in heights.size():
		if not JsonText.is_num(heights[i]) or not JsonText.is_num(layers[i]):
			return null
		if heights[i] != 0:
			t.h[i] = heights[i]
			t._raised += 1
		if layers[i] != 0:
			t.layer[i] = clampi(int(layers[i]), 0, LAYERS.size() - 1)
			t._painted += int(t.layer[i] != 0)
	return t
