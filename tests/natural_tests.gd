class_name NaturalTests
extends RefCounted
## Wind, water wheels, sails and gauges: machines/natural_power.gd and what uses it.

const X := Vector3.RIGHT
const Z := Vector3.BACK


static func _sim(w: BuildWorld, before: RotationSim = null) -> RotationSim:
	return RotationSim.new(w.decor, w.links, before, w)


static func _cells(x0: int, x1: int, y0: int, y1: int, z0 := 0, z1 := 1) -> Array:
	var keys := []
	for x in range(x0, x1):
		for y in range(y0, y1):
			for z in range(z0, z1):
				keys.append(NodeKey.cell(x, y, z))
	return keys


static func run(t: TestRun) -> void:
	_wheels(t)
	_wind(t)
	_sails(t)
	_gauges(t)
	_export(t)


static func _wheels(t: TestRun) -> void:
	for large: bool in [false, true]:
		var name := "large wheel" if large else "small wheel"
		var type := "mech_large_water_wheel" if large else "mech_water_wheel"
		var n := 3 if large else 1  # cells from the axle to the paddles
		var full := 8.0 if large else 12.0
		for dir: Vector3 in [Z, -Z]:
			var w := BuildWorld.new()
			# The axle is in cell (0, n); the wheel stands on the ground.
			var centre := Vector3(0.25, n * 0.5 + 0.25, 0.5 if large else 0.25)
			var id := w.place_decor(RotationParts.json(type, centre, dir))
			var s := _sim(w)
			t.check(s.speed_of(id) == 0 and "liquid" in s.describe(id), "%s: still when dry, and says why" % name)
			w.pour_liquid(_cells(-n, n + 1, 0, 1), 0)
			s.feel(w)
			t.check(s.speed_of(id) == full / 2 * dir.z and s.net_of(id).power == (64 if large else 24), "%s: a stream gives half" % name)
			w.set_decor_field(id, "inv", true)
			t.check(_sim(w).speed_of(id) == -full / 2 * dir.z, "%s: Adjust reverses it in a stream" % name)
			w.pour_liquid(_cells(-n, n + 1, 1, n + 1), 0)
			t.check(_sim(w).speed_of(id) == 0, "%s: drowned up to the axle it stops" % name)
			# A fall on the +x side. About +z, that side going down is a negative turn.
			w.pour_liquid(_cells(-n, n + 1, 0, n + 1), Liquids.NONE)
			w.pour_liquid(_cells(n, n + 1, n, 2 * n + 1), 0)
			t.check(_sim(w).speed_of(id) == -full, "%s: a fall on the right turns it clockwise, whatever its front" % name)
			w.pour_liquid(_cells(n, n + 1, n, 2 * n + 1), Liquids.NONE)
			w.pour_liquid(_cells(-n, -n + 1, n, 2 * n + 1), 1)
			t.check(_sim(w).speed_of(id) == full * 0.75, "%s: lava on the left turns it the other way, slower" % name)
	var w := BuildWorld.new()
	var id := w.place_decor(RotationParts.json("mech_water_wheel", Vector3(0.25, 0.75, 0.25), X))
	w.pour_liquid(_cells(0, 1, 1, 3, 1, 2), 0)
	t.check(_sim(w).speed_of(id) == 12, "wheel along x: the wet side goes down")
	w.undo()
	t.check(_sim(w).speed_of(id) == 0, "undo takes the fall away again")
	var P := RotationParts
	var on_floor := P.place("mech_large_water_wheel", Vector3(3.1, 0, 3.1), Vector3.UP)
	var on_wall := P.place("mech_water_wheel", Vector3(0, 2.1, 0.3), X)
	t.check(P.bounds_of(on_floor).size.is_equal_approx(Vector3(3.5, 3.5, 1)) and is_zero_approx(P.bounds_of(on_floor).position.y),
			"a wheel stands on the floor")
	t.check(P.bounds_of(on_wall).size.is_equal_approx(Vector3(0.5, 1.5, 1.5)), "and hangs flat on a wall")
	var shaft := P.place("mech_shaft", Vector3(P.shape_of(on_floor).ends[1][0]), Z, 0, on_floor)
	t.check(P.shape_of(shaft).ends[0][0].is_equal_approx(P.shape_of(on_floor).ends[1][0]), "a shaft goes on its axle")


