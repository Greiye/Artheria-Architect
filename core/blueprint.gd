## Part of a world, moved to the origin, to stamp elsewhere in quarter turns. The
## file is the web version's "building-blueprint" v1 with two fields its reader
## ignores: "ground" is the cell level the ground was at (0: nothing is below it),
## "dug" is [x, z, depth] per lowered ground vertex, so cellars come along.
##
## QuarterTurn works out the turns. The web version gets two things wrong at 90 and
## 270 degrees: which walls swap their paints, and which way pieces and decor turn.
class_name Blueprint

const FORMAT := "building-blueprint"
const VERSION := 1

## Why a file could not be read; "" when it could.
var error := ""
var name := "Blueprint"
## The copied part, lowest corner at the origin.
var world := BuildWorld.new()
var size := Vector2i.ONE  ## footprint in cells, x and z
var ground := 0
## (x, z, depth) per dug vertex, x and z in cells.
var dug: Array[Vector3] = []


## A blueprint after quarter turns, ready to stamp or draw.
class Turned:
	var world := BuildWorld.new()
	var ground: int
	var dug: Array[Vector3] = []
	var footprint: Rect2i  ## in cells


## Copy the given nodes with the furniture, markers and smooth roofs that belong to
## them. Null when there is nothing to copy.
static func make(from: BuildWorld, keys: Array, p_name: String) -> Blueprint:
	const C := Catalog.CELL
	var nodes := keys.filter(from.has)
	if nodes.is_empty():
		return null
	var box := from.box_of(nodes[0])
	var lo := Vector3i(1 << 20, 1 << 20, 1 << 20)
	var hi := -lo
	for k: int in nodes:
		box = box.merge(from.box_of(k))
		if k < 0:
			var w := NodeKey.wall_of(k)
			var a := Vector3i(w.x, w.y, w.z)
			lo = lo.min(a)
			hi = hi.max(a + (Vector3i(1, 0, 0) if w.w == 0 else Vector3i(0, 0, 1)))
		elif NodeKey.is_cell(k):
			var c := NodeKey.cell_of(k)
			lo = lo.min(c)
			hi = hi.max(c + Vector3i(1, 0, 1))
	if hi.x < lo.x:  # pieces only
		const E := Vector3(1e-4, 1e-4, 1e-4)
		lo = Vector3i((box.position / C + E).floor())
		hi = Vector3i((box.end / C - E).ceil())
	hi = hi.max(lo + Vector3i(1, 0, 1))

	var b := Blueprint.new()
	b.name = p_name
	b.size = Vector2i(hi.x - lo.x, hi.z - lo.z)
	# Where the ground was: only matters when part of it is below ground.
	var level := roundi(from.terrain.range_over_cells(lo.x, lo.z, hi.x, hi.z).y / C)
	b.ground = maxi(0, level - lo.y)
	if b.ground > 0 and not from.terrain.is_level():
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.z, hi.z + 1):
				var depth := level * C - from.terrain.height_at(x * C, z * C)
				if depth > C:
					b.dug.append(Vector3(x - lo.x, z - lo.z, depth))

	var by := Vector3(-lo) * C
	for k: int in nodes:
		if NodeKey.is_piece(k):
			b.world.raw_set(NodeKey.piece(b.world.next_piece_id), from.node_of(k).moved(by))
		else:
			b.world.raw_set(QuarterTurn.key(k, 0, -lo), from.node_of(k))
	var mine := func(at: Variant, pad: float) -> bool:
		return at is Dictionary and JsonText.is_num(at.get("x")) and JsonText.is_num(at.get("y")) \
				and JsonText.is_num(at.get("z")) and box.grow(pad).has_point(JsonText.vec(at))
	b.world.decor = move_decor(from.decor.filter(func(d: Variant) -> bool:
		if RotationParts.is_part(DecorShape.type_of(d)):  # a windmill hangs outside the wall it is on
			return box.grow(0.05).intersects(RotationParts.hold_box(d))
		return d is Dictionary and mine.call(d.get("pos"), 0.3)), 0, -lo)
	for k in from.liquids.cells:
		var c := NodeKey.cell_of(k)
		if c.x >= lo.x and c.x < hi.x and c.z >= lo.z and c.z < hi.z and c.y >= lo.y and c.y <= hi.y:
			b.world.liquids.edit([QuarterTurn.key(k, 0, -lo)], from.liquids.cells[k], {})
	b.world.add_links(from.links)  # only those with both ends inside
	for s: Structure in from.structures:
		if b.world.decor_index(s.mover) >= 0:
			b.world.structures.append(s.moved(0, -lo, {}, b.world.next_piece_id))
			b.world.next_piece_id += s.pieces().size()
	# Surfaces take their age from the air cell in front, so one cell further out.
	var near := box.grow(C / 2)
	for c in from.weathering.levels:
		if near.has_point((Vector3(NodeKey.cell_of(c)) + Vector3.ONE / 2) * C):
			b.world.weathering.levels[QuarterTurn.key(c, 0, -lo)] = from.weathering.levels[c]
	b.world.markers = move_markers(from.markers.filter(func(m: Variant) -> bool: return mine.call(m, 0.5)), 0, -lo)
	b.world.room_settings = RoomSettings.move(RoomSettings.within(from.room_settings, lo, hi), 0, -lo)
	b.world.roofs = from.roof_defs().filter(func(r: RoofDef) -> bool:
		return box.grow(0.1).has_point(Vector3((r.x0 + r.x1) / 2, r.y, (r.z0 + r.z1) / 2))
	).map(func(r: RoofDef) -> Dictionary: return r.turned(0, by).to_json())
	return b


