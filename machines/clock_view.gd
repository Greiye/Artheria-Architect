## Draws clockwork: the frames of its parts, which RotationView puts in its batches, and
## what moves in them by itself, such as a bell, a pendulum or the sand in a glass. Round
## things have six sides, and no part has more than 240 triangles. A piece only moves in a
## frame in which its part did.
class_name ClockView
extends Node3D

const Kind := RotationParts.Kind
const WOOD := RotationView.WOOD
const DARK := RotationView.DARK
const IRON := RotationView.IRON
const BRASS := RotationView.BRASS
const STONE := RotationView.STONE
const ROPE := MoverView.ROPE
const SAND := Color(0.85, 0.71, 0.42)
const WATER := Color(0.18, 0.53, 0.72)
const GLASS := Color(0.75, 0.88, 0.9, 0.28)
const BULB := 0.52  ## height of one half of a glass
const TANK := Vector3(1.24, 0.5, 0.74)  ## the water when a clock is full
const TANK_FOOT := -0.68
const LIFT := 0.09  ## of a cam's follower
const GATE_UP := 0.6  ## metres a sluice opens

## What each part has besides its frame, modelled about its middle: y up, z along the axle.
const MOVING := {
	Kind.TREADLE: ["treadle_plate"], Kind.WEIGHT: ["weight_body", "weight_rope"], Kind.BELL: ["bell_body"],
	Kind.HOURGLASS: ["glass_frame", "glass_sand", "glass_sand", "glass_bulbs"], Kind.WATER_CLOCK: ["clock_water", "clock_float"],
	Kind.COUNTERWEIGHT: ["lever_beam"], Kind.CAM: ["cam_follower"], Kind.ESCAPEMENT: ["pendulum"],
	Kind.GOVERNOR: ["governor_arm", "governor_arm"], Kind.SLUICE: ["sluice_board", "clock_water"],
}


class Shown:
	var id: int
	var shape: RotationParts.Shape
	var rotor: int
	var root := Node3D.new()
	var nodes: Array[MeshInstance3D] = []
	var way := 1.0  ## of local z along the axle
	var last := NAN
	var tilt := 0.0  ## of a governor's balls, 0 in to 1 out
	var jet := AABB()  ## of water from a sluice


static var _glass := _glass_material()

var _all: Array[Shown] = []
var _clock: Clockwork
var _turning: RotationSim
var _flow: FlowSim


static func _glass_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GLASS
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	return mat


func rebuild(clock: Clockwork, turning: RotationSim, decor: Array, flow: FlowSim = null) -> void:
	_clock = clock
	_turning = turning
	_flow = flow
	for shown in _all:
		shown.root.queue_free()
	_all.clear()
	var paints := {}
	for d: Variant in decor:
		paints[PartShape.id_of(d)] = Surfaces.paint_of(d)
	for part in turning.ids.size():
		var s := turning.shapes[part]
		if not MOVING.has(s.kind):
			continue
		var shown := Shown.new()
		shown.id = turning.ids[part]
		shown.shape = s
		shown.rotor = turning.first[part]
		shown.root.transform = Transform3D(frame(s), s.centre)
		shown.way = signf(shown.root.basis.z[s.axis])
		for piece: String in MOVING[s.kind]:
			var node := MeshInstance3D.new()
			node.mesh = RotationView.mesh_of(piece)
			node.material_override = _glass if piece == "glass_bulbs" else Surfaces.material
			shown.root.add_child(node)
			shown.nodes.append(node)
		Surfaces.paint_over(shown.root, paints.get(shown.id, Color.TRANSPARENT))
		add_child(shown.root)
		_all.append(shown)
	refresh()


## Local y up, z along the axle and x to the side a treadle's plate or sluice's wall is on.
static func frame(s: RotationParts.Shape) -> Basis:
	return Basis(Movers.out(s), Vector3.UP, -s.dir) if s.dir.y == 0 else RotationParts.axis_basis(1)


func set_cut(y: float) -> void:
	for shown in _all:
		shown.root.visible = shown.shape.centre.y - 0.25 < y


## Call once a frame, after the Clockwork.
func refresh() -> void:
	for shown in _all:
		var p := _clock.find(shown.id)
		var now := _now(shown, p)
		if now != shown.last:
			shown.last = now
			_pose(shown, now, p)


