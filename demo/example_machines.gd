## Small working machines for the Machines tab, to put into a building and take apart.
## Each shows one idea on a slab of its own, so it stands anywhere. They are blueprints
## made here from the real parts instead of files, so a change to a part reaches them.
##
## In makers x, y and z are half-metre cells for blocks and rotating parts, and metres
## for the rest; the slab's top is at 0.5 m and its low corner at the origin.
class_name ExampleMachines

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const TOP := 0.5

## What to do with it, then something to try.
const ABOUT := {
	"Night lamp": "Burns at night; the lever turns that round. Try: swap the XOR gate for an AND gate.",
	"Blinking lights": "A NOT gate and a delay feed each other, which makes a clock. The lever stops it. Try: Adjust the delay.",
	"Combination lock": "Levers 1 and 3 on, 2 off opens the door. Try: take out the NOT gate and link lever 2 to the AND gate.",
	"Airlock": "Any button shuts one door and opens the other, never both. Try: take out the NOT gate.",
	"Hand mill": "Use the crank. Two pairs of cogs slow it to a quarter, which makes it strong enough. Try: turn the stone without them.",
	"Treadwheel saw": "Walk in the wheel in Play. A belt and two cogs turn the saw at twice the speed. Try: take off the belt.",
	"Crank gate": "Use the crank twice to raise the gate, then the lever and the crank to lower it. Try: swap the gearshift for a plain shaft.",
	"Counterweight bridge": "Use the drop weight: it pulls the bridge up as it drops. Use the crank twice to lower the bridge, which winds the stone up again. Try: link a lever to the weight.",
	"Windmill lift": "Either lever sends the lift to the other floor. Try: Adjust the lift to change how high it goes.",
	"Trapped chest": "Opening the chest sets off spikes and fire. The lever makes it safe. Try: put a delay between chest and spikes.",
	"Shock floor": "The lever lets the battery's power onto the floor, and the crank refills it. Try: run a cable on to a turret.",
}

static var _made: Dictionary[String, Blueprint] = {}


## Null when there is no such machine.
static func find(name: String) -> Blueprint:
	if not ABOUT.has(name):
		return null
	if not _made.has(name):
		var makers := {
			"Night lamp": _night_lamp, "Blinking lights": _blinking_lights, "Combination lock": _combination_lock,
			"Airlock": _airlock, "Hand mill": _hand_mill, "Treadwheel saw": _treadwheel_saw, "Crank gate": _crank_gate, "Counterweight bridge": _counterweight_bridge,
			"Windmill lift": _windmill_lift, "Trapped chest": _trapped_chest, "Shock floor": _shock_floor,
		}
		var b := Blueprint.new()
		b.name = name
		makers[name].call(Bench.new(b))
		_made[name] = b
	return _made[name]


## Puts parts into the blueprint being made.
class Bench:
	var b: Blueprint
	var w: BuildWorld

	func _init(blueprint: Blueprint) -> void:
		b = blueprint
		w = b.world

	func slab(sx: int, sz: int) -> void:
		b.size = Vector2i(sx, sz)
		fill(0, sx, 0, 1, 0, sz, "stone")

	## Blocks from the first of each pair up to, not including, the second.
	func fill(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int, mat: String) -> void:
		w.place(_cells(x0, x1, y0, y1, z0, z1), mat)

	func hole(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
		w.carve(_cells(x0, x1, y0, y1, z0, z1))

	func _cells(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> Array[int]:
		var keys: Array[int] = []
		for x in range(x0, x1):
			for y in range(y0, y1):
				for z in range(z0, z1):
					keys.append(NodeKey.cell(x, y, z))
		return keys

	func stand(type: String, x: float, z: float, turns := 0) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(x, TOP, z), turns * PI / 2))

	## y: the part's middle. face: how far along z, or along x for a quarter turn, the wall's face is.
	func hang(type: String, along: float, y: float, face: float, turns := 0) -> int:
		return w.place_decor(MachineCatalog.part_json(type, Vector3(along if turns == 0 else face,
				y - MachineCatalog.parts[type].size.y / 2, face if turns == 0 else along), turns * PI / 2, true))

	func torch(x: float, y: float, face: float) -> int:
		return w.place_decor(BuilderOps.decor_json("torch", Vector3(x, y, face), 0))

	func turning(type: String, x: float, y: float, z: float, dir: Vector3) -> int:
		return w.place_decor(RotationParts.json("mech_" + type, Vector3(x, y, z) * 0.5 + Vector3.ONE * 0.25, dir))

	func shafts(from: Vector3i, to: Vector3i) -> void:
		var step := (to - from).sign()
		var at := from
		while true:
			turning("shaft", at.x, at.y, at.z, Vector3(step.abs()))
			if at == to:
				return
			at += step

	func link(from: int, to: int) -> void:
		w.cycle_link(from, to)

	## On a latch or trap the second link is its reset.
	func link_reset(from: int, to: int) -> void:
		link(from, to)
		link(from, to)

	func adjust(id: int, field: String, value: Variant) -> void:
		w.set_decor_field(id, field, value)


