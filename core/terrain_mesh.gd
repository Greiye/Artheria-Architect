## Ground mesh, one tile per 16 m. Triangles wind clockwise seen from above, which
## is Godot's front side. A tile that is level and one colour is two triangles, so
## untouched ground costs next to nothing.
class_name TerrainMesh

const TILE_QUADS := 32

static var _colors: Array = Terrain.LAYERS.map(func(l: Dictionary) -> Color: return Color.html(l.color))


static func tiles_per_side(t: Terrain) -> int:
	return ceili((t.n - 1) / float(TILE_QUADS))


## Whether build_tile found the tile level and one colour.
static func is_level(tile: MeshData) -> bool:
	return tile.vertices.size() == 4


static func build_tile(t: Terrain, ti: int, tj: int) -> MeshData:
	var i0 := ti * TILE_QUADS
	var j0 := tj * TILE_QUADS
	var i1 := mini(t.n - 1, i0 + TILE_QUADS)
	var j1 := mini(t.n - 1, j0 + TILE_QUADS)
	var n := t.n
	var m := MeshData.new()
	var row_h := t.h.slice(j0 * n + i0, j0 * n + i1 + 1)
	var row_l := t.layer.slice(j0 * n + i0, j0 * n + i1 + 1)
	var plain := row_h.count(row_h[0]) == row_h.size() and row_l.count(row_l[0]) == row_l.size()
	for j in range(j0 + 1, j1 + 1):
		if not plain:
			break
		plain = t.h.slice(j * n + i0, j * n + i1 + 1) == row_h and t.layer.slice(j * n + i0, j * n + i1 + 1) == row_l

	if plain:
		var color: Color = _colors[row_l[0]]
		var y := row_h[0]
		for v: Vector2i in [Vector2i(i0, j0), Vector2i(i1, j0), Vector2i(i0, j1), Vector2i(i1, j1)]:
			m.vertices.append(Vector3(t.ox + v.x * t.res, y, t.oz + v.y * t.res))
			m.normals.append(Vector3.UP)
			m.colors.append(color)
		m.indices = [0, 1, 2, 1, 3, 2]
		return m

	var h := t.h
	var layer := t.layer
	var ni := i1 - i0 + 1
	var ny := 2 * t.res
	var count := ni * (j1 - j0 + 1)
	m.vertices.resize(count)
	m.normals.resize(count)
	m.colors.resize(count)
	m.indices.resize((ni - 1) * (j1 - j0) * 6)
	var v := 0
	var k := 0
	for j in range(j0, j1 + 1):
		var z := t.oz + j * t.res
		var up := n if j < n - 1 else 0
		var down := n if j > 0 else 0
		for i in range(i0, i1 + 1):
			var id := j * n + i
			m.vertices[v] = Vector3(t.ox + i * t.res, h[id], z)
			m.normals[v] = Vector3(h[id - 1 if i > 0 else id] - h[id + 1 if i < n - 1 else id], ny,
					h[id - down] - h[id + up]).normalized()
			m.colors[v] = _colors[layer[id]]
			if i < i1 and j < j1:
				m.indices[k] = v
				m.indices[k + 1] = v + 1
				m.indices[k + 2] = v + ni
				m.indices[k + 3] = v + 1
				m.indices[k + 4] = v + ni + 1
				m.indices[k + 5] = v + ni
				k += 6
			v += 1
	return m
