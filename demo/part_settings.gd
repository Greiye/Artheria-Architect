## What can be set on a machine part: which field of its decor entry, the values it
## steps through and how they read. A field at its default is not saved.
class_name PartSettings

const Part := MachineCatalog.Kind
const Turn := RotationParts.Kind

const SPEEDS: Array[float] = [4, 8, 12, 16, 24, 32, 48]
const STRENGTHS: Array[float] = [12, 24, 48, 96, 192, 384]
const HURTS: Array[float] = [5, 10, 15, 25, 30, 35, 40, 50, 60, 80, 100, 200]
const TRAVELS: Array[float] = [0.3, 0.6, 1, 1.8, 3, 5, 10]


class Setting:
	var title: String
	var field: String
	var values: Array  ## in order; two values are a switch
	var texts: Array  ## the same length
	var standard: Variant  ## not saved
	var now: int  ## index in values

	func _init(p_title: String, p_field: String, p_values: Array, text: Callable, p_standard: Variant, current: Variant) -> void:
		title = p_title
		field = p_field
		values = p_values.duplicate()
		standard = p_standard
		var value: Variant = standard if current == null else current
		if not value in values:  # a default or a hand-written save between the steps
			values.append(value)
			values.sort()
		now = values.find(value)
		texts = values.map(text)

	## What to save for a value.
	func saved(i: int) -> Variant:
		return null if values[i] == standard else values[i]


## Keys that Play uses itself.
const TAKEN := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_E, KEY_SPACE, KEY_SHIFT, KEY_ESCAPE, KEY_TAB, KEY_CTRL, KEY_ALT, KEY_META]


static func of(d: Dictionary) -> Array[Setting]:
	var out: Array[Setting] = []
	var def := MachineCatalog.def_of(d)
	if def == null:
		return out
	var type: String = d.type
	var add := func(title: String, field: String, values: Array, unit: Variant, standard: Variant) -> void:
		var text: Callable = unit if unit is Callable else func(v: float) -> String: return "%s %s" % [_num(v), unit]
		var current: Variant = d.get(field)
		if typeof(standard) == TYPE_BOOL:
			current = LogicSim._flag(d, field)
		elif not JsonText.is_num(current) or current == 0:
			current = null
		else:
			current = float(current)
		out.append(Setting.new(title, field, values, text, standard, current))
	var either := func(title: String, off: String, on: String) -> void:
		add.call(title, "inv", [false, true], func(v: bool) -> String: return on if v else off, false)

	if def.kind == Part.ROTATING:
		var row: Dictionary = RotationParts.PARTS[type]
		var kind: Turn = row.kind
		if RotationParts.is_source(kind):
			add.call("Speed", "rpm", SPEEDS, "rpm", row.rpm)
			add.call("Strength", "power", STRENGTHS, "power", row.power)
			either.call("Direction", "Forward", "Reversed")
		elif Movers.is_mover(kind):
			if kind == Turn.LIFT:
				add.call("Rises", "rise", Movers.RISES, "m", Movers.rise_of({}))
			elif kind == Turn.ROD:
				add.call("Goes out", "rise", Movers.THROWS, "m", Movers.throw_of({}))
			elif kind == Turn.PISTON:
				add.call("Goes out", "rise", Movers.STROKES, "m", Movers.stroke_of({}))
			elif kind == Turn.BEARING:
				add.call("Turns", "arc", Movers.ARCS, func(v: float) -> String:
					return "On and on" if v == 360 else "%d degrees" % int(v), Movers.arc_of({}))
			either.call("Direction", "Forward", "Reversed")
		elif kind == Turn.RATCHET:
			either.call("Holds", "Forward", "Backward")
		elif kind == Turn.SLUICE:
			either.call("Direction", "Forward", "Reversed")
		elif kind == Turn.GOVERNOR:
			add.call("At most", "rpm", Clockwork.LIMITS, "rpm", row.rpm)
		elif kind == Turn.CAM:
			add.call("A turn", "lobes", Clockwork.LOBES, func(v: float) -> String:
				return "Once" if v == 1 else "%d times" % int(v), 1.0)
		elif kind == Turn.SENSOR:
			add.call("On from", "rpm", RotationParts.SENSOR_STEPS, func(v: float) -> String:
				return "%d rpm" % int(v) if v > 0 else "Any speed", 0.0)
		match kind:
			Turn.WEIGHT: add.call("Falls", "rise", Clockwork.FALLS, "m", Clockwork.fall_of({}))
			Turn.HOURGLASS: add.call("Runs for", "time", Clockwork.GLASS_TIMES, "s", Clockwork.TIMES[kind])
			Turn.WATER_CLOCK: add.call("Runs for", "time", Clockwork.CLOCK_TIMES, "s", Clockwork.TIMES[kind])
			Turn.ESCAPEMENT: add.call("A beat", "time", Clockwork.BEATS, "s", Clockwork.TIMES[kind])
	var hurt := Traps.standard_hurt(type)
	if hurt > 0:
		add.call("Strength", "hurt", HURTS, "health a second" if Traps.row_of(type).has("damage") else "health a hit", hurt)
	if def.kind == Part.TRAP:
		add.call("Ready again", "time", [-1.0] + MachineCatalog.TIME_STEPS, func(v: float) -> String:
			return "After %s s" % _num(v) if v > 0 else "After a reset", def.time)
	elif def.timed:
		add.call("Time", "time", MachineCatalog.TIME_STEPS, "s", def.time)
	if def.moves:
		add.call("Opens in", "travel", TRAVELS, "s", def.travel)
		either.call("Signal", "Opens it", "Shuts it")
	elif def.kind == Part.ELECTRIC and def.has_input:
		either.call("Signal", "Switches on", "Switches off")
	elif def.has_output:
		either.call("Output", "Normal", "Inverted")
	return out


static func _num(v: float) -> String:
	return String.num(v, 2).trim_suffix(".0")


## Can a key work it in Play?
static func takes_key(d: Dictionary) -> bool:
	var def := MachineCatalog.def_of(d)
	return def != null and (def.usable or def.kind == Part.DOOR)


static func key_of(d: Dictionary) -> Key:
	return OS.find_keycode_from_string(JsonText.text(d.get("key"))) if d.has("key") else KEY_NONE