# ---------- signals ----------
static func _night_lamp(b: Bench) -> void:
	b.slab(5, 3)
	b.fill(0, 5, 1, 6, 0, 1, "wood")
	var night := b.hang("logic_night", 0.5, 2.25, 0.5)
	var lever := b.hang("logic_lever", 0.5, 1.5, 0.5)
	var either := b.hang("logic_xor", 1.25, 1.5, 0.5)
	var lamp := b.torch(2, 1.75, 0.5)
	b.link(night, either)
	b.link(lever, either)
	b.link(either, lamp)


static func _blinking_lights(b: Bench) -> void:
	b.slab(6, 3)
	b.fill(0, 6, 1, 6, 0, 1, "wood")
	var lever := b.hang("logic_lever", 0.5, 1.25, 0.5)
	var no := b.hang("logic_not", 1.5, 1.25, 0.5)
	var delay := b.hang("logic_delay", 1.5, 2.25, 0.5)
	b.link(lever, no)
	b.link(no, delay)
	b.link(delay, no)
	b.link(no, b.torch(0.5, 1.9, 0.5))
	b.link(delay, b.torch(2.5, 1.9, 0.5))


static func _combination_lock(b: Bench) -> void:
	b.slab(11, 6)
	b.fill(0, 11, 1, 7, 1, 2, "brick")
	b.hole(7, 9, 1, 5, 1, 2)
	var both := b.hang("logic_and", 2.5, 2.75, 1)
	for i in 3:
		var lever := b.hang("logic_lever", 0.75 + i * 0.85, 1.5, 1)
		if i == 1:
			var no := b.hang("logic_not", 1.6, 2.1, 1)
			b.link(lever, no)
			lever = no
		b.link(lever, both)
	b.link(both, b.stand("mech_door", 4, 0.75))


static func _airlock(b: Bench) -> void:
	b.slab(15, 6)
	b.fill(0, 15, 1, 7, 0, 1, "plaster")
	b.fill(4, 11, 1, 3, 5, 6, "plaster")  # low in front, to see in
	for x: int in [4, 10]:
		b.fill(x, x + 1, 1, 6, 1, 6, "plaster")
		b.hole(x, x + 1, 1, 5, 2, 4)
	var toggle := b.hang("logic_toggle", 3.4, 2.5, 0.5)
	var no := b.hang("logic_not", 4.1, 2.5, 0.5)
	for x: float in [0.75, 3.75, 6.75]:
		b.link(b.hang("logic_button", x, 1.5, 0.5), toggle)
	b.link(toggle, no)
	b.link(no, b.stand("mech_door", 2.25, 1.5, 1))
	b.link(toggle, b.stand("mech_door", 5.25, 1.5, 1))


# ---------- rotation ----------
static func _hand_mill(b: Bench) -> void:
	b.slab(6, 6)
	b.turning("millstone", 2, 1.5, 2, Y)
	b.turning("shaft", 2, 3, 2, Y)
	b.turning("gearbox", 2, 4, 2, Z)
	b.turning("large_cog", 3, 4, 2, X)
	b.turning("cog", 3, 3, 3, X)
	b.turning("large_cog", 4, 3, 3, X)
	b.turning("cog", 4, 2, 4, X)
	b.turning("crank", 5, 2, 4, X)
	b.fill(5, 6, 1, 2, 4, 5, "wood")  # a post under the crank
	b.fill(2, 3, 1, 6, 0, 1, "wood")  # and one that holds the gearbox from above
	b.fill(2, 3, 5, 6, 1, 3, "wood")