static func _wind(t: TestRun) -> void:
	var speeds := []
	for y: float in [2.75, 4.75, 7.25, 20.25]:
		var w := BuildWorld.new()
		var id := w.place_decor(RotationParts.json("mech_windmill", Vector3(0.25, y, 0.25), Z))
		speeds.append(_sim(w).speed_of(id))
	t.check(speeds == [9.0, 12.0, 15.0, 18.0], "wind: stronger higher up %s" % str(speeds))
	var w := BuildWorld.new()
	var id := w.place_decor(RotationParts.json("mech_windmill", Vector3(0.25, 4.75, 0.25), Z))
	var s := _sim(w)
	w.place(_cells(-8, 9, 0, 16, 3, 4), "stone")
	s.feel(w)
	t.check(s.speed_of(id) == 3 and s.net_of(id).power == 24, "wind: a wall in front leaves a quarter of speed and power")
	t.check("25%" in s.describe(id), "wind: Use says how strong it is")
	var solved := s.solves
	s.feel(w)
	t.check(s.solves == solved, "wind: nothing changed, nothing solved")
	var many := BuildWorld.new()
	many.place(_cells(0, 200, 0, 1), "stone")
	for i in 20:
		many.place_decor(RotationParts.json("mech_windmill", Vector3(i * 5 + 0.25, 4.75, 0.25), Z))
	s = _sim(many)
	var from := Time.get_ticks_usec()
	s.feel(many)
	var took := (Time.get_ticks_usec() - from) / 1000.0
	print("  wind on 20 windmills: %.2f ms an edit" % took)
	t.check(took < 20, "wind: cheap enough to feel after every edit")