## One number that changes whenever something in the part moves.
func _now(shown: Shown, p: Clockwork.Piece) -> float:
	var turned := _turning.angle(shown.rotor) * shown.way
	match shown.shape.kind:
		Kind.TREADLE: return float(p.weighed)
		Kind.WEIGHT: return p.pos
		Kind.BELL: return sin(fposmod(_turning.turns(shown.id), 1) * TAU) * 0.6
		Kind.HOURGLASS: return p.left + p.pos * 1000 + float(p.over) * 5000
		Kind.WATER_CLOCK: return p.tank.volume / p.tank.capacity if p.tank != null else 1.0
		Kind.COUNTERWEIGHT: return sin(turned) * 0.45
		Kind.CAM: return minf(1.0, sin(p.pos * TAU) * 3) if p.on else 0.0
		Kind.ESCAPEMENT: return cos(PI * (p.beats % 2 + p.beat / p.time)) * 0.3 if _turning.rpm[shown.rotor] != 0 else 0.0
		Kind.GOVERNOR:
			shown.tilt = move_toward(shown.tilt, clampf(absf(_turning.rpm[shown.rotor]) / _turning.limit_of(shown.id), 0, 1), 0.01)
			return fposmod(turned, TAU) + shown.tilt * 100
		Kind.SLUICE:
			shown.jet = _jet(p)
			return p.pos + shown.jet.position.y + shown.jet.size.y * 100
	return 0.0


## Water that runs out of a sluice, seen from the middle of its frame. Empty for none.
func _jet(p: Clockwork.Piece) -> AABB:
	for gate in _flow.sluices if _flow != null else [] as Array[FlowSim.Sluice]:
		if gate.id != p.id or gate.here.end == null or gate.there.end == null:
			continue
		for mouth: FlowSim.Mouth in [gate.here, gate.there]:
			if mouth.end.rate <= 0:
				continue
			var sill := gate.cell.y * FlowParts.CELL
			var land := mouth.land if mouth.end.vessel == null else maxf(mouth.land, mouth.end.vessel.level())
			var x := -0.3 if mouth == gate.here else 0.8 if gate.starts[0] == gate.starts[1] else 0.3
			if land < sill + 0.2:
				return AABB(Vector3(x - 0.06, land - sill - 0.75, -0.17), Vector3(0.12, sill + 0.2 - land, 0.34))
	return AABB()


func _pose(shown: Shown, now: float, p: Clockwork.Piece) -> void:
	var nodes := shown.nodes
	match shown.shape.kind:
		Kind.TREADLE: nodes[0].position.y = -0.025 * now
		Kind.WEIGHT:
			nodes[0].position.y = -now
			nodes[1].scale.y = 0.35 + now
		Kind.BELL, Kind.COUNTERWEIGHT, Kind.ESCAPEMENT: nodes[0].rotation.z = now
		Kind.HOURGLASS:
			var end := Basis(Vector3.BACK, PI if p.over else 0.0)
			var other := Basis(Vector3.BACK, 0.0 if p.over else PI)
			var full := clampf(p.left / p.time, 0, 1)
			var wide := pow(full, 1 / 3.0)
			var pile := BULB * 0.8 * (1 - full)
			var broad := lerpf(0.95, 0.6, full)
			nodes[1].visible = full > 0.001
			nodes[2].visible = full < 0.999
			nodes[1].transform = Transform3D(end * Basis.from_scale(Vector3(wide, BULB * wide, wide) * 0.95), Vector3.ZERO)
			nodes[2].transform = Transform3D(other * Basis.from_scale(Vector3(broad, pile, broad)), end * Vector3(0, pile - BULB, 0))
			shown.root.basis = frame(shown.shape) * Basis(Vector3.BACK, p.pos * TAU)
		Kind.WATER_CLOCK:
			nodes[0].visible = now > 0
			nodes[0].transform = Transform3D(Basis.from_scale(Vector3(TANK.x, maxf(0.001, TANK.y * now), TANK.z)), Vector3(0, TANK_FOOT + TANK.y * now / 2, 0))
			nodes[1].position.y = TANK_FOOT + TANK.y * now
		Kind.CAM: nodes[0].position.y = now * LIFT
		Kind.GOVERNOR:
			for i in 2:
				nodes[i].transform = Transform3D(Basis(Vector3.BACK, fmod(now, 100.0) + PI * i), Vector3.ZERO) \
						* Transform3D(Basis(Vector3.UP, -lerpf(0.2, 1.2, shown.tilt)), Vector3(0.04, 0, 0.15))
		Kind.SLUICE:
			nodes[0].position.y = p.pos * GATE_UP
			nodes[1].visible = shown.jet.has_volume()
			if nodes[1].visible:
				nodes[1].transform = Transform3D(Basis.from_scale(shown.jet.size), shown.jet.get_center())


