## Weathered stonework for temples and dungeons, each piece a handful of plain boxes.
## Their fronts face -z and they stand on y = -size.y / 2, like every other piece.
class_name RuinPieces

const STEPS := 6
const RISE := 0.2
const TREAD := 0.5


static func make() -> Dictionary[String, Catalog.PieceDef]:
	var side := func(x: float) -> Array: return [-x, x]
	# Six low steps: 1.2 m up over 3 m. Solid as a ramp, so feet don't catch.
	var run := STEPS * TREAD
	var rise := STEPS * RISE
	var steps := []
	for i in STEPS:
		var high := (i + 1) * RISE
		steps.append([Vector3(0, (high - rise) / 2, (i + 0.5) * TREAD - run / 2), Vector3(3, high, TREAD)])
	var angle := -atan2(rise, run)
	var ramp := Vector3(3, 0.6, Vector2(run, rise).length())
	var under := Vector3(0, 0.05 - cos(angle) * ramp.y / 2, -sin(angle) * ramp.y / 2)

	var column := [
		[Vector3(0, -2.2, 0), Vector3(1.55, 0.4, 1.55)], [Vector3(0, 2.22, 0), Vector3(1.55, 0.36, 1.55)]]
	for i in 3:
		column.append([Vector3(0.02 * (i - 1), -1.33 + 1.34 * i, 0.02 * (1 - i)), Vector3(1.1, 1.32, 1.1)])
	var broken := [
		[Vector3(0, -1.7, 0), Vector3(1.55, 0.4, 1.55)], [Vector3(0, -0.85, 0), Vector3(1.1, 1.3, 1.1)],
		[Vector3(-0.02, 0.45, 0.02), Vector3(1.1, 1.28, 1.1)], [Vector3(0.03, 1.4, 0), Vector3(1.05, 0.7, 1.08), 0.16],
		[Vector3(-0.2, 1.62, 0.1), Vector3(0.6, 0.45, 0.75), -0.3]]

	var cornice := []
	for i in 3:
		cornice.append([Vector3(0, -0.27 + 0.27 * i, 0.2 - 0.2 * i), Vector3(1.98, 0.27, 1.0)])

	var pilaster := [
		[Vector3(0, -3.1, 0), Vector3(1.15, 0.6, 0.9)], [Vector3(0, 0, 0.1), Vector3(0.8, 5.8, 0.7)],
		[Vector3(0, 3.12, 0), Vector3(1.2, 0.56, 0.95)]]
	for i in 4:
		pilaster.append([Vector3(0, -2 + 1.35 * i, -0.28), Vector3(0.5, 0.9, 0.14), PI / 4])
	var pilaster_low := [
		[Vector3(0, 0, 0.04), Vector3(0.7, 4.1, 0.6)], [Vector3(0, -1.9, 0), Vector3(0.9, 0.3, 0.7)],
		[Vector3(0, 1.9, 0), Vector3(0.9, 0.3, 0.7)]]

	var window := [[Vector3(0, -0.05, 0.2), Vector3(1.1, 2.0, 0.12), 0.0, true],
		[Vector3(0, 1.15, 0), Vector3(2.2, 0.4, 0.55)], [Vector3(0, -1.2, 0), Vector3(2.0, 0.3, 0.55)]]
	for x: float in side.call(0.73):
		window.append([Vector3(x, -0.05, 0.06), Vector3(0.36, 2.3, 0.42)])

	# Three frames, each standing prouder than the one inside it, under a hood.
	var door := [[Vector3(0, 3.4, -0.1), Vector3(6.6, 0.4, 1.0)]]
	for f in 3:
		var w := 1.95 + f * 0.42
		var z := 0.35 - f * 0.2
		var tall := 5.1 + f * 0.4
		for x: float in side.call(w):
			door.append([Vector3(x, tall / 2 - 3.6, z), Vector3(0.42, tall, 0.5)])
		door.append([Vector3(0, tall - 3.4, z), Vector3(w * 2 + 0.5 + f * 0.3, 0.42, 0.55)])
	var door_solid := [[Vector3(0, 2.55, 0), Vector3(6.6, 2.1, 1.2)]]
	for x: float in side.call(2.37):
		door_solid.append([Vector3(x, -1.05, 0.15), Vector3(1.26, 5.1, 0.9)])

	return {
		"ruinSteps": _ruin("Ruin steps 3m", "ramp", 6, Vector3(3, rise, run), steps, [[under, ramp, angle]]),
		"ruinPaving": _ruin("Ruin paving 2m", "floor", 4, Vector3(2, 1.7, 2), [[Vector3.ZERO, Vector3(1.97, 1.7, 1.97)]]),
		"ruinPavingS": _ruin("Ruin paving 1.5m", "floor", 3, Vector3(1.5, 1.7, 1.5), [[Vector3.ZERO, Vector3(1.48, 1.7, 1.48)]]),
		"ruinColumn": _ruin("Ruin column 4.8m", "pole", 8, Vector3(1.55, 4.8, 1.55), column, [[Vector3.ZERO, Vector3(1.21, 4.8, 1.21)]]),
		"ruinColumnBroken": _ruin("Broken column 3.8m", "pole", 6, Vector3(1.55, 3.8, 1.55), broken, [[Vector3(0, -0.1, 0), Vector3(1.21, 3.6, 1.21)]]),
		"ruinLintel": _ruin("Ruin lintel 3.7m", "beam", 4, Vector3(3.7, 0.5, 1.6), [[Vector3.ZERO, Vector3(3.66, 0.5, 1.6)]]),
		"ruinCornice": _ruin("Ruin cornice 2m", "ledge", 2, Vector3(2, 0.81, 1.4), cornice, [[Vector3.ZERO, Vector3(2, 0.81, 1.4)]]),
		"ruinPilaster": _ruin("Ruin pilaster 6.8m", "wall", 6, Vector3(1.2, 6.8, 0.95), pilaster, [[Vector3(0, 0, 0.1), Vector3(0.8, 6.8, 0.7)]]),
		"ruinPilasterS": _ruin("Ruin pilaster 4.1m", "wall", 3, Vector3(0.9, 4.1, 0.7), pilaster_low, [[Vector3(0, 0, 0.04), Vector3(0.7, 4.1, 0.6)]]),
		"ruinWindow": _ruin("Ruin window", "wall", 3, Vector3(2.2, 2.7, 0.55), window),
		"ruinDoor": _ruin("Ruin door 6m", "wall", 12, Vector3(6.6, 7.2, 1.2), door, door_solid),
	}


## No list of solids: solid as the box round it all.
static func _ruin(title: String, kind: String, cost: float, size: Vector3, parts: Array, solids := []) -> Catalog.PieceDef:
	var p := Catalog.PieceDef.new()
	p.name = title
	p.kind = kind
	p.cost = cost
	p.size = size
	p.tags = ["ruin"]
	p.shape = "compound"
	p.parts = parts
	p.solids = solids if not solids.is_empty() else [[Vector3.ZERO, size]]
	return p


## One row of `parts` as a save carries it: centre, size, turn, in shadow.
static func row(part: Array) -> Array:
	var at: Vector3 = part[0]
	var size: Vector3 = part[1]
	var out := [at.x, at.y, at.z, size.x, size.y, size.z].map(JsonText.r4)
	if part.size() > 2:
		out.append(JsonText.r4(part[2]))
	if part.size() > 3:
		out.append(1)
	return out


static func turn_of(part: Array) -> float:
	return part[2] if part.size() > 2 else 0.0


static func in_shadow(part: Array) -> bool:
	return part.size() > 3 and part[3]
