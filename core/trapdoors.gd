## Where a trapdoor can go: it takes the place of floor blocks.
class_name Trapdoors


## Cells a trapdoor takes the place of, with its top at floor height.
static func cells(decor: Dictionary) -> Array[int]:
	var box := DecorShape.bounds(decor)
	var keys: Array[int] = []
	for x in range(roundi(box.position.x * 2), roundi(box.end.x * 2)):
		for z in range(roundi(box.position.z * 2), roundi(box.end.z * 2)):
			keys.append(NodeKey.cell(x, roundi(box.end.y * 2) - 1, z))
	return keys


## "" when a trapdoor can go here, else the reason.
static func problem(world: BuildWorld, decor: Dictionary) -> String:
	var box := DecorShape.bounds(decor)
	if absf(box.end.y * 2 - roundf(box.end.y * 2)) > 0.01:
		return "A trapdoor goes in a block floor."
	var keys := cells(decor)
	if not keys.all(func(k: int) -> bool: return world.cells.has(k)):
		return "A trapdoor takes the place of 1 x 1 m of block floor."
	var low := box.end.y - 1.0
	if keys.any(func(k: int) -> bool: return world.cells.has(k - 1)) \
			or world.terrain.highest_under(box) > low + 0.01:
		return "A trapdoor needs room to fall below it."
	return ""