## The moving pieces at rest as [mesh, where], for ghosts.
static func at_rest(s: RotationParts.Shape) -> Array:
	var out := []
	for piece: String in MOVING.get(s.kind, []):
		if piece in ["glass_sand", "clock_water"]:
			continue
		var scaled := Vector3(1, 0.35, 1) if piece == "weight_rope" else Vector3.ONE
		out.append([piece, Transform3D(frame(s) * Basis.from_scale(scaled), s.centre)])
	return out


# ---------- meshes ----------
const PIECES: Array[String] = ["treadle", "treadle_plate", "drum", "weight_body", "weight_rope", "yoke", "bell_body", "glass_stand",
		"glass_frame", "glass_sand", "glass_bulbs", "water_clock", "clock_water", "clock_float", "ratchet_wheel", "ratchet_pawl", "ratchet_frame",
		"lever", "lever_beam", "cam1", "cam2", "cam3", "cam4", "cam_frame", "cam_follower", "rod_frame", "scape_input", "scape_wheel", "scape_frame",
		"pendulum", "governor", "governor_arm", "block", "sluice_frame", "sluice_axle", "sluice_board"]


## A six-sided cone or barrel upright on y, open to smaller at the top.
static func _drum(m: RotationView.Maker, low: float, high: float, tall: float, y: float, color: Color) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = low
	c.top_radius = high
	c.height = tall
	c.radial_segments = 6
	c.rings = 0
	m.add(c, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), color, false)


