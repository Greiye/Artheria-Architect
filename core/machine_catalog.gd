## Machine parts: levers, gates, timers and the doors they drive. Placed parts are
## ordinary decor entries, so ids, undo and export already work; the "logic_" and
## "mech_" prefixes keep them clear of the web version's electrical decor ids.
class_name MachineCatalog

enum Kind {
	LEVER, BUTTON, PLATE, NIGHT_SENSOR,  # inputs: a player, a pawn or the clock
	AND, OR, XOR, NOT,  # gates: any number of inputs
	LATCH, TOGGLE, DELAY, PULSE,  # memory and time
	DOOR, PORTCULLIS,  # outputs that move
	ROTATING,  # shafts, cogs and what they drive: see RotationParts
}

const TIME_STEPS: Array[float] = [0.25, 0.5, 1, 2, 5, 10]


## Local +z is the front. Wall-mounted parts sit with their back on the wall.
class MachineDef:
	var name: String
	var kind: Kind
	var size: Vector3
	var price: int
	var hint: String
	## Default seconds of a timed part; 0 = not timed.
	var time := 0.0
	## Seconds from shut to open.
	var travel := 0.0
	var has_input: bool
	var has_output: bool
	var moves: bool
	## Worked by hand.
	var usable: bool
	## Floor-only parts; everything else also mounts on walls.
	var floor_only: bool
	## State kept in the save (decor "on").
	var stored: bool
	var timed: bool


static var parts: Dictionary[String, MachineDef] = _parts()


static func _m(name: String, kind: Kind, w: float, h: float, d: float, price: int, hint: String,
		time := 0.0, travel := 0.0) -> MachineDef:
	var m := MachineDef.new()
	m.name = name
	m.kind = kind
	m.size = Vector3(w, h, d)
	m.price = price
	m.hint = hint
	m.time = time
	m.travel = travel
	m.has_input = not kind in [Kind.LEVER, Kind.BUTTON, Kind.PLATE, Kind.NIGHT_SENSOR]
	m.moves = kind in [Kind.DOOR, Kind.PORTCULLIS]
	m.has_output = not m.moves
	m.usable = kind in [Kind.LEVER, Kind.BUTTON]
	m.floor_only = m.moves or kind == Kind.PLATE
	m.stored = kind in [Kind.LEVER, Kind.LATCH, Kind.TOGGLE]
	m.timed = time > 0
	return m


## The rotating parts carry their own table; here they only say how they meet signals.
static func _rotating(type: String) -> MachineDef:
	var row: Dictionary = RotationParts.PARTS[type]
	var m := _m(row.name, Kind.ROTATING, row.w, row.w, row.d, row.price, row.hint)
	m.has_input = RotationParts.takes_signal(row.kind)
	m.has_output = row.kind == RotationParts.Kind.SENSOR
	m.usable = row.kind == RotationParts.Kind.CRANK
	return m


static func _parts() -> Dictionary[String, MachineDef]:
	var all: Dictionary[String, MachineDef] = {
		"logic_lever": _m("Lever", Kind.LEVER, 0.3, 0.4, 0.2, 10, "Stays where you put it."),
		"logic_button": _m("Button", Kind.BUTTON, 0.25, 0.25, 0.1, 10,
				"On for its set time after each press.", 1),
		"logic_plate": _m("Pressure plate", Kind.PLATE, 0.9, 0.06, 0.9, 15, "On while someone stands on it."),
		"logic_night": _m("Night sensor", Kind.NIGHT_SENSOR, 0.35, 0.35, 0.12, 25,
				"On at night. Invert it for day."),
		"logic_and": _m("AND gate", Kind.AND, 0.45, 0.35, 0.12, 15, "On when every input is on."),
		"logic_or": _m("OR gate", Kind.OR, 0.45, 0.35, 0.12, 15, "On when any input is on."),
		"logic_xor": _m("XOR gate", Kind.XOR, 0.45, 0.35, 0.12, 15, "On when an odd number of inputs is on."),
		"logic_not": _m("NOT gate", Kind.NOT, 0.45, 0.35, 0.12, 15, "On when no input is on."),
		"logic_latch": _m("Latch", Kind.LATCH, 0.45, 0.35, 0.12, 20,
				"Set turns it on, reset turns it off. Reset wins."),
		"logic_toggle": _m("Toggle", Kind.TOGGLE, 0.45, 0.35, 0.12, 20, "Flips each time its input turns on."),
		"logic_delay": _m("Delay", Kind.DELAY, 0.45, 0.35, 0.12, 20,
				"Follows its input once that has held for the set time.", 1),
		"logic_pulse": _m("Pulse", Kind.PULSE, 0.45, 0.35, 0.12, 20,
				"On for the set time each time its input turns on.", 1),
		"mech_door": _m("Swing door", Kind.DOOR, 1, 2, 0.1, 40, "Open while its input is on. Fits a 1 m gap.", 0, 0.6),
		"mech_portcullis": _m("Portcullis", Kind.PORTCULLIS, 2, 3, 0.12, 120,
				"Raised while its input is on. Fits a 2 m gap.", 0, 1.8),
	}
	for type: String in RotationParts.PARTS:
		all[type] = _rotating(type)
	return all


## Ordinary decor that a link can switch (always lit without one).
static func is_light(type: String) -> bool:
	return type == "torch" or type == "lantern"


static func next_time(t: float) -> float:
	for s in TIME_STEPS:
		if s > t + 1e-6:
			return s
	return TIME_STEPS[0]


## Null when the decor is not a machine part.
static func def_of(decor: Variant) -> MachineDef:
	return parts.get(DecorShape.type_of(decor))


## Decor entry for a part. on_wall: pos is the point on the wall face and the part
## stands out from it along its yaw.
static func part_json(type: String, pos: Vector3, yaw: float, on_wall := false) -> Dictionary:
	var size := parts[type].size
	if on_wall:
		pos += Vector3(sin(yaw), 0, cos(yaw)) * size.z / 2
	var hx := (absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.z) / 2
	var hz := (absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.z) / 2
	return {
		"type": type, "r": 0, "pos": JsonText.xyz(pos), "yaw": yaw, "occ": [], "host": {"cells": []},
		"bounds": {
			"minx": JsonText.r4(pos.x - hx), "maxx": JsonText.r4(pos.x + hx),
			"minz": JsonText.r4(pos.z - hz), "maxz": JsonText.r4(pos.z + hz),
			"top": JsonText.r4(pos.y + size.y),
		},
	}
