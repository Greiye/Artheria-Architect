## What a prop or machine part is and does, in words, for the tooltips of the palette
## and the card at the cursor. All of it comes from the tables the parts are made from,
## so a new row there needs nothing here.
class_name PartInfo

const WORK := {"eat": "eats", "sleep": "sleeps", "cook": "cooks", "storage": "tidies up"}
const PLACES := {"floor": "Stands on the floor.", "wall": "Hangs on a wall.", "ceiling": "Hangs from a ceiling.",
		"surface": "Small enough for a table or shelf. In Play, E picks it up."}


static func name_of(type: String) -> String:
	if MachineCatalog.parts.has(type):
		return MachineCatalog.parts[type].name
	return BuilderCatalog.decor[type].name if BuilderCatalog.decor.has(type) else "Unknown part"


## What it does, as whole sentences.
static func about(type: String) -> String:
	if MachineCatalog.parts.has(type):
		return MachineCatalog.parts[type].hint
	var def: BuilderCatalog.DecorDef = BuilderCatalog.decor.get(type)
	if def == null:
		return "From another version of the builder."
	var said: Array[String] = []
	if def.station != "":
		said.append("The pawn %s here, %s." % [WORK.get(def.station, "works"), hours(def.open_segments)])
	var trade := recipe(def.station)
	if trade != "":
		said.append(trade)
	said.append_array(_rooms(type))
	if MachineCatalog.is_light(type):
		said.append("Gives light. Link a lever to it to switch it.")
	elif type in RoomTypes.KINDS.light:
		said.append("Gives light.")
	said.append(PLACES[def.rule])
	if def.flat:
		said.append("You can walk over it.")
	return " ".join(said)


## "day 3 to 6" for the segments a station is open in.
static func hours(segments: Array) -> String:
	if segments.is_empty():
		return "never"
	if segments.all(func(s: int) -> bool: return s >= 8):
		return "at night"
	if segments.size() == 8 and segments.max() == 7:
		return "all day"
	var runs: Array[String] = []
	var i := 0
	while i < segments.size():
		var from := i
		while i + 1 < segments.size() and segments[i + 1] == segments[i] + 1:
			i += 1
		runs.append(str(segments[from] + 1) if i == from else "%d to %d" % [segments[from] + 1, segments[i] + 1])
		i += 1
	return "in hours %s of the day" % " and ".join(runs)


## What a station or machine turns into what, "" for none.
static func recipe(tag: String) -> String:
	var row: Dictionary = Trades.data().stations.get(tag, {})
	if row.is_empty():
		return ""
	var list := func(goods: Dictionary) -> String:
		return " and ".join(goods.keys().map(func(id: String) -> String:
			return "%s %s" % [Trades.amount(goods[id]), Trades.data().goods[id].name.to_lower()]))
	var text: String = "Makes " + list.call(row.makes)
	if not row.takes.is_empty():
		text = "Turns %s into %s" % [list.call(row.takes), list.call(row.makes)]
	return text + (", and burns " + list.call(row.burns) if not row.burns.is_empty() else "") + "."


static func _rooms(type: String) -> Array[String]:
	var makes: Array[String] = []
	var helps: Array[String] = []
	for room in RoomTypes.ALL:
		var needed: bool = room.needs.any(func(need: Array) -> bool:
			return need.any(func(way: Array) -> bool: return type in RoomTypes.KINDS[way[0]]))
		if needed:
			makes.append(room.name.to_lower())
		elif room.extras.any(func(kind: String) -> bool: return type in RoomTypes.KINDS[kind]):
			helps.append(room.name.to_lower())
	var out: Array[String] = []
	if not makes.is_empty():
		out.append("Part of a %s." % _either(makes))
	elif not helps.is_empty() and not type in RoomTypes.KINDS.light:
		out.append("Makes a %s better." % _either(helps))
	return out


static func _either(names: Array[String]) -> String:
	if names.size() > 3:
		names = names.slice(0, 3)
	return names[0] if names.size() == 1 else ", ".join(names.slice(0, -1)) + " or " + names[-1]


## Figures, one line each: size, power, price and what it adds to the build budget.
static func facts(type: String) -> Array[String]:
	var out: Array[String] = []
	var part: MachineCatalog.MachineDef = MachineCatalog.parts.get(type)
	var def: BuilderCatalog.DecorDef = BuilderCatalog.decor.get(type)
	var price := 0
	if part != null:
		price = part.price
		var size := part.size
		if RotationParts.is_part(type):
			var box := PartShape.saved_bounds(RotationParts.json(type, Vector3.ZERO, Vector3.BACK))
			size = box.size
			var row: Dictionary = RotationParts.PARTS[type]
			if RotationParts.is_source(row.kind):
				out.append("Gives %s power at %s rpm" % [_num(row.power), _num(row.rpm)])
			if row.get("load", 0.0) > 0:
				out.append("Needs %s power for each rpm" % _num(row.load))
		var meets: Array[String] = []
		if part.has_output:
			meets.append("sends a signal")
		if part.has_input:
			meets.append("takes a signal")
		if part.usable:
			meets.append("worked by hand")
		if not meets.is_empty():
			out.append(", ".join(meets).capitalize().left(1) + ", ".join(meets).substr(1))
		out.push_front(_size(size))
	elif def != null:
		price = def.price
		out.append(_size(Vector3(def.fp_w, 0, def.fp_d) * Catalog.CELL + Vector3.UP * def.h))
	var points := Budget.of_decor(type)
	out.append("Price %d, build budget %d point%s" % [price, points, "" if points == 1 else "s"])
	return out


static func _size(size: Vector3) -> String:
	return "%s x %s m, %s m high" % [_num(size.x), _num(size.z), _num(size.y)]


static func _num(v: float) -> String:
	return String.num(v, 2).trim_suffix(".0")


## For a button of the palette.
static func tooltip(type: String) -> String:
	return "%s\n%s\n\n%s" % [name_of(type), in_lines(about(type), 56), "\n".join(facts(type))]


## Tooltips don't break lines by themselves.
static func in_lines(text: String, wide: int) -> String:
	var lines: Array[String] = [""]
	for word in text.split(" "):
		if lines[-1].length() + word.length() >= wide:
			lines.append("")
		lines[-1] += ("" if lines[-1] == "" else " ") + word
	return "\n".join(lines)
