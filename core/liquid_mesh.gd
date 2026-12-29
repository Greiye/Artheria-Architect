class_name LiquidMesh
extends RefCounted
## Turns one chunk of liquid cells into merged quads, one surface per skin.
## Faces between liquid cells and against solid blocks are left out. Vertex
## colour red is the depth below that point (0 to 1), which the shader darkens.

const MAX_DEPTH := 8
const _FULL := 0
const _OPEN := 1
const _LIP := 2 # the sliver above a neighbour whose surface is open

class Surface:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	## Largest open rectangle, for placing a light: centre and area.
	var glow_at := Vector3.ZERO
	var glow_area := 0.0

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, da: float, dc: float) -> void:
		# a, b, c, d run clockwise seen from outside, Godot's front face.
		var i := verts.size()
		verts.append_array([a, b, c, d])
		normals.append_array([n, n, n, n])
		var ca := Color(da, 0, 0)
		var cc := Color(dc, 0, 0)
		colors.append_array([ca, ca, cc, cc])
		indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

	func arrays() -> Array:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = verts
		out[Mesh.ARRAY_NORMAL] = normals
		out[Mesh.ARRAY_COLOR] = colors
		out[Mesh.ARRAY_INDEX] = indices
		return out


## skin index -> Surface. `passes` is the Callable described in Liquids.
static func build(liquids: Liquids, chunk: Vector2i, passes: Callable) -> Dictionary[int, Surface]:
	var faces: Array[Dictionary] = [{}, {}, {}, {}, {}, {}] # per direction: key -> tag
	var cells := liquids.cells
	var up := Liquids.STEP_Y
	for k: int in liquids.chunk_keys(chunk):
		var skin := cells[k]
		var above: int = cells.get(k + up, Liquids.NONE)
		var open: bool = above == Liquids.NONE and passes.call(k, Liquids.UP)
		if open:
			var depth := 1
			while depth < MAX_DEPTH and cells.has(k - depth * up):
				depth += 1
			faces[Liquids.UP][k] = skin << 8 | depth
		elif above != Liquids.NONE and skin > above:
			faces[Liquids.UP][k] = skin << 8 # two skins meet: only one side draws
		if not cells.has(k - up):
			if passes.call(k, Liquids.DOWN):
				faces[Liquids.DOWN][k] = skin << 8
		elif skin > cells[k - up]:
			faces[Liquids.DOWN][k] = skin << 8
		for dir in 4:
			var n := k + Liquids.STEPS[dir]
			var beside: int = cells.get(n, Liquids.NONE)
			var part := _OPEN if open else _FULL
			if beside == Liquids.NONE:
				if not passes.call(k, dir):
					continue
			elif skin <= beside:
				if open or cells.has(n + up) or not passes.call(n, Liquids.UP):
					continue
				part = _LIP
			faces[dir][k] = skin << 8 | part
	var out: Dictionary[int, Surface] = {}
	for dir in 6:
		if not faces[dir].is_empty():
			_merge(faces[dir], dir, out)
	return out


static func _merge(faces: Dictionary, dir: int, out: Dictionary[int, Surface]) -> void:
	var du := Liquids.STEP_X if dir == 2 or dir == 3 else Liquids.STEP_Z
	var dv := Liquids.STEP_X if dir >= Liquids.UP else Liquids.STEP_Y
	var keys := faces.keys()
	keys.sort()
	for k: int in keys:
		if not faces.has(k):
			continue
		var tag: int = faces[k]
		var nu := 1
		while faces.get(k + nu * du, -1) == tag:
			nu += 1
		var nv := 1
		# A lip or an open edge is a strip at one height; stacking would lie.
		while (dir >= Liquids.UP or tag & 255 == _FULL) and _row(faces, k + nv * dv, du, nu, tag):
			nv += 1
		for v in nv:
			for u in nu:
				faces.erase(k + v * dv + u * du)
		var skin := tag >> 8
		if not out.has(skin):
			out[skin] = Surface.new()
		_emit(out[skin], Liquids.cell_of(k), dir, nu, nv, tag & 255)


static func _row(faces: Dictionary, k: int, du: int, nu: int, tag: int) -> bool:
	for u in nu:
		if faces.get(k + u * du, -1) != tag:
			return false
	return true


static func _emit(s: Surface, at: Vector3i, dir: int, nu: int, nv: int, info: int) -> void:
	const C := Liquids.CELL
	var p := Vector3(at) * C
	if dir >= Liquids.UP:
		var u := Vector3(0, 0, nu * C)
		var v := Vector3(nv * C, 0, 0)
		if dir == Liquids.DOWN:
			s.quad(p, p + u, p + u + v, p + v, Vector3.DOWN, 1.0, 1.0)
			return
		p.y += Liquids.SURFACE if info > 0 else C
		var d := float(info) / MAX_DEPTH
		s.quad(p, p + v, p + u + v, p + u, Vector3.UP, d, d)
		if info > 0 and nu * nv * C * C > s.glow_area:
			s.glow_area = nu * nv * C * C
			s.glow_at = p + (u + v) * 0.5
		return
	var bottom := p.y + (Liquids.SURFACE if info == _LIP else 0.0)
	var top := p.y + (Liquids.SURFACE if info == _OPEN else nv * C)
	var a: Vector3
	var b: Vector3
	match dir: # a to b runs left to right seen from outside
		0: a = Vector3(p.x + C, 0, p.z + nu * C); b = Vector3(p.x + C, 0, p.z)
		1: a = Vector3(p.x, 0, p.z); b = Vector3(p.x, 0, p.z + nu * C)
		2: a = Vector3(p.x, 0, p.z + C); b = Vector3(p.x + nu * C, 0, p.z + C)
		_: a = Vector3(p.x + nu * C, 0, p.z); b = Vector3(p.x, 0, p.z)
	var lo := Vector3(0, bottom, 0)
	var hi := Vector3(0, top, 0)
	var n := Vector3(Liquids.STEPS[dir] / Liquids.STEP_X if dir < 2 else 0, 0,
		0 if dir < 2 else (1 if dir == 2 else -1))
	s.quad(a + hi, b + hi, b + lo, a + lo, n, 0.25, 0.75)
