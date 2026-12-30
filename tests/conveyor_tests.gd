## Carrying belts, and the hose pulley.
extends RefCounted

const X := Vector3.RIGHT
const Rig := preload("flow_tests.gd").Rig


class Belts extends Rig:
	var goods: Conveyors
	var shift: int

	## Conveyors from x0 to x1 at y, z 0, turned by a windmill through a gearshift.
	func row(x0: int, x1: int, y := 0) -> void:
		for x in range(x0, x1 + 1):
			w.place_decor(RotationParts.json("mech_conveyor", FlowParts.middle(Vector3i(x, y, 0)), Vector3.BACK))
		shift = w.place_decor(RotationParts.json("mech_gearshift", FlowParts.middle(Vector3i(x0, y, 1)), Vector3.BACK))
		w.place_decor(RotationParts.json("mech_windmill", FlowParts.middle(Vector3i(x0, y, 3)), Vector3.BACK))

	func start() -> void:
		super()
		goods = Conveyors.new(turning, sim)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			turning.update(1 / 60.0, logic)
			sim.update(1 / 60.0, turning, logic)
			goods.update(1 / 60.0)
			logic.update(1 / 60.0)

	func all() -> float:
		return sim.total() + goods.count() * Conveyors.PARCEL


static func run(t: TestRun) -> void:
	_carries(t)
	_corner(t)
	_stores(t)
	_hose(t)
	_cost(t)


static func near(a: float, b: float, by := 0.01) -> bool:
	return absf(a - b) <= by


static func _carries(t: TestRun) -> void:
	var r := Belts.new()
	var left := r.cask(Vector3i(-2, 0, 0), "ore")
	r.row(0, 7)
	var right := r.cask(Vector3i(8, 0, 0))
	r.start()
	t.check(r.goods.rows.size() == 1 and r.goods.rows[0].parts.size() == 8, "belt: cells in line make one row")
	t.check(r.turning.speed_of(r.w.decor[8].id) == r.turning.speed_of(r.w.decor[1].id) and r.turning.speed_of(r.w.decor[1].id) != 0,
			"belt: one shaft turns the whole row")
	if (r.turning.speed_of(r.w.decor[1].id) > 0) != (r.goods.rows[0].along.x > 0):  # make it run to the right
		r.w.set_decor_field(r.w.decor[-2].id, "inv", true)  # the windmill
		r.start()
	r.run(3)
	t.check(r.goods.count() >= 3 and near(r.all(), 1), "belt: takes loads from the cask behind")
	var ok := true
	for row in r.goods.rows:
		for i in range(1, row.at.size()):
			ok = ok and row.at[i] - row.at[i - 1] >= Conveyors.GAP - 1e-3
	t.check(ok, "belt: loads keep their distance")
	r.run(60)
	t.check(near(r.sim.cask(right).volume, 1) and near(r.sim.cask(left).volume, 0) and r.goods.count() == 0,
			"belt: and brings all of it to the cask in front")

	r.sim.cask(left).fill("grain", 1)
	r.run(60)
	t.check(r.goods.count() > 10 and near(r.all(), 2), "belt: loads queue before a cask that doesn't take them")
	var version := r.goods.version
	r.run(2)
	t.check(r.goods.version == version, "belt: a queue that stands still costs no redraw")
	r.goods.clear()
	t.check(r.goods.count() == 0, "belt: cleared after Play")

	var wet := Belts.new()
	wet.cask(Vector3i(-2, 0, 0), "water")
	wet.row(0, 3)
	wet.cask(Vector3i(4, 0, 0), "water")
	wet.start()
	wet.run(5)
	t.check(wet.goods.count() == 0, "belt: carries no liquids")


static func _corner(t: TestRun) -> void:
	var r := Belts.new()
	r.cask(Vector3i(-2, 0, 0), "grain")
	r.row(0, 3)
	for z in range(-6, 3):
		r.w.place_decor(RotationParts.json("mech_conveyor", FlowParts.middle(Vector3i(4, 0, z)), X))
	r.w.place_decor(RotationParts.json("mech_windmill", FlowParts.middle(Vector3i(6, 0, 2)), X))
	r.start()
	t.check(r.goods.rows.size() == 2, "belt: a turn makes a second row")
	if (r.turning.rpm[r.goods.rows[0].rotor] > 0) != (r.goods.rows[0].along.x > 0):
		r.w.set_decor_field(r.w.decor.filter(func(d: Dictionary) -> bool: return d.type == "mech_windmill")[0].id, "inv", true)
		r.start()
	r.run(10)
	t.check(not r.goods.rows[1].at.is_empty() and near(r.all(), 1), "belt: hands loads round a corner")


static func _stores(t: TestRun) -> void:
	var r := Belts.new()
	var id := r.cask(Vector3i(0, 0, 0))
	r.start()
	t.check(r.sim.store_at(Vector3i(1, 1, 1)) == id and r.sim.store_at(Vector3i(2, 0, 0)) == 0, "stores: found by any cell they fill")
	t.check(r.sim.give(id, "ore", 0.98) and not r.sim.give(id, "ore", 0.05) and not r.sim.give(id, "grain", 0.01),
			"stores: a load goes in whole or not at all")
	t.check(r.sim.intake(id)[0] == r.sim.output(id), "stores: a cask gives out what it took in")
	var picky := Vessel.new(0, [1.0], [1.0])
	picky.goods = true
	picky.only = ["ore"]
	t.check(picky.accepts("ore") and not picky.accepts("grain"), "stores: a machine can name what it takes")


static func _hose(t: TestRun) -> void:
	var r := Rig.new()
	r.basin(Vector3i(0, 1, 0), Vector3i(3, 4, 3))
	r.w.pour_liquid(r.w.liquid_fill(Vector3i(1, 2, 1)), 0)
	var hose := r.w.place_decor(RotationParts.json("mech_hose", FlowParts.middle(Vector3i(1, 7, 1)), Vector3.BACK))
	r.w.place_decor(RotationParts.json("mech_windmill", FlowParts.middle(Vector3i(1, 7, 3)), Vector3.BACK))
	var cask := r.cask(Vector3i(1, 8, 1))
	r.start()
	t.check(r.pool() != null and near(r.pool().volume, 2.25), "hose: finds the basin under it")
	r.run(20)
	if r.sim.cask(cask).volume == 0:
		r.w.set_decor_field(hose, "inv", true)
		r.start()
		r.run(20)
	t.check(near(r.sim.cask(cask).volume, 1) and near(r.sim.total(), 2.25), "hose: one way it drains the basin")
	r.w.set_decor_field(r.w.decor[1].id, "inv", true)
	r.w.set_decor_field(cask, "holds", "water")
	r.start()
	r.run(20)
	t.check(near(r.pool().volume, 3.25) and near(r.sim.cask(cask).volume, 0), "hose: the other way it fills it")


static func _cost(t: TestRun) -> void:
	var r := Belts.new()
	r.cask(Vector3i(-2, 0, 0), "ore")
	r.row(0, 299)
	r.start()
	for i in 450:
		r.goods.rows[0].at.append(i * 0.32)
		r.goods.rows[0].kinds.append("ore")
	var ms := TestRun.time(func() -> void:
		for i in 60:
			r.goods._move(r.goods.rows[0], 0.001, true))
	print("  belts: 450 loads on 300 cells, %.0f us a frame" % [ms * 1000 / 60])
	t.check(ms / 60 < 1, "belt: 450 moving loads take under 1 ms")
