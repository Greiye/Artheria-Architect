## Real size and place of placed decor, from its model. One source for picking,
## collision, flames and walking: a def's local boxes, turned by the decor's yaw.
## Decor entries are the save's own dictionaries.
class_name DecorShape

## Bounds of something that has none.
const NONE := AABB(Vector3.ZERO, Vector3(-1, -1, -1))


static func type_of(decor: Variant) -> String:
	if decor is Dictionary:
		var type: Variant = decor.get("type")
		if type is String:
			return type
	return ""


static func id_of(decor: Variant) -> int:
	return int(JsonText.num(decor.get("id"))) if decor is Dictionary else 0


static func def_of(decor: Variant) -> BuilderCatalog.DecorDef:
	return BuilderCatalog.decor.get(type_of(decor))


static func pos_of(decor: Dictionary) -> Vector3:
	return JsonText.vec(decor.get("pos"))


static func yaw_of(decor: Dictionary) -> float:
	return JsonText.num(decor.get("yaw"))


## Local to world for a decor at pos turned by yaw. +z is its front.
static func place(pos: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


## The whole model as one box, in metres.
static func extent(def: BuilderCatalog.DecorDef) -> AABB:
	if PropModels.ALL.has(def.model):
		var m: Array = PropModels.ALL[def.model]
		return AABB(m[0] * def.scale, (m[1] - m[0]) * def.scale)
	var w := def.fp_w * Catalog.CELL
	var d := def.fp_d * Catalog.CELL
	return AABB(Vector3(-w / 2, 0, -d / 2), Vector3(w, def.h, d))


## What a body bumps into. Nothing for flat pieces and small pickups.
static func solid_boxes(def: BuilderCatalog.DecorDef) -> Array:
	if def.flat or def.rule == "surface":
		return []
	return [extent(def)] if def.solids.is_empty() else def.solids


## World bounds of any decor or machine part, or NONE. Known decor uses the
## model's real size: web saves store only a surface rectangle, or nothing, in
## "bounds".
static func bounds(decor: Variant) -> AABB:
	var def := def_of(decor)
	if def != null:
		return place(pos_of(decor), yaw_of(decor)) * extent(def)
	if not decor is Dictionary or not decor.get("bounds") is Dictionary:
		return NONE
	var b: Dictionary = decor.bounds
	for key: String in ["minx", "maxx", "minz", "maxz", "top"]:
		if not JsonText.is_num(b.get(key)):
			return NONE
	var y := pos_of(decor).y
	return AABB(Vector3(b.minx, y, b.minz), Vector3(b.maxx - b.minx, b.top - y, b.maxz - b.minz))


static func has_bounds(box: AABB) -> bool:
	return box.size.x >= 0
