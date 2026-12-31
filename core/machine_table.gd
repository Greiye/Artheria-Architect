## The "machines" of an exported building: its machine parts and links, with what the
## sims would otherwise ask of the blocks around them already worked out, so a game can
## run them without a support graph. machines/baked_site.gd reads it back.
##
## {version, parts, links}. A part is its decor entry (type, id, pos, yaw, bounds and
## settings) without what only the editor needs, plus reach, swing and floor, see
## MachineSite and BakedSite. Coordinates are those of the file's world.
class_name MachineTable

const EDITOR_ONLY: Array[String] = ["r", "occ", "host"]


## Empty when the building has no machines.
static func bake(world: BuildWorld) -> Dictionary:
	var parts := []
	var known := {}
	for d: Variant in world.decor:
		if MachineCatalog.def_of(d) == null:
			continue
		var part: Dictionary = d.duplicate(true)
		for key in EDITOR_ONLY:
			part.erase(key)
		known[DecorShape.id_of(d)] = part
		parts.append(part)
		var box := DecorShape.bounds(d)
		match part.type:
			"trap_darts", "trap_flame", "logic_tripwire":
				var zone := Traps.zone(world, d)
				part["reach"] = JsonText.r4(Traps.length_of(d, zone))
			"trap_spikes", "logic_hidden_plate":
				part["floor"] = _floor_color(world, MachineCatalog.behind(d))
			"trap_trapdoor":
				part["floor"] = _floor_color(world, box)
			Steam.BOILER:
				if Steam.over_lava(world, d):
					part["hot"] = true
	if parts.is_empty():
		return {}
	var turning := RotationSim.new(world.decor, world.links, null, world)
	for part in turning.ids.size():
		if NaturalPower.is_natural(turning.shapes[part].kind):
			known[turning.ids[part]]["drive"] = turning.drive_of(turning.ids[part])
	for t in MechTraps.new(turning, world).traps:
		known[t.id]["reach"] = JsonText.r4(t.reach)
		if t.shape.kind == RotationParts.Kind.BLADE:
			known[t.id]["swing"] = JsonText.r4(t.swing)
	for mover in Movers.new(turning, world.decor, world.links, world).movers:
		if mover.shape.kind in [RotationParts.Kind.LIFT, RotationParts.Kind.HANGING_WEIGHT]:
			known[mover.id]["reach"] = JsonText.r4(mover.reach)
		if mover.load != null:
			known[mover.id]["carry"] = mover.load.to_rows()
	for p in Clockwork.new(turning, world.decor, null, world).pieces:
		if p.kind == RotationParts.Kind.WEIGHT:
			known[p.id]["reach"] = JsonText.r4(p.reach)
	var links := []
	for l: MachineSite.LogicLink in world.links:
		if known.has(l.from) and known.has(l.to):  # not to a torch: games light those themselves
			links.append([l.from, l.to] if l.port == "" else [l.from, l.to, l.port])
	return {"version": BakedSite.VERSION, "parts": parts, "links": links}


## Material and paint (or null) of what a flat part lies on or in: the block under,
## behind, above or beside it, else a thin wall or a piece. Empty on bare ground.
static func surface_at(world: BuildWorld, around: AABB) -> Array:
	var y := floori(around.end.y * 2 - 0.1)
	var c := around.get_center()
	for at: Vector2 in [Vector2(c.x, c.z), Vector2(around.position.x - 0.25, c.z), Vector2(around.end.x + 0.25, c.z),
			Vector2(c.x, around.position.z - 0.25), Vector2(c.x, around.end.z + 0.25)]:
		var cell: SupportGraph.CellNode = world.cells.get(NodeKey.cell(floori(at.x * 2), y, floori(at.y * 2)))
		if cell != null:
			return [cell.mat, cell.paint]
	var axis := 1 if around.size.x < around.size.z else 0  # of a wall this layer is part of
	var line := roundi((c.x if axis == 1 else c.z) * 2)
	var k := NodeKey.wall(line, y, floori(c.z * 2), 1) if axis == 1 else NodeKey.wall(floori(c.x * 2), y, line, 0)
	if world.walls.has(k) and world.box_of(k).intersects(around):
		var wall: SupportGraph.WallNode = world.walls[k]
		var front := (c.x if axis == 1 else c.z) > line / 2.0
		return [wall.mat, wall.paint1 if front else wall.paint0]
	for p: BuildWorld.PieceNode in world.pieces.values():
		if p.box.intersects(around):
			return [p.mat, p.paint]
	return []


static func _floor_color(world: BuildWorld, around: AABB) -> String:
	var on := surface_at(world, around)
	if on.is_empty():
		return "#6b8550"
	return on[1] if on[1] is String else Catalog.materials[on[0]].color
