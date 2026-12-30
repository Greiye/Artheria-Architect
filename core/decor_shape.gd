## Real size and place of placed decor, from its model. One source for picking,
## collision, flames and walking: a def's local boxes, turned by the decor's yaw.
## Decor entries are the save's own dictionaries.
class_name DecorShape
extends PartShape

static func def_of(decor: Variant) -> BuilderCatalog.DecorDef:
	return BuilderCatalog.decor.get(type_of(decor))


## The post or bracket it stands or hangs on, see BuilderCatalog.HOLDERS. {} = none.
static func holder(type: String, face: String) -> Dictionary:
	return BuilderCatalog.HOLDERS.get(type, {}).get(face, {})


static func face_of(decor: Variant) -> String:
	return JsonText.text(decor.get("face")) if decor is Dictionary else ""


## extent of a placed piece with its post or bracket.
static func whole(decor: Dictionary) -> AABB:
	var box := extent(def_of(decor))
	for part: AABB in holder(decor.type, face_of(decor)).get("boxes", []):
		box = box.merge(part)
	return box


## The whole model as one box, in metres.
static func extent(def: BuilderCatalog.DecorDef) -> AABB:
	if PropModels.ALL.has(def.model):
		var m: Array = PropModels.ALL[def.model]
		return AABB(m[0] * def.scale, (m[1] - m[0]) * def.scale)
	var w := def.fp_w * Catalog.CELL
	var d := def.fp_d * Catalog.CELL
	return AABB(Vector3(-w / 2, 0, -d / 2), Vector3(w, def.h, d))


## What a body bumps into. Nothing for flat pieces and small pickups.
static func solid_boxes(decor: Dictionary) -> Array:
	var def := def_of(decor)
	if def.flat or def.rule == "surface":
		return []
	return [extent(def)] + holder(decor.type, face_of(decor)).get("boxes", []) if def.solids.is_empty() else def.solids


## World bounds of any decor or machine part, or NONE. Known decor uses the
## model's real size: web saves store only a surface rectangle, or nothing, in
## "bounds".
static func bounds(decor: Variant) -> AABB:
	var def := def_of(decor)
	if def != null:
		return place(pos_of(decor), yaw_of(decor)) * whole(decor)
	return saved_bounds(decor)
