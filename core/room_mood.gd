## The mood of a room: its own light, fog and background sound. Pure data and geometry,
## no Node types. Saved by RoomSettings under KEY; a part that is off is left out:
## {light: "ff9a4a", bright: 0.4, fog: "ffb27a", thick: 0.05, height: 3, sound: "hearth", volume: 0.6}
class_name RoomMood
extends RefCounted

const KEY := "mood"
const C := 0.5 # Catalog cell size

## A new preset is one new row.
const PRESETS: Array[Dictionary] = [
	{name = "Cosy", mood = {light = "ffa25a", bright = 0.4, sound = "hearth", volume = 0.6}},
	{name = "Smoky tavern", mood = {light = "f0a050", bright = 0.32, fog = "c9a27c", thick = 0.05, height = 4.0, sound = "tavern", volume = 0.6}},
	{name = "Cold crypt", mood = {light = "6f8fd0", bright = 0.2, fog = "8fa3c4", thick = 0.18, height = 0.6, sound = "drone", volume = 0.5}},
	{name = "Damp cave", mood = {light = "5f9a90", bright = 0.18, fog = "7fa59c", thick = 0.06, height = 2.0, sound = "drips", volume = 0.7}},
	{name = "Eerie", mood = {light = "62c46a", bright = 0.22, fog = "7fbf86", thick = 0.14, height = 0.9, sound = "wind", volume = 0.6}},
	{name = "Holy", mood = {light = "ffe9b8", bright = 0.6, fog = "fff3d6", thick = 0.025, height = 6.0, sound = "chapel", volume = 0.5}},
]

## id -> name on the panel. The file is assets/sounds/<id>.ogg.
const SOUNDS := {hearth = "Hearth", tavern = "Tavern", drips = "Dripping water",
	wind = "Wind", drone = "Low drone", chapel = "Chapel"}

## number -> [lowest, highest, value when missing]
const NUMBERS := {bright = [0.0, 1.5, 0.4], thick = [0.0, 0.6, 0.08], height = [0.3, 8.0, 2.0], volume = [0.0, 1.0, 0.6]}
const PARTS := {light = ["bright"], fog = ["thick", "height"], sound = ["volume"]}


## A clean copy of whatever a file holds: known keys, sane numbers. Empty = no mood.
static func clean(data: Variant) -> Dictionary:
	var out := {}
	if data is not Dictionary:
		return out
	for part: String in PARTS:
		var value: Variant = data.get(part)
		if value is not String or not (SOUNDS.has(value) if part == "sound" else Color.html_is_valid(value)):
			continue
		out[part] = value if part == "sound" else Color.html(value).to_html(false)
		for key: String in PARTS[part]:
			var n: Variant = data.get(key)
			var limits: Array = NUMBERS[key]
			var known := (n is float or n is int) and is_finite(n)
			out[key] = clampf(n, limits[0], limits[1]) if known else limits[2]
	return out


## Name of the preset a mood is, "" for none, "Custom" for anything else.
static func name_of(mood: Dictionary) -> String:
	if mood.is_empty():
		return ""
	for p in PRESETS:
		if clean(p.mood) == mood:
			return p.name
	return "Custom"


# ---------- geometry ----------
const STEP := 1.0 ## under a slope a box spans at most this much ceiling height
const STEEPEST := 0.9 ## rise per column, 60 degrees; more is a step, not a slope
const OPEN_SKY := 3.0 ## height where there is no ceiling

## Boxes that fill a room without reaching through its walls or roof. Few, not exact:
## each one costs a light box and a fog box.
static func boxes(room: Rooms.Room) -> Array[AABB]:
	var tops := {} # column -> [height step, ceiling]
	for i in room.space.size():
		var over := room.ceilings[i]
		if not is_finite(over):
			over = room.floor_y + OPEN_SKY
		tops[room.space[i]] = [floori((over - room.floor_y) / STEP + 0.01), over]
	# Ceilings are measured in the middle of a column: under a slope its low edge is lower.
	var low := {}
	for c: Vector2i in tops:
		var drop := 0.0
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var by := absf(tops[c][1] - tops[c + way][1]) if tops.has(c + way) else 0.0
			if by <= STEEPEST:
				drop = maxf(drop, by / 2.0)
		low[c] = tops[c][1] - drop
	var order := tops.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x)
	var out: Array[AABB] = []
	for c: Vector2i in order:
		if not tops.has(c):
			continue
		var step: int = tops[c][0]
		var wide := 1
		while _fits(tops, c + Vector2i(wide, 0), step):
			wide += 1
		var deep := 1
		while range(wide).all(func(x: int) -> bool: return _fits(tops, c + Vector2i(x, deep), step)):
			deep += 1
		var top := INF
		for x in wide:
			for z in deep:
				var at := c + Vector2i(x, z)
				top = minf(top, low[at])
				tops.erase(at)
		out.append(AABB(Vector3(c.x * C, room.floor_y, c.y * C), Vector3(wide * C, top - room.floor_y, deep * C)))
	return out


static func _fits(tops: Dictionary, c: Vector2i, step: int) -> bool:
	return tops.has(c) and tops[c][0] == step


## Column -> rooms over it, so that finding the room someone stands in is one look-up.
static func index(rooms: Array[Rooms.Room]) -> Dictionary:
	var out := {}
	for room in rooms:
		for i in room.space.size():
			var c := room.space[i]
			if not out.has(c):
				out[c] = []
			out[c].append([room, room.ceilings[i]])
	return out


## The room around a point, or null outdoors.
static func room_at(by_column: Dictionary, p: Vector3) -> Rooms.Room:
	var best: Rooms.Room = null
	for entry: Array in by_column.get(Vector2i(floori(p.x / C), floori(p.z / C)), []):
		var room: Rooms.Room = entry[0]
		if p.y >= room.floor_y - 0.3 and p.y <= entry[1] and (best == null or room.floor_y > best.floor_y):
			best = room
	return best
