## Furniture stations: decor that NPCs and the idle pawn use on the Dawnwalker
## clock (16 segments: day 0-7, night 8-15). A station is a tag, open segments and
## a stand-here point derived from placed decor, so a new one is a new decor row.
## Exported in saves and building files; readers use the tag, never the decor id.
class_name Stations

const SEGMENTS_PER_DAY := 16
## Tags a maintainable home needs.
const HOME_TAGS: Array[String] = ["sleep", "cook", "eat", "storage"]


class Station:
	var tag: String
	var decor_type: String
	var decor_id: int
	var pos: Vector3
	var yaw: float
	var approach: Vector3
	var open_segments: Array

	func is_open(segment: int) -> bool:
		return open_segments.has(segment)


## Trades of the Stations group besides the forge and the cot: loom, alchemy table,
## tanning rack, bread oven, altar, grindstone, carpenter's bench, potter's wheel,
## scribe's desk and butcher's block.
const CRAFT_TAGS: Array[String] = ["weave", "alchemy", "tan", "bake", "pray", "grind", "carpentry", "pottery", "scribe", "butcher"]


## What the pawn does in a segment. Mid-day it works the forge (segment 3) and
## the doctor's cot (4) when the building has them, and walks a treadwheel in 2 and 5.
## A mid-day segment left free goes to the building's crafts, one after the other.
static func pawn_tag(segment: int, stations: Array = []) -> String:
	var s := posmod(segment, SEGMENTS_PER_DAY)
	var work: String = {2: "treadwheel", 3: "blacksmith", 4: "doctor", 5: "treadwheel"}.get(s, "")
	if work != "" and stations.any(func(st: Station) -> bool: return st.tag == work and st.is_open(s)):
		return work
	if work != "":
		var crafts := CRAFT_TAGS.filter(func(tag: String) -> bool:
			return stations.any(func(st: Station) -> bool: return st.tag == tag and st.is_open(s)))
		if not crafts.is_empty():
			return crafts[(s - 2) % crafts.size()]
	if s >= 8:
		return "sleep"
	return {0: "cook", 1: "eat", 6: "cook", 7: "eat"}.get(s, "storage")


static func segment_label(segment: int) -> String:
	var s := posmod(segment, SEGMENTS_PER_DAY)
	return "Day %d/8" % (s + 1) if s < 8 else "Night %d/8" % (s - 7)


## Stand-here point in front of the furniture: yaw 0 faces +z, a quarter turn +x.
static func approach_point(pos: Vector3, yaw: float, offset: float) -> Vector3:
	return pos + Vector3(sin(yaw), 0, cos(yaw)) * offset


static func derive(world: BuildWorld) -> Array[Station]:
	var found: Array[Station] = []
	for d: Variant in world.decor:
		if DecorShape.type_of(d) == "mech_treadwheel":
			found.append(_treadwheel(d))
			continue
		var def := DecorShape.def_of(d)
		if def == null or def.station == "":
			continue
		var s := Station.new()
		s.tag = def.station
		s.decor_type = d.type
		s.decor_id = DecorShape.id_of(d)
		s.pos = DecorShape.pos_of(d)
		s.yaw = DecorShape.yaw_of(d)
		s.approach = approach_point(s.pos, s.yaw,
				def.approach if def.approach > 0 else def.fp_d * Catalog.CELL / 2 + 0.5)
		s.open_segments = def.open_segments
		found.append(s)
	return found


## Worked from inside, so the spot to stand is the bottom of the wheel.
static func _treadwheel(d: Dictionary) -> Station:
	var s := Station.new()
	s.tag = "treadwheel"
	s.decor_type = d.type
	s.decor_id = DecorShape.id_of(d)
	s.pos = DecorShape.pos_of(d)
	s.yaw = DecorShape.yaw_of(d)
	s.approach = s.pos
	s.open_segments = [2, 5]
	return s


## Nearest open station of a tag to a point, or null.
static func nearest_open(stations: Array, tag: String, segment: int, from: Vector3) -> Station:
	var best: Station = null
	var best_d := INF
	for s: Station in stations:
		if s.tag != tag or not s.is_open(segment):
			continue
		var d := Vector2(s.approach.x - from.x, s.approach.z - from.z).length_squared()
		if d < best_d:
			best_d = d
			best = s
	return best


## Home tags with no station. Empty = the pawn can live here.
static func missing_tags(stations: Array) -> Array[String]:
	return HOME_TAGS.filter(func(tag: String) -> bool:
		return not stations.any(func(s: Station) -> bool: return s.tag == tag))


static func to_json(stations: Array) -> Array:
	return stations.map(func(s: Station) -> Dictionary: return {
		"tag": s.tag, "decor": s.decor_type, "decorId": s.decor_id,
		"pos": JsonText.xyz(s.pos), "yaw": s.yaw,
		"approach": JsonText.xyz(s.approach), "open": s.open_segments.duplicate(),
	})