func turn(r: int) -> Turned:
	var t := Turned.new()
	var w := t.world
	for k in world.cells:
		w.raw_set(QuarterTurn.key(k, r), world.cells[k])
	for k in world.walls:
		var at := NodeKey.wall_of(k)
		var to := QuarterTurn.wall(at.x, at.z, at.w, r)
		var n := world.walls[k]
		if to.w == 1 and (n.paint0 or n.paint1):
			n = BuildWorld.WallNode.new(n.mat, n.paint1, n.paint0)
		w.raw_set(NodeKey.wall(to.x, at.y, to.y, to.z), n)
	for p: BuildWorld.PieceNode in world.pieces.values():
		var at := QuarterTurn.point(p.pos.x, p.pos.z, r)
		w.raw_set(NodeKey.piece(w.next_piece_id), BuildWorld.PieceNode.new(p.def_id, p.mat,
				Vector3(at.x, p.pos.y, at.y), QuarterTurn.yaw(p.yaw, r), p.pitch_steps, p.roll_steps, p.size, p.paint))
	w.decor = move_decor(world.decor, r, Vector3i.ZERO)
	w.add_links(world.links)
	for s: Structure in world.structures:
		w.structures.append(s.moved(r, Vector3i.ZERO, {}, w.next_piece_id))
		w.next_piece_id += s.pieces().size()
	for k in world.liquids.cells:
		w.liquids.edit([QuarterTurn.key(k, r)], world.liquids.cells[k], {})
	for k in world.weathering.levels:
		w.weathering.levels[QuarterTurn.key(k, r)] = world.weathering.levels[k]
	w.markers = move_markers(world.markers, r, Vector3i.ZERO)
	w.room_settings = RoomSettings.move(world.room_settings, r, Vector3i.ZERO)
	w.roofs = world.roof_defs().map(func(f: RoofDef) -> Dictionary: return f.turned(r).to_json())
	t.ground = ground
	for v in dug:
		var p := QuarterTurn.point(v.x, v.y, r)
		t.dug.append(Vector3(p.x, p.y, v.z))
	t.footprint = Rect2i(Vector2i.ZERO, Vector2i(QuarterTurn.point(size.x, size.y, r))).abs()
	return t


