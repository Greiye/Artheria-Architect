## Placement helpers and the price, shared by the UI and the tests. Grid coordinates
## are 0.5 m cells; wall drags run between grid points, the corners of cells.
class_name BuilderOps


## Total build cost: a price per cell and wall by material, then pieces, decor and
## roofs.
static func cost(world: BuildWorld) -> int:
	var total := 0
	for i in world.mat_count.size():
		total += world.mat_count[i] * Catalog.materials[Catalog.MATERIAL_ORDER[i]].price
	var pieces := world.pieces.values()
	var decor := world.decor
	for s: Structure in world.structures:
		for k in s.nodes:
			if NodeKey.is_piece(k):
				pieces.append(s.nodes[k])
			else:
				total += Catalog.materials[s.nodes[k].mat].price
		decor = decor + s.decor
	for p: BuildWorld.PieceNode in pieces:
		total += ceili(Catalog.pieces[p.def_id].cost * Stretch.share(p) * 2 * Catalog.materials[p.mat].price)
	for d: Variant in decor:
		var part := MachineCatalog.def_of(d)
		var def := DecorShape.def_of(d)
		total += roundi(part.price * RotationParts.share(d)) if part != null else def.price if def != null else 0
		if DecorShape.type_of(d) == "mech_hub":
			total += RotationParts.sail_count(d) * MachineCatalog.parts["mech_sail"].price
	for roof in world.roof_defs():
		total += ceili(roof.area() * 1.5)  # same rate as the roof 45 tile
	return total


## Thin or block walls along a straight run between grid points. A diagonal drag
## snaps to its longer axis.
static func wall_run_keys(x0: int, z0: int, x1: int, z1: int, base_y: int, height: int, thin: bool) -> Array[int]:
	var along_x := absi(x1 - x0) >= absi(z1 - z0)
	var keys: Array[int] = []
	var from := mini(x0, x1) if along_x else mini(z0, z1)
	var to := maxi(x0, x1) if along_x else maxi(z0, z1)
	for s in range(from, to):
		var x := s if along_x else x0
		var z := z0 if along_x else s
		for y in range(base_y, base_y + height):
			keys.append(NodeKey.wall(x, y, z, 0 if along_x else 1) if thin else NodeKey.cell(x, y, z))
	return keys


## Four walls and one floor layer under them.
static func room_keys(x0: int, z0: int, x1: int, z1: int, base_y: int, height: int, thin: bool) -> Array[int]:
	var xa := mini(x0, x1)
	var xb := maxi(x0, x1)
	var za := mini(z0, z1)
	var zb := maxi(z0, z1)
	var keys: Array[int] = []
	for side: Array in [[xa, za, xb, za], [xb, za, xb, zb], [xb, zb, xa, zb], [xa, zb, xa, za]]:
		keys.append_array(wall_run_keys(side[0], side[1], side[2], side[3], base_y, height, thin))
	for x in range(xa, xb):
		for z in range(za, zb):
			keys.append(NodeKey.cell(x, base_y - 1, z))
	return keys


## Cells of a stamp at an origin cell, in quarter turns.
static func stamp_keys(stamp: BuilderCatalog.StampDef, at: Vector3i, turns: int) -> Array[int]:
	var s := stamp.size
	var keys: Array[int] = []
	for x in s.x:
		for y in s.y:
			for z in s.z:
				if stamp.filter.is_valid() and not stamp.filter.call(x, y, z):
					continue
				var p: Vector2i
				match posmod(turns, 4):
					0: p = Vector2i(x, z)
					1: p = Vector2i(s.z - 1 - z, x)
					2: p = Vector2i(s.x - 1 - x, s.z - 1 - z)
					3: p = Vector2i(z, s.x - 1 - x)
				keys.append(NodeKey.cell(at.x + p.x, at.y + y, at.z + p.y))
	return keys


## A decor entry as the web version writes it. place_decor adds the id.
static func decor_json(type: String, pos: Vector3, yaw: float, face := "") -> Dictionary:
	var def := BuilderCatalog.decor[type]
	var turned := absf(sin(yaw)) > 0.5
	var w := (def.fp_d if turned else def.fp_w) * Catalog.CELL
	var d := (def.fp_w if turned else def.fp_d) * Catalog.CELL
	var entry := {
		"type": type, "r": 0, "pos": JsonText.xyz(pos), "yaw": yaw, "occ": [], "host": {"cells": []},
		"bounds": {
			"minx": JsonText.r4(pos.x - w / 2), "maxx": JsonText.r4(pos.x + w / 2),
			"minz": JsonText.r4(pos.z - d / 2), "maxz": JsonText.r4(pos.z + d / 2),
			"top": JsonText.r4(pos.y + def.h),
		},
	}
	if def.pickupable:
		entry["pickupable"] = true
	if face != "":
		entry["face"] = face
	return entry


## Underside of the first block, floor or roof above a point, or INF under open sky.
static func ceiling_above(world: BuildWorld, at: Vector3, reach := 12.0) -> float:
	const C := Catalog.CELL
	var best := INF
	var x := floori(at.x / C)
	var z := floori(at.z / C)
	for y in range(floori((at.y + 1) / C), floori((at.y + reach) / C) + 1):
		if world.cells.has(NodeKey.cell(x, y, z)):
			best = y * C
			break
	for p: BuildWorld.PieceNode in world.pieces.values():
		if at.x < p.box.position.x or at.x > p.box.end.x or at.z < p.box.position.z or at.z > p.box.end.z:
			continue
		for part: PieceShape.Part in PieceShape.of(p):
			var span := PieceShape.column(p.at, part, at.x, at.z)
			if span != PieceShape.MISS and span.x > at.y + 1 and span.x <= at.y + reach:
				best = minf(best, span.x)
	for r in world.roof_defs():  # flat underneath, at the eaves
		if r.top_at(at.x, at.z) > -INF and r.y > at.y + 1 and r.y <= at.y + reach:
			best = minf(best, r.y)
	return best


## Nearest decor entry that can be picked up within a distance, or null.
static func nearest_pickup(decor: Array, from: Vector3, max_distance: float) -> Variant:
	var best := max_distance * max_distance
	var nearest: Variant = null
	for d: Variant in decor:
		var def := DecorShape.def_of(d)
		if def == null or not def.pickupable or not d.has("id") or not d.get("pos") is Dictionary:
			continue
		var distance := DecorShape.pos_of(d).distance_squared_to(from)
		if distance <= best:
			best = distance
			nearest = d
	return nearest


## Can these be placed: every place empty, and one of them on the ground or against
## something built?
static func placement_valid(world: BuildWorld, keys: Array) -> bool:
	return not keys.any(world.has) and keys.any(world.has_footing)
