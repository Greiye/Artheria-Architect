## Real size and place of placed decor, from its model. One source for picking,
## collision, flames and walking: a def's local boxes, turned by the decor's yaw.
## Decor entries are the save's own dictionaries.
class_name DecorShape
extends PartShape

static func def_of(decor: Variant) -> BuilderCatalog.DecorDef:
	return BuilderCatalog.decor.get(type_of(decor))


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
	return saved_bounds(decor)
