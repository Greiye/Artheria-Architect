## One merged mesh per chunk, with one material for the whole building: vertex colour
## carries the material or paint, the uv its atlas tile (see MeshData). Faces between
## blocks are left out and the rest joined into rectangles, walls into long boxes, and
## pieces are baked in, so a tavern of 14,000 blocks and walls is six draw calls.
class_name MeshBuilder


## Colours in use while a chunk is built.
class Palette:
	var colors: Array[Color] = []
	var uvs: Array[Vector2] = []
	var glass: Array[bool] = []  ## see-through: these go to MeshData.glass
	var _index := {}

	func _init() -> void:
		for mat in Catalog.MATERIAL_ORDER:  # unpainted: by material index
			_add(mat, null)

	func _add(mat: String, css: Variant) -> int:
		var look := BuilderCatalog.look(mat, css)
		colors.append(look[0])
		uvs.append(look[1])
		glass.append(mat == "glass")
		return colors.size() - 1

	func paint(css: String, mat: int) -> int:
		var key := css + str(mat)
		if not _index.has(key):
			_index[key] = _add(Catalog.MATERIAL_ORDER[mat], css)
		return _index[key]


## leaves: draw door leaves; without them only the frames.
static func build_chunk(world: BuildWorld, chunk: int, hide_above := INF, trims := false, leaves := true) -> MeshData:
	const C := Catalog.CELL
	var m := MeshData.new()
	var pal := Palette.new()
	var cells := world.cells
	var mats := world.mats
	# Glass hides nothing behind it, and is itself hidden only by what touches it.
	var pane: int = BuildWorld.mat_index["glass"]
	var panes := world.mat_count[pane] > 0
	if panes:
		m.glass = MeshData.new()
	var top := 511 if hide_above == INF else ceili(hide_above / C - 1e-6) + 128  # first hidden level
	var px := PackedInt64Array()
	var nx := PackedInt64Array()
	var py := PackedInt64Array()
	var ny := PackedInt64Array()
	var pz := PackedInt64Array()
	var nz := PackedInt64Array()
	var runs := PackedInt64Array()
	var stairs := []  # their steps go last: drawn, but not solid
	for k: int in world.chunks.get(chunk, {}):
		if k >= NodeKey.PIECE:
			var p := world.pieces[k - NodeKey.PIECE]
			if p.pos.y - p.size.y / 2 >= hide_above:
				continue
			var tint := pal.paint(p.paint, mats[k]) if p.paint is String else mats[k]
			if Catalog.pieces[p.def_id].kind == "stairs":
				stairs.append([p, tint])
			else:
				_add_piece(m.glass if pal.glass[tint] else m, p, pal.colors[tint], pal.uvs[tint], world.joined.get(k - NodeKey.PIECE, 0), leaves)
			continue
		if k < 0:
			var b := (-k - 1) >> 1
			if b & 511 >= top:
				continue
			var paint: Variant = world.walls[k].paint0
			var tint := pal.paint(paint, mats[k]) if paint is String else mats[k]
			if k & 1:  # along x: u = x, v = y, on line z
				runs.append((tint << 13 | b >> 9 & 2047) << 24 | (b & 511) << 12 | b >> 20)
			else:
				runs.append((tint << 13 | 4096 | b >> 20) << 24 | (b & 511) << 12 | b >> 9 & 2047)
			continue
		var y := k & 511
		if y >= top:
			continue
		var paint: Variant = cells[k].paint
		var tint := (pal.paint(paint, mats[k]) if paint is String else mats[k]) << 36
		# Per axis: the plane, then the other two axes as v and u.
		var x := k >> 20
		var z := k >> 9 & 2047
		var behind := panes and mats[k] != pane  # shows through a glass neighbour
		if not cells.has(k + NodeKey.DX) or (behind and mats[k + NodeKey.DX] == pane):
			px.append(tint | (x + 1) << 24 | z << 12 | y)
		if not cells.has(k - NodeKey.DX) or (behind and mats[k - NodeKey.DX] == pane):
			nx.append(tint | x << 24 | z << 12 | y)
		if y + 1 >= top or not cells.has(k + 1) or (behind and mats[k + 1] == pane):
			py.append(tint | (y + 1) << 24 | x << 12 | z)
		if not cells.has(k - 1) or (behind and mats[k - 1] == pane):
			ny.append(tint | y << 24 | x << 12 | z)
		if not cells.has(k + NodeKey.DZ) or (behind and mats[k + NodeKey.DZ] == pane):
			pz.append(tint | (z + 1) << 24 | y << 12 | x)
		if not cells.has(k - NodeKey.DZ) or (behind and mats[k - NodeKey.DZ] == pane):
			nz.append(tint | z << 24 | y << 12 | x)

	var h := world.thin / 2
	var r := GridMerge.rects(runs)
	for i in range(0, r.size(), 3):
		var s := r[i]
		var tint := s >> 37
		var line := ((s >> 24 & 4095) - 1024) * C
		var u := ((s & 4095) - 1024) * C
		var low := ((s >> 12 & 4095) - 128) * C
		var box: AABB
		if s >> 36 & 1:
			box = AABB(Vector3(line - h, low, u), Vector3(2 * h, r[i + 2] * C, r[i + 1] * C))
		else:
			box = AABB(Vector3(u, low, line - h), Vector3(r[i + 1] * C, r[i + 2] * C, 2 * h))
		(m.glass if pal.glass[tint] else m).box(box, pal.colors[tint], pal.uvs[tint])

	# Corners run counter-clockwise seen from outside, like MeshData.face wants them.
	for f in 6:
		var sign_ := 1 if f % 2 == 0 else -1
		r = GridMerge.rects([px, nx, py, ny, pz, nz][f])
		for i in range(0, r.size(), 3):
			var s := r[i]
			var plane := s >> 24 & 4095
			var v := s >> 12 & 4095
			var u := s & 4095
			var o: Vector3
			var du: Vector3
			var dv: Vector3
			match f >> 1:
				0:
					o = Vector3(plane - 1024, u - 128, v - 1024)
					du = Vector3(0, r[i + 1] * C, 0)
					dv = Vector3(0, 0, r[i + 2] * C)
				1:
					o = Vector3(v - 1024, plane - 128, u - 1024)
					du = Vector3(0, 0, r[i + 1] * C)
					dv = Vector3(r[i + 2] * C, 0, 0)
				_:
					o = Vector3(u - 1024, v - 128, plane - 1024)
					du = Vector3(r[i + 1] * C, 0, 0)
					dv = Vector3(0, r[i + 2] * C, 0)
			o *= C
			var normal := Vector3.ZERO
			normal[f >> 1] = sign_
			var tint := s >> 36
			var into := m.glass if pal.glass[tint] else m
			if sign_ > 0:  # u x v points along the axis
				into.face([o, o + du, o + du + dv, o + dv], normal, pal.colors[tint], pal.uvs[tint])
			else:
				into.face([o, o + dv, o + du + dv, o + du], normal, pal.colors[tint], pal.uvs[tint])
	if trims:
		Trims.add(m, world, chunk, hide_above)
	if not stairs.is_empty():
		m.solid_end = m.indices.size()
		m.ramps = MeshData.new()
		for s: Array in stairs:
			_add_stairs(m, s[0], pal.colors[s[1]], pal.uvs[s[1]])
	return m