## Frames turn about z. The moving pieces have y up and z along the axle.
static func build_mesh(m: RotationView.Maker, piece: String) -> void:
	var axle := func() -> void: m.box(Vector3(0.12, 0.12, 0.5), Vector3.ZERO, WOOD)
	match piece:
		"treadle":
			axle.call()
			m.box(Vector3(0.4, 0.4, 0.3), Vector3.ZERO, DARK, false)
			for z: float in [-0.17, 0.17]: m.box(Vector3(0.46, 0.46, 0.05), Vector3(0, 0, z), IRON, false)
			for i in 2: m.box(Vector3(0.3, 0.05, 0.03), Vector3(0, 0, 0.21), BRASS, true, i * PI / 2)
		"treadle_plate":
			m.box(Vector3(0.98, 0.05, 0.98), Vector3(0.75, -0.215, 0), WOOD, false)
			for x: float in [0.4, 0.75, 1.1]: m.box(Vector3(0.1, 0.02, 0.98), Vector3(x, -0.185, 0), IRON, false)
			m.box(Vector3(0.3, 0.05, 0.12), Vector3(0.2, -0.17, 0), IRON, false)
		"drum":
			axle.call()
			m.rod(0.14, 0.3, 0, ROPE, true, 6)
			for z: float in [-0.16, 0.16]: m.rod(0.2, 0.03, z, IRON, true, 6)
			for z: float in [-0.22, 0.22]: m.box(Vector3(0.36, 0.46, 0.05), Vector3(0, 0, z), DARK, false)
		"weight_body":
			m.box(Vector3(0.38, 0.3, 0.38), Vector3(0, -0.53, 0), STONE, false)
			for y: float in [-0.42, -0.65]: m.box(Vector3(0.42, 0.05, 0.42), Vector3(0, y, 0), IRON, false)
			m.box(Vector3(0.08, 0.08, 0.08), Vector3(0, -0.36, 0), BRASS, false)
		"weight_rope":
			m.box(Vector3(0.035, 1, 0.035), Vector3(0, -0.5, 0), ROPE, false)
		"yoke":
			axle.call()
			for z: float in [-0.22, 0.22]: m.box(Vector3(0.24, 0.24, 0.05), Vector3(0, 0, z), IRON, false)
			for z: float in [-0.22, 0.22]: m.box(Vector3(0.12, 0.3, 0.04), Vector3(0, 0.1, z), DARK, false)
		"bell_body":
			m.box(Vector3(0.62, 0.16, 0.18), Vector3(0, 0.06, 0), WOOD, false)
			for x: float in [-0.12, 0.12]: m.box(Vector3(0.05, 0.24, 0.05), Vector3(x, -0.1, 0), IRON, false)
			_drum(m, 0.2, 0.12, 0.14, -0.23, BRASS)
			_drum(m, 0.26, 0.2, 0.3, -0.45, BRASS)
			_drum(m, 0.36, 0.28, 0.1, -0.65, BRASS)
			m.box(Vector3(0.05, 0.22, 0.05), Vector3(0, -0.72, 0), IRON, false)
			m.box(Vector3(0.11, 0.1, 0.11), Vector3(0, -0.78, 0), IRON, false)
		"glass_stand":  # y is up
			for z: float in [-0.21, 0.21]:
				m.box(Vector3(0.12, 0.12, 0.08), Vector3(0, 0, z), WOOD)
				m.box(Vector3(0.12, 0.8, 0.05), Vector3(0, -0.33, z), DARK, false)
				m.box(Vector3(0.8, 0.08, 0.07), Vector3(0, -0.71, z), DARK, false)
			m.box(Vector3(0.09, 0.07, 0.4), Vector3(0, -0.7, 0), WOOD, false)
		"glass_frame":
			for y: float in [-0.56, 0.56]: m.box(Vector3(0.46, 0.07, 0.36), Vector3(0, y, 0), WOOD, false)
			for x: float in [-0.2, 0.2]: m.box(Vector3(0.05, 1.08, 0.05), Vector3(x, 0, 0), WOOD, false)
			m.box(Vector3(0.44, 0.05, 0.36), Vector3.ZERO, BRASS, false)
		"glass_sand":  # stands on its tip
			_drum(m, 0.02, 0.155, 1, 0.5, SAND)
		"glass_bulbs":
			_drum(m, 0.17, 0.03, BULB, -BULB / 2, WOOD)
			_drum(m, 0.03, 0.17, BULB, BULB / 2, WOOD)
		"water_clock":  # y is up
			m.box(Vector3(0.12, 0.12, 1.0), Vector3.ZERO, WOOD)
			m.rod(0.2, 0.12, 0, BRASS, true, 6)
			m.box(Vector3(1.4, 0.07, 0.9), Vector3(0, -0.71, 0), DARK, false)
			for x: float in [-0.66, 0.66]: m.box(Vector3(0.07, 0.6, 0.9), Vector3(x, -0.4, 0), WOOD, false)
			for z: float in [-0.41, 0.41]:
				m.box(Vector3(1.4, 0.6, 0.07), Vector3(0, -0.4, z), WOOD, false)
				m.box(Vector3(1.44, 0.06, 0.08), Vector3(0, -0.2, z), IRON, false)
				m.box(Vector3(0.16, 0.32, 0.07), Vector3(0, 0, z), DARK, false)
		"clock_water":  # a metre each way
			m.box(Vector3.ONE, Vector3.ZERO, WATER, false, 0.0, Surfaces.Tile.FLAT)
		"clock_float":
			m.box(Vector3(0.34, 0.1, 0.34), Vector3(-0.2, 0.02, 0), WOOD, false)
			m.box(Vector3(0.03, 0.6, 0.03), Vector3(-0.2, 0.35, 0), ROPE, false)
			m.box(Vector3(0.12, 0.06, 0.12), Vector3(-0.2, 0.67, 0), BRASS, false)
		"ratchet_wheel":
			m.box(Vector3(0.12, 0.12, 0.3), Vector3(0, 0, -0.1), WOOD)
			m.rod(0.14, 0.07, 0, IRON, true, 6)
			for i in 6: m.box(Vector3(0.09, 0.06, 0.07), Vector3(0.145, 0.035, 0), IRON, true, TAU * i / 6)
		"ratchet_pawl":
			m.box(Vector3(0.12, 0.12, 0.2), Vector3(0, 0, 0.15), WOOD)
			m.box(Vector3(0.36, 0.1, 0.04), Vector3(0, 0, 0.1), BRASS)
			for i in 2: m.box(Vector3(0.05, 0.12, 0.09), Vector3(0.18, 0.03, 0.05), BRASS, true, i * PI)
		"ratchet_frame", "scape_frame":
			for z: float in [-0.22, 0.22]: m.box(Vector3(0.3, 0.3, 0.04), Vector3(0, 0, z), DARK, false)
			for x: float in [-0.17, 0.17]: m.box(Vector3(0.06, 0.06, 0.48), Vector3(x, 0.17 if piece == "scape_frame" else -0.17, 0), IRON, false)
		"lever":
			axle.call()
			for z: float in [-0.2, 0.2]: m.box(Vector3(0.24, 0.3, 0.06), Vector3(0, 0, z), DARK, false)
			for z: float in [-0.13, 0.13]: m.rod(0.12, 0.04, z, IRON, true, 6)
		"lever_beam":
			m.box(Vector3(1.0, 0.09, 0.12), Vector3(-0.1, 0, 0), WOOD, false)
			m.box(Vector3(0.32, 0.34, 0.2), Vector3(-0.55, -0.14, 0), STONE, false)
			for y: float in [-0.02, -0.26]: m.box(Vector3(0.36, 0.05, 0.22), Vector3(-0.55, y, 0), IRON, false)
			m.box(Vector3(0.08, 0.2, 0.14), Vector3(0.38, 0, 0), BRASS, false)
		"cam1", "cam2", "cam3", "cam4":  # lobes are up a quarter into their round, when the follower stands highest
			var lobes := int(piece[-1])
			axle.call()
			m.rod(0.11, 0.12, 0, IRON, true, 6)
			for i in lobes: m.box(Vector3(0.14, 0.16 if lobes < 3 else 0.11, 0.1), Vector3(0.13, 0, 0), BRASS, true, -(i + 0.25) * TAU / lobes)
		"cam_frame":  # y is up
			for z: float in [-0.2, 0.2]: m.box(Vector3(0.3, 0.46, 0.05), Vector3(0, -0.02, z), DARK, false)
			m.box(Vector3(0.34, 0.05, 0.1), Vector3(0, 0.22, 0.12), WOOD, false)
			m.box(Vector3(0.34, 0.05, 0.1), Vector3(0, 0.22, -0.12), WOOD, false)
		"cam_follower":
			m.box(Vector3(0.18, 0.04, 0.12), Vector3(0, 0.13, 0), IRON, false)
			m.box(Vector3(0.06, 0.26, 0.06), Vector3(0, 0.26, 0), WOOD, false)
			m.box(Vector3(0.1, 0.05, 0.1), Vector3(0, 0.4, 0), BRASS, false)
		"rod_frame":
			axle.call()
			for z: float in [-0.21, 0.21]:
				for i in 4: m.box(Vector3(0.05, 0.46, 0.05), Vector3(0.21, 0, z), DARK, false, i * PI / 2)
			for i in 4: m.box(Vector3(0.05, 0.05, 0.42), Vector3(0.21, 0.21, 0), IRON, false, i * PI / 2)
		"scape_input":
			m.box(Vector3(0.12, 0.12, 0.16), Vector3(0, 0, -0.17), WOOD)
			m.rod(0.13, 0.04, -0.12, BRASS, true, 6)
		"scape_wheel":
			m.box(Vector3(0.12, 0.12, 0.3), Vector3(0, 0, 0.1), WOOD)
			for i in 8: m.box(Vector3(0.17, 0.045, 0.04), Vector3(0.09, 0, 0.02), BRASS, true, TAU * i / 8)
		"pendulum":
			m.box(Vector3(0.3, 0.05, 0.05), Vector3(0, 0.17, -0.02), IRON, false)
			m.box(Vector3(0.05, 0.85, 0.03), Vector3(0, -0.25, 0.14), WOOD, false)
			m.box(Vector3(0.24, 0.24, 0.07), Vector3(0, -0.68, 0.14), BRASS, false, PI / 4)
		"governor":
			axle.call()
			m.rod(0.1, 0.06, 0.17, BRASS, true, 6)
			m.rod(0.1, 0.05, -0.12, IRON, true, 6)
		"governor_arm":
			m.box(Vector3(0.03, 0.03, 0.2), Vector3(0, 0, -0.1), IRON, false)
			m.box(Vector3(0.1, 0.1, 0.1), Vector3(0, 0, -0.2), BRASS, false)
		"block":  # y is up
			m.rod(0.17, 0.08, 0, DARK, false, 6)
			for z: float in [-0.07, 0.07]: m.box(Vector3(0.2, 0.42, 0.04), Vector3(0, 0.02, z), WOOD, false)
			m.box(Vector3(0.1, 0.05, 0.22), Vector3(0, 0, 0), IRON, false)
			m.box(Vector3(0.05, 0.1, 0.05), Vector3(0, 0.22, 0), IRON, false)
		"sluice_frame":  # y is up, x to the wall
			for z: float in [-0.215, 0.215]: m.box(Vector3(0.14, 1.5, 0.07), Vector3(0.16, 0, z), DARK, false)
			for y: float in [-0.71, 0.71]: m.box(Vector3(0.16, 0.08, 0.5), Vector3(0.16, y, 0), WOOD, false)
			for z: float in [-0.215, 0.215]: m.box(Vector3(0.24, 0.16, 0.07), Vector3(0.02, 0.5, z), IRON, false)
		"sluice_axle":
			axle.call()
			m.rod(0.12, 0.1, 0, IRON, true, 6)
		"sluice_board":
			m.box(Vector3(0.06, 0.6, 0.38), Vector3(0.16, -0.4, 0), WOOD, false)
			for y: float in [-0.6, -0.25]: m.box(Vector3(0.08, 0.06, 0.38), Vector3(0.16, y, 0), IRON, false)
			m.box(Vector3(0.05, 0.75, 0.07), Vector3(0.15, 0.25, 0), IRON, false)