static func _treadwheel_saw(b: Bench) -> void:
	b.slab(13, 8)
	b.fill(0, 13, 1, 6, 0, 1, "wood")
	b.turning("treadwheel", 3, 3, 5.5, Z)
	b.turning("shaft", 3, 3, 4, Z)
	var driving := b.turning("pulley", 3, 3, 3, Z)
	var driven := b.turning("pulley", 9, 3, 3, Z)
	b.turning("large_cog", 9, 3, 2, Z)
	b.turning("shaft", 9, 3, 1, Z)
	b.turning("cog", 10, 2, 2, Z)
	b.turning("shaft", 10, 2, 1, Z)
	b.turning("shaft", 10, 2, 3, Z)
	b.turning("saw", 10, 2, 4, Z)
	b.link(driving, driven)


static func _crank_gate(b: Bench) -> void:
	b.slab(12, 6)
	b.fill(0, 12, 1, 12, 1, 2, "stone")
	b.hole(3, 7, 1, 7, 1, 2)
	b.turning("crank", 10, 3, 2, X)
	var shift := b.turning("gearshift", 9, 3, 2, X)
	var low := b.turning("pulley", 8, 3, 2, X)
	var high := b.turning("pulley", 8, 8, 2, X)
	b.shafts(Vector3i(7, 8, 2), Vector3i(5, 8, 2))
	var winch := b.turning("winch", 4, 8, 2, X)
	b.link(low, high)
	b.link(winch, b.stand("mech_portcullis", 2.5, 0.75))
	b.link(b.hang("logic_lever", 5.75, 1.75, 1), shift)


static func _counterweight_bridge(b: Bench) -> void:
	b.slab(14, 12)
	b.fill(1, 13, 1, 10, 0, 2, "stone")
	b.fill(2, 8, 1, 10, 10, 12, "stone")  # the far side
	b.turning("bridge", 4, 9, 2, X)
	b.shafts(Vector3i(5, 9, 2), Vector3i(9, 9, 2))
	b.adjust(b.turning("weight", 10, 9, 2, X), "rise", 8.0)
	b.turning("shaft", 11, 9, 2, X)
	b.adjust(b.turning("crank", 12, 9, 2, X), "inv", true)


static func _windmill_lift(b: Bench) -> void:
	b.slab(10, 8)
	b.fill(0, 10, 1, 11, 1, 2, "stone")
	b.fill(6, 10, 6, 7, 2, 7, "wood")  # the upper floor
	for x: int in [6, 9]:
		b.fill(x, x + 1, 1, 6, 6, 7, "wood")
	var lift := b.turning("lift", 3, 1, 2, X)
	b.adjust(lift, "rise", 3.0)
	b.turning("gearbox", 2, 1, 2, Z)
	b.shafts(Vector3i(2, 2, 2), Vector3i(2, 4, 2))
	var shift := b.turning("gearshift", 2, 5, 2, Y)
	b.shafts(Vector3i(2, 6, 2), Vector3i(2, 8, 2))
	b.turning("gearbox", 2, 9, 2, X)
	b.turning("windmill", 2, 9, 0, -Z)
	var either := b.hang("logic_xor", 2.25, 3.25, 1)
	b.link(b.hang("logic_lever", 4, 1.75, 1), either)
	b.link(b.hang("logic_lever", 4, 4.75, 1), either)
	b.link(either, shift)


# ---------- traps ----------
static func _trapped_chest(b: Bench) -> void:
	b.slab(7, 6)
	b.fill(0, 7, 1, 6, 0, 1, "brick")
	b.fill(0, 1, 1, 6, 1, 6, "brick")
	var chest := b.stand("logic_chest", 1.5, 0.8)
	var lever := b.hang("logic_lever", 3, 1.5, 0.5)
	for trap: int in [b.stand("trap_spikes", 1, 2), b.stand("trap_spikes", 2, 2), b.hang("trap_flame", 1.5, 1.5, 0.5, 1)]:
		b.link(chest, trap)
		b.link_reset(lever, trap)


static func _shock_floor(b: Bench) -> void:
	b.slab(8, 6)
	b.fill(0, 8, 1, 6, 0, 1, "brick")
	b.turning("crank", 1, 2, 1, -X)
	var dynamo := b.turning("dynamo", 2, 2, 1, X)
	var battery := b.stand("elec_battery", 2, 0.75)
	var relay := b.hang("elec_relay", 2.75, 1.75, 0.5)
	var near := b.stand("trap_shock", 2.5, 2)
	b.link(dynamo, battery)
	b.link(battery, relay)
	b.link(relay, near)
	b.link(near, b.stand("trap_shock", 3.5, 2))
	b.link(b.hang("logic_lever", 3.5, 1.5, 0.5), relay)