## Decor with neither a model nor working parts, as plain boxes.
static func build_plain_decor(world: BuildWorld, hide_above := INF) -> MeshData:
	var m := MeshData.new()
	for d: Variant in world.decor:
		var def := DecorShape.def_of(d)
		if (def != null and def.model != "") or MachineCatalog.def_of(d) != null:
			continue
		var box := DecorShape.bounds(d)
		if DecorShape.has_bounds(box) and box.position.y < hide_above:
			var css := def.color if def != null else "#8a6a4a"
			var tile := BuilderCatalog.tile_for_color(css)
			m.box(box, BuilderCatalog.color(css, Color.WHITE), Vector2(tile, BuilderCatalog.TILE_LUM[tile]))
	return m


# ---------- pieces ----------
const JAMB := 0.1  ## width of a door's or window's frame
const PRISM := [[0, 1, 2], [3, 5, 4], [0, 3, 4, 1], [1, 4, 5, 2], [2, 5, 3, 0]]
const HIP := [[0, 1, 2, 3], [0, 4, 1], [0, 3, 4], [1, 4, 2], [3, 2, 4]]
# The end faces start at the bottom of the V: from there every corner is in sight.
const CHANNEL := [[1, 2, 3, 4, 0], [6, 5, 9, 8, 7], [0, 1, 6, 5], [1, 2, 7, 6], [2, 3, 8, 7], [3, 4, 9, 8],
	[4, 0, 5, 9]]