static func _sails(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(_cells(-10, 11, 0, 20, -1, 0), "stone")
	var id := w.place_decor(RotationParts.place("mech_hub", Vector3(0.1, 5.1, 0), Z))
	var bare := BuilderOps.cost(w)
	var s := _sim(w)
	t.check(s.speed_of(id) == 0 and "Sail" in s.describe(id), "hub: still without sails, and says what to do")
	var centre := RotationParts.shape_of(w.decor_by_id(id)).centre
	for i in 8:
		w.replace_decor(id, RotationParts.with_sail(w.decor_by_id(id), i >= 4))
	var hub: Dictionary = w.decor_by_id(id)
	var shape := RotationParts.shape_of(hub)
	t.check(shape.sails == ([2, 2, 2, 2] as Array[int]) and shape.centre.is_equal_approx(centre) and shape.size.is_equal_approx(Vector3(5, 5, 0.5)),
			"sails: four arms of two around the same hub")
	s = _sim(w, s)
	t.check(s.speed_of(id) == 12 and s.net_of(id).power == 96, "sails: eight match the ready-made windmill")
	t.check(BuilderOps.cost(w) == bare + 8 * 20, "sails: each has its price")
	w.undo()
	t.check(RotationParts.sail_count(w.decor_by_id(id)) == 7, "sails: undo takes one off")
	hub = RotationParts.json("mech_hub", Vector3(0.25, 6.25, 0.25), Z)
	while not RotationParts.with_sail(hub, false).is_empty():
		hub = RotationParts.with_sail(hub, false)
	while not RotationParts.with_sail(hub, true).is_empty():
		hub = RotationParts.with_sail(hub, true)
	t.check(RotationParts.sail_count(hub) == 32 and RotationParts.bounds_of(hub).size.x == 9, "sails: 32 at most, 9 m across")
	for i in 32:
		hub = RotationParts.without_sail(hub)
	t.check(not hub.has("sails") and RotationParts.bounds_of(hub).size.is_equal_approx(Vector3.ONE * 0.5)
			and RotationParts.without_sail(hub).is_empty(), "sails: and off again, one by one")
	t.check(RotationParts.sails_of({"sails": [2, "x", -1, 99, 1.0]}) == ([2, 4, 1] as Array[int]), "sails: damaged saves are read safely")
	# The first arm points up whichever way the hub faces.
	for dir: Vector3 in [X, -X, Z, -Z]:
		var one := RotationParts.with_sail(RotationParts.json("mech_hub", Vector3(0, 6, 0), dir), false)
		var box := RotationView.still_mesh(one).get_aabb()
		t.check(box.end.y > 7.4 and box.position.y > 5.6, "sails: the first arm points up, facing %s" % dir)
	var part := Blueprint.make(w, w.all_nodes(), "mill").turn(1).world
	t.check(RotationParts.sail_count(part.decor[0]) == 7, "sails: a turned blueprint keeps them")
	var copy := BuildWorld.new()
	copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
	t.check(RotationParts.sail_count(copy.decor[0]) == 7, "sails: are saved")


static func _gauges(t: TestRun) -> void:
	var decor := []
	for row: Array in [["crank", 0, -X], ["speed_gauge", 1, X], ["load_gauge", 2, X], ["clutch", 3, X], ["saw", 4, X]]:
		decor.append(RotationParts.json("mech_" + row[0], Vector3(row[1] * 0.5, 2, 0), row[2]).merged({"id": decor.size() + 1}))
	var s := RotationSim.new(decor)
	var view := RotationView.new()
	view.rebuild(s, decor, [])
	t.check(view._dials.size() == 4 and view._dials[0][4].text == "0 rpm", "gauges: two dials each, at rest")
	var logic := RotationTests.FakeLogic.new()
	s.use(1)
	s.update(0.1, logic)
	view.refresh()
	var texts := view._dials.map(func(d: Array) -> String: return d[4].text)
	t.check("24 rpm" in texts and "10 / 24" in texts, "gauges: speed and load %s" % str(texts))
	logic.put(4, true)
	s.update(0.1, logic)
	view.refresh()
	t.check(view._dials.any(func(d: Array) -> bool: return d[4].text == "0 / 24"), "gauges: a clutch takes the load off at the same speed")
	var net := RotationSim.Net.new()
	net.power = 10
	net.load = 10
	t.check(RotationView.load_share(net) == 0.8 and RotationView.speed_share(64) == 0.5, "gauges: full load is where the red starts")
	view.free()


static func _export(t: TestRun) -> void:
	var file := Scenes.make("watermill")
	var w := file.world
	var s := _sim(w)
	var still := s.ids.size()
	for id in s.ids:
		still -= int(s.speed_of(id) != 0)
	t.check(still == 0, "water mill: everything turns, %d still" % still)
	for i in w.decor.size():
		for j in i:
			if RotationParts.clash(w.decor[i], w.decor[j]):
				t.check(false, "water mill: %s and %s overlap" % [w.decor[i].type, w.decor[j].type])
	t.check(w.decor.all(w.mounted), "water mill: everything is held up")
	var baked := BakedSite.read(BuildingExport.to_json(file).machines)
	var there := RotationSim.new(baked.decor, baked.links, null, baked)
	var same := there.ids.size() == s.ids.size()
	for id in s.ids:
		same = same and there.speed_of(id) == s.speed_of(id)
	t.check(same, "water mill: a game turns it at the same speeds, without the water")
	var old := BakedSite.read({"version": 1, "links": [], "parts": [
			RotationParts.json("mech_windmill", Vector3(0, 4, 0), X).merged({"id": 1})]})
	t.check(RotationSim.new(old.decor, [], null, old).speed_of(1) == 12, "a file from before keeps its normal wind")