## Decor entries turned, then shifted in cells. With a first id they are renumbered,
## ids collects old to new, and decor standing on decor follows its host.
static func move_decor(decor: Array, r: int, by: Vector3i, first_id := 0, ids := {}) -> Array:
	const C := Catalog.CELL
	var rows := decor.filter(func(d: Variant) -> bool: return d is Dictionary).duplicate(true)
	if first_id > 0:
		for i in rows.size():
			ids[DecorShape.id_of(rows[i])] = first_id + i
			rows[i]["id"] = first_id + i
	for d: Dictionary in rows:
		if d.get("pos") is Dictionary:
			_move_point(d.pos, r, by)
		if posmod(r, 4) != 0:
			d["yaw"] = QuarterTurn.yaw(JsonText.num(d.get("yaw")), r)
			if d.has("r"):
				d["r"] = posmod(int(JsonText.num(d.r)) - r, 4)
		var b: Variant = d.get("bounds")
		if b is Dictionary and JsonText.is_num(b.get("minx")) and JsonText.is_num(b.get("maxx")) \
				and JsonText.is_num(b.get("minz")) and JsonText.is_num(b.get("maxz")):
			var p := QuarterTurn.point(b.minx, b.minz, r)
			var q := QuarterTurn.point(b.maxx, b.maxz, r)
			b["minx"] = JsonText.r4(minf(p.x, q.x) + by.x * C)
			b["maxx"] = JsonText.r4(maxf(p.x, q.x) + by.x * C)
			b["minz"] = JsonText.r4(minf(p.y, q.y) + by.z * C)
			b["maxz"] = JsonText.r4(maxf(p.y, q.y) + by.z * C)
			b["top"] = JsonText.num(b.get("top")) + by.y * C
		if d.get("occ") is Array:
			_move_keys(d.occ, r, by)
		if d.get("host") is Dictionary:
			if d.host.get("cells") is Array:
				_move_keys(d.host.cells, r, by)
			if ids.has(d.host.get("decor")):
				d.host["decor"] = ids[d.host.decor]
	return rows


static func _move_point(p: Dictionary, r: int, by: Vector3i) -> void:
	const C := Catalog.CELL
	var to := QuarterTurn.point(JsonText.num(p.get("x")), JsonText.num(p.get("z")), r)
	p["x"] = JsonText.r4(to.x + by.x * C)
	p["y"] = JsonText.num(p.get("y")) + by.y * C
	p["z"] = JsonText.r4(to.y + by.z * C)


## Grid keys are numbers; piece keys ("p12") are strings and stay as they are.
static func _move_keys(keys: Array, r: int, by: Vector3i) -> void:
	for i in keys.size():
		if JsonText.is_num(keys[i]):
			keys[i] = QuarterTurn.key(int(keys[i]), r, by)


static func move_markers(markers: Array, r: int, by: Vector3i) -> Array:
	const SIDES: Array[String] = ["e", "s", "w", "n"]  # as quarter turns take them: +x, +z, -x, -z
	var rows := markers.filter(func(m: Variant) -> bool: return m is Dictionary).duplicate(true)
	for m: Dictionary in rows:
		_move_point(m, r, by)
		if posmod(r, 4) == 0:
			continue
		var side := SIDES.find(JsonText.text(m.get("side")))
		if side >= 0:
			m["side"] = SIDES[posmod(side + r, 4)]
		if JsonText.is_num(m.get("yaw")):
			m["yaw"] = QuarterTurn.yaw(m.yaw, r)
	return rows


# ---------- file ----------
func to_json() -> Dictionary:
	var save := world.serialize(false)
	var o := {"format": FORMAT, "version": VERSION, "name": name, "size": [size.x, size.y]}
	for field: String in ["links", "roomSettings", "weather", "liquids", "structures"]:
		if save.has(field):
			o[field] = save[field]
	for field: String in ["cells", "walls", "pieces", "decor", "roofs", "markers", "mats"]:
		o[field] = save.get(field, [])
	if ground > 0:
		o["ground"] = ground
	if not dug.is_empty():
		o["dug"] = dug.map(func(v: Vector3) -> Array: return [int(v.x), int(v.y), snappedf(v.z, 0.001)])
	return o


func to_text() -> String:
	return JsonText.stringify(to_json())


## Read a blueprint file. Check error on the result.
static func parse(text: String) -> Blueprint:
	var b := Blueprint.new()
	b.error = b._read(JsonText.parse(text))
	return b


func _read(o: Variant) -> String:
	const DAMAGED := "This blueprint file is damaged"
	if not o is Dictionary:
		return DAMAGED
	if JsonText.text(o.get("format")) != FORMAT:
		return "Not a blueprint file"
	if JsonText.num(o.get("version")) > VERSION:
		return "This blueprint is from a newer version"
	if world.load_save(o) != "":
		return DAMAGED
	if world.mats.is_empty():
		return "This blueprint is empty"
	if not BuildWorld._is_row(o.get("size"), 0, 2):
		return DAMAGED
	name = JsonText.text(o.get("name"), "Blueprint")
	size = Vector2i(o.size[0], o.size[1]).max(Vector2i.ONE)
	ground = int(JsonText.num(o.get("ground")))
	for v: Variant in JsonText.list(o.get("dug")):
		if not BuildWorld._is_row(v, 0, 3):
			return DAMAGED
		dug.append(Vector3(v[0], v[1], v[2]))
	return ""
