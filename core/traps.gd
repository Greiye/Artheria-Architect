## Traps and hidden triggers: what each does, how far it reaches and what it hurts.
## Architect only shows this and counts hits in Play; a game decides what a hit does.
class_name Traps

## harm: fire, acid, pierce, crush, slash or shock, as for liquids. hit: health per
## strike; damage: health a second instead. warn: seconds between trigger and strike.
## hold: seconds a strike lasts. box: the danger zone in the part's own space, +z in
## front; reach: how far the zone runs on along +z until something is in the way.
const TABLE := {
	"trap_spikes": {harm = "pierce", hit = 35.0, warn = 0.3, hold = 1.0, box = AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 0.7, 1))},
	"trap_darts": {harm = "pierce", hit = 15.0, warn = 0.1, hold = 0.25, reach = 12.0,
		box = AABB(Vector3(-0.1, 0.05, 0.1), Vector3(0.2, 0.2, 0))},
	"trap_flame": {harm = "fire", damage = 30.0, warn = 0.4, hold = 1.5, reach = 3.0,
		box = AABB(Vector3(-0.3, -0.15, 0.1), Vector3(0.6, 0.6, 0))},
}
const WIRE := AABB(Vector3(-0.03, 0.03, 0.06), Vector3(0.06, 0.06, 0))
const WIRE_REACH := 6.0
const BODY_RADIUS := 0.28
const BODY_HEIGHT := 1.7


static func is_trap(type: String) -> bool:
	return TABLE.has(type)


## Where the part hurts, or where a tripwire's wire runs, in the world. Meant for
## parts turned by quarters. NONE for any other part.
static func zone(world: BuildWorld, decor: Dictionary) -> AABB:
	var wire: bool = decor.type == "logic_tripwire"
	if not wire and not TABLE.has(decor.type):
		return DecorShape.NONE
	var box: AABB = WIRE if wire else TABLE[decor.type].box
	var reach: float = WIRE_REACH if wire else TABLE[decor.type].get("reach", 0.0)
	var at := DecorShape.place(DecorShape.pos_of(decor), DecorShape.yaw_of(decor))
	if reach > 0:
		var from := at * Vector3(box.get_center().x, box.get_center().y, box.position.z)
		box.size.z = clear_way(world, from, at.basis.z, reach)
	return at * box


## Metres from a point to the first block, wall or piece, up to reach.
static func clear_way(world: BuildWorld, from: Vector3, dir: Vector3, reach: float) -> float:
	const LONG := 0.5
	const SHORT := 0.05
	var free := 0.0
	while free < reach and not _hits(world, from, dir, free, LONG):
		free += LONG
	while free < reach and not _hits(world, from, dir, free, SHORT):
		free += SHORT
	return minf(free, reach)


static func _hits(world: BuildWorld, from: Vector3, dir: Vector3, at: float, length: float) -> bool:
	return world.touches_anything(AABB(from + dir * at, dir * length).abs().grow(0.01))


## Does a body standing at feet touch this zone?
static func touches(box: AABB, feet: Vector3) -> bool:
	return DecorShape.has_bounds(box) \
			and feet.y < box.end.y and feet.y + BODY_HEIGHT > box.position.y \
			and feet.x > box.position.x - BODY_RADIUS and feet.x < box.end.x + BODY_RADIUS \
			and feet.z > box.position.z - BODY_RADIUS and feet.z < box.end.z + BODY_RADIUS


## Every trap as plain numbers, in the format liquids use for their hazards:
## {id, kind, harm, hit or damage, warn, hold, rearm (0 = once), min, max}.
static func hazards(world: BuildWorld) -> Array:
	var out := []
	for d: Variant in world.decor:
		var type := DecorShape.type_of(d)
		if not TABLE.has(type):
			continue
		var row: Dictionary = TABLE[type]
		var box := zone(world, d)
		var h := {"id": DecorShape.id_of(d), "kind": type, "harm": row.harm, "warn": row.warn, "hold": row.hold,
				"rearm": rearm_of(d), "min": _row(box.position), "max": _row(box.end)}
		var how := "hit" if row.has("hit") else "damage"
		h[how] = row[how]
		out.append(h)
	return out


static func _row(v: Vector3) -> Array:
	return [JsonText.r4(v.x), JsonText.r4(v.y), JsonText.r4(v.z)]


## Seconds from a strike until the trap is ready again; 0 = not without a reset, which
## is saved as time -1.
static func rearm_of(decor: Dictionary) -> float:
	var time := JsonText.num(decor.get("time"))
	return maxf(time, 0) if time != 0 else MachineCatalog.parts[decor.type].time


## Cells a trapdoor takes the place of, with its top at floor height.
static func trapdoor_cells(decor: Dictionary) -> Array[int]:
	var box := DecorShape.bounds(decor)
	var keys: Array[int] = []
	for x in range(roundi(box.position.x * 2), roundi(box.end.x * 2)):
		for z in range(roundi(box.position.z * 2), roundi(box.end.z * 2)):
			keys.append(NodeKey.cell(x, roundi(box.end.y * 2) - 1, z))
	return keys


## "" when a trapdoor can go here, else the reason.
static func trapdoor_problem(world: BuildWorld, decor: Dictionary) -> String:
	var box := DecorShape.bounds(decor)
	if absf(box.end.y * 2 - roundf(box.end.y * 2)) > 0.01:
		return "A trapdoor goes in a block floor."
	var keys := trapdoor_cells(decor)
	if not keys.all(func(k: int) -> bool: return world.cells.has(k)):
		return "A trapdoor takes the place of 1 x 1 m of block floor."
	var low := box.end.y - 1.0
	if keys.any(func(k: int) -> bool: return world.cells.has(k - 1)) \
			or world.terrain.highest_under(box) > low + 0.01:
		return "A trapdoor needs room to fall below it."
	return ""