static func _add_piece(m: MeshData, p: BuildWorld.PieceNode, color: Color, uv: Vector2, open := 0, leaves := true) -> void:
	var size := p.size
	var h := size / 2
	var solid := func(corners: Array, faces: Array, interior: Vector3) -> void:
		m.polyhedron(p.at * PackedVector3Array(corners), faces, p.at * interior, color, uv)
	match Catalog.pieces[p.def_id].shape:
		"gable":  # triangle across x, extruded along z
			solid.call([Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(0, h.y, -h.z),
					Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(0, h.y, h.z)],
					PRISM, Vector3(0, -h.y / 3, 0))
		"ridge":  # triangle across z, extruded along x
			solid.call([Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, 0),
					Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, 0)],
					PRISM, Vector3(0, -h.y / 3, 0))
		"hip":  # square base, apex over the inner corner
			solid.call([Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z),
					Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, -h.z)], HIP, -h / 2)
		"valley":  # V channel along x
			var low := h.y - (size.y - 0.2)
			var corners := []
			for x: float in [-h.x, h.x]:
				corners.append_array([Vector3(x, h.y, -h.z), Vector3(x, low, 0), Vector3(x, h.y, h.z),
						Vector3(x, -h.y, h.z), Vector3(x, -h.y, -h.z)])
			solid.call(corners, CHANNEL, Vector3(0, -h.y + 0.05, 0))
		"door", "doorOpen", "window":
			for b in frame_boxes(p.def_id, open, leaves):
				m.hexahedron(b, p.at, color, uv)
		"spire", "dormer":
			Rooftops.draw(m, p, color, uv)
		"grate", "buttress", "chimney":
			for b in PieceShape.built(p.def_id, size):
				m.hexahedron(b, p.at, color, uv)
		"ladder":
			for b in Ladders.ladder_boxes(size):
				m.hexahedron(b, p.at, color, uv)
		"compound":
			for part in Catalog.pieces[p.def_id].parts:
				var half: Vector3 = part[1] / 2
				m.hexahedron(AABB(-half, 2 * half), p.at * Transform3D(Basis(Vector3.BACK, RuinPieces.turn_of(part)), part[0]),
						color.darkened(0.85) if RuinPieces.in_shadow(part) else color, uv)
		_:
			m.hexahedron(AABB(-h, size), p.at, color, uv)


static func _add_stairs(m: MeshData, p: BuildWorld.PieceNode, color: Color, uv: Vector2) -> void:
	var def := Catalog.pieces[p.def_id]
	m.ramps.hexahedron(AABB(-p.size / 2, p.size), p.at, color, uv)
	var level := p.at * Transform3D(Basis(Vector3.RIGHT, -def.pitch), Vector3.ZERO)
	for step in Ladders.stair_steps(p.size, def.pitch):
		m.hexahedron(step, level, color, uv)


## Jambs and lintel, then a sill and glazing bars or a door leaf and its handle.
## `open`: sides of a window that run on into the next one, see FrameFitter; those get
## half a glazing bar.
static func frame_boxes(def_id: String, open := 0, leaves := true) -> Array[AABB]:
	const J := JAMB
	const BAR := 0.03  # half a glazing bar
	var size := Catalog.pieces[def_id].size
	var h := size / 2
	if Catalog.pieces[def_id].shape == "window":
		var bars: Array[AABB] = [
			AABB(Vector3(-BAR, -h.y, -BAR), Vector3(2 * BAR, size.y, 2 * BAR)),
			AABB(Vector3(-h.x, -BAR, -BAR), Vector3(size.x, 2 * BAR, 2 * BAR)),
		]
		for side: Array in [[FrameFitter.LEFT, 0, -1], [FrameFitter.RIGHT, 0, 1], [FrameFitter.DOWN, 1, -1],
				[FrameFitter.UP, 1, 1]]:
			var joined: bool = open & side[0] != 0
			var axis: int = side[1]
			var wide := BAR if joined else J
			var at := -h
			var box := size
			if joined:
				at.z = -BAR
				box.z = 2 * BAR
			box[axis] = wide
			if side[2] > 0:
				at[axis] = h[axis] - wide
			bars.append(AABB(at, box))
		return bars
	var boxes: Array[AABB] = [
		AABB(-h, Vector3(J, size.y, size.z)),
		AABB(Vector3(h.x - J, -h.y, -h.z), Vector3(J, size.y, size.z)),
		AABB(Vector3(-h.x, h.y - J, -h.z), Vector3(size.x, J, size.z)),
	]
	if not leaves:
		return boxes
	if Catalog.pieces[def_id].shape == "doorOpen":
		boxes.append_array(PieceShape.open_leaves(size))
	else:
		boxes.append(AABB(Vector3(-h.x + J, -h.y, -0.03), Vector3(size.x - 2 * J, size.y - J, 0.06)))
		boxes.append(AABB(Vector3(h.x - J - 0.16, -0.05, 0.03), Vector3(0.08, 0.08, 0.06)))
	return boxes


## The leaves of a door as they hang shut, each measured from its hinge: the leaf, then
## its handles. The first is hinged on the left; up to 1 m wide there is only that one.
static func leaf_boxes(size: Vector3) -> Array:
	var two := size.x > 1
	var wide := (size.x - 2 * JAMB) / (2 if two else 1)
	var leaves := []
	for hand: int in ([1, -1] if two else [1]):
		var from := func(x: float, w: float) -> float: return x if hand > 0 else -x - w
		var boxes: Array[AABB] = [AABB(Vector3(from.call(0, wide), -size.y / 2, -0.03), Vector3(wide, size.y - JAMB, 0.06))]
		for z: float in [-0.09, 0.03]:
			boxes.append(AABB(Vector3(from.call(wide - 0.16, 0.08), -0.05, z), Vector3(0.08, 0.08, 0.06)))
		leaves.append(boxes)
	return leaves
