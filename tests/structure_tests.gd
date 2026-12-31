## What bearings and pistons carry: attaching, moving, riding, saving.
extends RefCounted

const X := Vector3.RIGHT


## A stone post with a bearing or piston on its side at (1, 4), facing +x, turned by a
## windmill behind it, and a bar of wood blocks at its face.
class Rig:
	var w := BuildWorld.new()
	var id: int
	var bar: Array[int] = []
	var sim: RotationSim
	var movers: Movers
	var bodies: Array[Vector3] = []

	func _init(type := "mech_piston") -> void:
		var post: Array[int] = []
		for y in 12:
			for z in range(-1, 2):
				post.append(NodeKey.cell(0, y, z))
		w.place(post, "stone")
		w.place_decor(RotationParts.json("mech_windmill", Vector3(-0.25, 3.75, 0.25), -X))
		w.place_decor(RotationParts.json("mech_shaft", Vector3(0.25, 3.75, 0.25), X))
		id = w.place_decor(RotationParts.json(type, Vector3(0.75, 3.75, 0.25), X))
		for z in 4:
			bar.append(NodeKey.cell(2, 7, z))
		for y in range(0, 8):  # a leg, so it stands until it is attached
			w.place([NodeKey.cell(2, y, 4)], "wood")
		w.place([bar[3], bar[2], bar[1], bar[0]], "wood")

	func start() -> Movers.Mover:
		sim = RotationSim.new(w.decor, w.links, sim)
		movers = Movers.new(sim, w.decor, w.links, w, movers)
		return movers.find(id)

	func run(seconds: float) -> void:
		for i in roundi(seconds * 60):
			sim.update(1 / 60.0)
			movers.update(1 / 60.0, bodies)
			for k: int in movers.riding:
				bodies[k] = movers.riding[k]


static func run(t: TestRun) -> void:
	_boxes(t)
	_attaches(t)
	_refuses(t)
	_pushes(t)
	_grate(t)
	_turns(t)
	_carries(t)
	_saves(t)
	_blueprints(t)
	_neighbours(t)
	_moves(t)
	_demos(t)
	_speed(t)


## The save, whatever order the blocks were put in.
static func _text(w: BuildWorld) -> String:
	var save := w.serialize()
	for list: String in ["cells", "decor"]:
		save[list].sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	return JsonText.stringify(save)


static func _outward(r: Rig) -> Movers.Mover:
	var m := r.start()
	r.run(0.5)
	if m.pos == 0:
		r.w.set_decor_field(r.id, "inv", true)
		m = r.start()
	return m


static func _boxes(t: TestRun) -> void:
	var load := MovingLoad.new()
	load.add(Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)), Vector3(4, 0.5, 4))
	t.check(load.carries(Vector3(1, 1.25, 1)) and not load.carries(Vector3(1, 1.6, 1)) and not load.carries(Vector3(2.5, 1.25, 1)),
			"load: knows who stands on it")
	t.check(load.gap(Transform3D.IDENTITY, Vector3(0, 1.25, 0)) == MovingLoad.RADIUS, "load: standing on it is not running into it")
	t.check(load.gap(Transform3D.IDENTITY, Vector3(0, 0, 0)) == 0 and load.gap(Transform3D.IDENTITY, Vector3(5, 0, 0)) == MovingLoad.RADIUS,
			"load: a body in it, and one beside it")
	var hit := load.ray(Vector3(1, 5, 1), Vector3.DOWN)
	t.check(absf(hit[0] - 3.75) < 1e-6 and hit[1].is_equal_approx(Vector3.UP) and load.ray(Vector3(3, 5, 1), Vector3.DOWN).is_empty(), "load: a ray meets it")
	load.add(Transform3D(Basis(Vector3.UP, 0.5), Vector3(5, 1, 0)), Vector3(1, 1, 1), Color.RED)
	var again := MovingLoad.from_rows(JsonText.parse(JSON.stringify(load.to_rows())))
	t.check(again.boxes.size() == 2 and again.boxes[1].at.is_equal_approx(load.boxes[1].at) and again.boxes[1].color == Color.RED
			and again.to_rows() == load.to_rows(), "load: the same from a file")
	t.check(MovingLoad.from_rows([[1, 2], "x", [0, 0, 0, 0, 1, 1]]) == null and MovingLoad.from_rows(null) == null, "load: damaged rows are left out")


static func _attaches(t: TestRun) -> void:
	var r := Rig.new()
	var before := _text(r.w)
	var nodes := r.w.mats.size()
	t.check(r.w.attach(r.id, r.bar.slice(0, 2) + [NodeKey.cell(2, 0, 4)]) == "", "attach: blocks at the face")
	t.check(r.w.structure_of(r.id).nodes.size() == 2 and r.w.mats.size() == nodes - 2, "attach: a block that doesn't join on stays")
	var price := BuilderOps.cost(r.w)
	t.check(r.w.attach(r.id, [r.bar[2]]) == "" and r.w.structure_of(r.id).nodes.size() == 3, "attach: more of them later")
	t.check(BuilderOps.cost(r.w) == price, "attach: costs the same")
	r.w.place([r.bar[0]], "stone")
	t.check(not r.w.has(r.bar[0]), "attach: nothing is built where they belong")
	r.w.undo()
	r.w.undo()
	t.check(_text(r.w) == before and r.w.structures.is_empty(), "attach: one undo step each")
	r.w.redo()
	r.w.redo()
	t.check(r.w.detach(r.id).is_empty() and _text(r.w) == before,
			"detach: they are blocks of the building again")
	r.w.undo()
	r.w.remove_decor(r.id)
	t.check(r.w.structures.is_empty() and r.w.mats.size() == nodes, "a piston that is taken away leaves its blocks")
	r.w.undo()
	t.check(r.w.structure_of(r.id).nodes.size() == 3 and r.w.decor_index(r.id) >= 0, "and undo gives them back to it")
	var post := r.w.cells.keys().filter(func(k: int) -> bool: return NodeKey.cell_of(k).x == 0)
	r.w.carve(post)
	t.check(r.w.structures.is_empty() and r.w.decor.is_empty() and r.w.has(r.bar[2]), "when its wall goes, it drops them back on their leg")


static func _refuses(t: TestRun) -> void:
	var r := Rig.new()
	var before := _text(r.w)
	var far: Array[int] = [NodeKey.cell(2, 0, 4)]
	t.check(r.w.attach(r.id, far).contains("face"), "attach: not what doesn't reach the face")
	t.check(r.w.attach(r.id - 1, r.bar).contains("Pick"), "attach: only to a bearing or piston")
	r.w.place([NodeKey.cell(3, 7, 0), NodeKey.cell(4, 7, 0)], "wood")
	t.check(r.w.attach(r.id, [r.bar[0]]).contains("fall"), "attach: not what holds others up")
	r.w.undo()
	var lever := r.w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1.5, 3.6, 0.75), PI / 2, true))
	t.check(r.w.attach(r.id, r.bar).contains("machine part"), "attach: not under a lever")
	r.w.remove_decor(lever)
	var torch := r.w.place_decor(BuilderOps.decor_json("torch", Vector3(1.5, 3.6, 0.75), PI / 2))
	t.check(r.w.attach(r.id, r.bar).contains("torch"), "attach: not under a torch")
	r.w.remove_decor(torch)
	t.check(r.w.structures.is_empty() and _text(r.w) == before, "attach: refused, nothing changes")
	# Held by nothing but the blocks it would carry.
	var w := BuildWorld.new()
	for y in 4:
		w.place([NodeKey.cell(0, y, 0)], "stone")
	var id := w.place_decor(RotationParts.json("mech_bearing", Vector3(0.75, 1.75, 0.25), -X))
	t.check(w.attach(id, [NodeKey.cell(0, 3, 0), NodeKey.cell(0, 2, 0)]).contains("hold on"), "attach: not what it hangs on itself")


static func _pushes(t: TestRun) -> void:
	var r := Rig.new()
	r.w.attach(r.id, r.bar)
	var m := _outward(r)
	r.run(12)
	t.check(m.pos == 2 and Movers.pose(m) * Vector3.ZERO == Vector3(2, 0, 0) and r.movers.rests > 0, "piston: 2 m out at first")
	r.w.set_decor_field(r.id, "rise", 4.0)
	m = r.start()
	r.run(12)
	t.check(m.pos == 4, "piston: as far as it is set")
	r.w.set_decor_field(r.id, "inv", null if r.w.decor_by_id(r.id).get("inv", false) else true)
	m = r.start()
	r.bodies = [Vector3(1.75, 2.5, 1)]
	r.run(25)
	t.check(m.held and absf(m.pos - 1.03) < 0.02, "piston: waits for who is in its way (%.2f)" % m.pos)
	r.bodies = [Vector3(1.75, 0, 1)]
	r.run(8)
	t.check(m.pos == 0 and not m.held, "piston: goes on when they have left")
	t.check(r.w.attach(r.id, []) != "" and r.movers.describe(r.id).contains("0.0 of 4.0 m"), "piston: says where it is")


## A 4 m gate that a piston slides out of the way.
static func _grate(t: TestRun) -> void:
	var r := Rig.new()
	r.w.carve(r.bar)
	var id := r.w.place_piece("grate", "iron", Vector3(2, 1, 0.25))
	var p := r.w.pieces[id]
	var target := Stretch.target(r.w, NodeKey.piece(id))
	r.w.stretch(target.to(1, 1, 4.0))
	r.w.stretch(Stretch.target(r.w, NodeKey.piece(id)).to(0, 1, 4.0))
	p = r.w.pieces[id]
	t.check(r.w.attach(r.id, [NodeKey.piece(id)]) == "", "grate: goes on a piston")
	var m := _outward(r)
	t.check(m.load != null and m.load.boxes.size() == PieceShape.grate_bars(p.size).size(), "grate: moves as its bars")
	r.bodies = [Vector3(6, 2.4, 0.25)]
	r.run(12)
	t.check(m.held and m.pos < 1, "grate: stops for who is in its way (%.2f)" % m.pos)
	r.bodies = []
	r.run(12)
	t.check(m.pos == 2, "grate: slides all the way")


static func _turns(t: TestRun) -> void:
	var r := Rig.new("mech_bearing")
	r.w.attach(r.id, r.bar)
	var m := _outward(r)
	r.run(6)
	t.check(m.pos == 0.25, "bearing: a quarter turn at first")
	var tip := Movers.pose(m) * Vector3(1.25, 3.75, 1.75)
	t.check(absf(tip.z - 0.25) < 1e-5 and absf(absf(tip.y - 3.75) - 1.5) < 1e-5 and absf(tip.x - 1.25) < 1e-5, "bearing: turns about its axle %s" % tip)
	var back := Rig.new("mech_bearing")
	back.w.attach(back.id, back.bar)
	back.w.set_decor_field(back.id, "arc", -90.0)
	m = _outward(back)
	back.run(6)
	var other := Movers.pose(m) * Vector3(1.25, 3.75, 1.75)
	t.check(m.pos == 0.25 and other.is_equal_approx(Vector3(tip.x, 7.5 - tip.y, tip.z)), "bearing: or to the other side %s" % other)
	r.w.set_decor_field(r.id, "arc", 360.0)
	m = r.start()
	var most := 0.0
	var least := 1.0
	for i in 25:
		r.run(1)
		most = maxf(most, m.pos)
		least = minf(least, m.pos)
	t.check(most > 0.9 and least < 0.1, "bearing: on and on")


static func _carries(t: TestRun) -> void:
	# A floor of 4 x 4 m on an upright bearing, 3 m up beside a post.
	var w := BuildWorld.new()
	w.place_decor(RotationParts.json("mech_shaft", Vector3(0.25, 0.25, 0.25), Vector3.UP))
	var id := w.place_decor(RotationParts.json("mech_bearing", Vector3(0.25, 0.75, 0.25), Vector3.UP))
	var disc: Array[int] = []
	for x in range(-4, 5):
		for z in range(-4, 5):
			disc.append(NodeKey.cell(x, 2, z))
	var legs: Array[int] = []
	for y in 2:
		legs.append_array([NodeKey.cell(-4, y, -4), NodeKey.cell(4, y, 4), NodeKey.cell(-4, y, 4), NodeKey.cell(4, y, -4)])
	w.place(legs + disc, "iron")
	var table := w.place_decor(BuilderOps.decor_json("table", Vector3(-1, 1.5, -1), 0))
	var mug := w.place_decor(BuilderOps.decor_json("mug", Vector3(-1, 2.28, -1), 0))
	var barrel := w.place_decor(BuilderOps.decor_json("barrel", Vector3(4, 0, 0), 0))
	t.check(w.attach(id, disc) == "", "a floor on a bearing")
	var s := w.structure_of(id)
	t.check(s.decor.size() == 2 and w.decor_by_id(table) == null and w.decor_by_id(mug) == null and w.decor_by_id(barrel) != null,
			"what stands on it goes along, and what stands on that")
	var sim := RotationSim.new(w.decor)
	var movers := Movers.new(sim, w.decor, [], w)
	var m := movers.movers[0]
	var on := Vector3(1.75, 1.5, 0.25)
	t.check(movers._take_along(m, 0.05, [on, Vector3(9, 0, 9)]) and movers.riding.size() == 1
			and absf(movers.riding[0].distance_to(Vector3(0.25, 1.5, 0.25)) - 1.5) < 1e-5 and not movers.riding[0].is_equal_approx(on),
			"who stands on it turns with it")
	w.place([NodeKey.cell(3, 3, -2), NodeKey.cell(3, 4, -2)] + range(8).map(func(y: int) -> int: return NodeKey.cell(6, y, -2))
			+ [NodeKey.cell(5, 4, -2), NodeKey.cell(4, 4, -2)], "iron")
	var stopped := false
	var feet := on
	for i in 100:
		var turned := Movers.pose(m, i * 0.0025)
		m.pos = i * 0.0025
		if not movers._take_along(m, (i + 1) * 0.0025, [turned * on]):
			stopped = true
			feet = turned * on
			break
	t.check(stopped and feet.distance_to(on) > 0.1, "but not into a wall of the building")


static func _saves(t: TestRun) -> void:
	var file := Scenes.make("hideout")
	var w := file.world
	var text := BuildingExport.export_text(file)
	var again := BuildingExport.parse(text)
	t.check(again.error == "" and BuildingExport.export_text(again) == text, "hideout: loads and exports the same")
	t.check(again.world.structures.size() == 3 and again.world.mats.size() == w.mats.size() and again.world.decor.size() == w.decor.size(),
			"hideout: what is carried is carried again")
	var data: Dictionary = JsonText.parse(text)
	var carried := 0
	for s: Structure in w.structures:
		carried += s.nodes.size()
	t.check(data.world.cells.size() == w.cells.size() + carried and data.world.structures.size() == 3,
			"hideout: other readers get the whole building, standing still")
	var part: Dictionary = data.machines.parts.filter(func(d: Dictionary) -> bool: return d.type == "mech_piston")[0]
	t.check(part.carry.size() == 2 and part.carry[0].size() == 7, "hideout: and the boxes that move")
	var world: Dictionary = data.world.duplicate(true)
	world.structures = [{"mover": 999, "cells": [[0, 0, 0]]}, 3, {"mover": part.id, "cells": ["x", [500, 0, 500]], "decor": ["y"]}]
	var odd := BuildWorld.new()
	t.check(odd.load_save(world) == "" and odd.structures.is_empty() and odd.cells.size() == data.world.cells.size(), "damaged rows leave the blocks in place")

	var rooms := Rooms.new(w)
	rooms.find()
	t.check(rooms.list.size() == 2, "hideout: the wall that moves closes its room")
	var settings := RoomSettings.new(w)
	settings.resolve(rooms.list)
	var hidden := HiddenRooms.new()
	hidden.update(rooms.list, settings, w.decor, w.structures)
	t.check(hidden.rooms.size() == 1 and hidden.carriers.keys() == [int(part.id)] and hidden.doors_of(hidden.rooms[0]) == [int(part.id)],
			"hideout: and opens the hidden one %s" % str(hidden.carriers.keys()))
	t.check(hidden.door_at(int(part.id), 0.0).is_empty() and hidden.door_at(int(part.id), 0.1).size() == 1, "hideout: as soon as it moves")


static func _blueprints(t: TestRun) -> void:
	var r := Rig.new("mech_bearing")
	var frame := r.w.place_piece("beam", "wood", Vector3(1.25, 4.1, 1.25))
	t.check(frame > 0 and r.w.attach(r.id, r.bar + [NodeKey.piece(frame)]) == "" and r.w.structure_of(r.id).pieces().size() == 1, "a beam goes along")
	var b := Blueprint.make(r.w, r.w.all_nodes(), "Post")
	t.check(b.world.structures.size() == 1 and Blueprint.parse(b.to_text()).world.structures.size() == 1, "blueprint: takes what is carried along")
	var to := BuildWorld.new()
	var part := b.turn(1)
	t.check(to.stamp_problem(part, Vector3i.ZERO) == "", "blueprint: can go here")
	to.stamp(part, Vector3i.ZERO)
	to.stamp(b.turn(0), Vector3i(20, 0, 0))
	var whole := func(s: Structure) -> bool:
		return s.nodes.size() == 5 and Structure.joined_to(Structure.face(to.decor_by_id(s.mover)), s.nodes, to.thin).size() == 5
	t.check(to.structures.size() == 2 and to.structures.all(whole), "blueprint: turned, it still sits on its bearing")
	var ids := {}
	for s: Structure in to.structures:
		for id in s.pieces():
			ids[id] = true
	t.check(ids.size() == 2, "blueprint: each copy has its own pieces")


static func _neighbours(t: TestRun) -> void:
	# A wall across a yard with a gap of 1.5 m that a load fills or not.
	var w := BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(-8, 0, -1, 0, 0, 6, false) + BuilderOps.wall_run_keys(2, 0, 9, 0, 0, 6, false), "stone")
	var load := MovingLoad.new()
	load.add(Transform3D(Basis.IDENTITY, Vector3(0.25, 1.5, 0)), Vector3(1.5, 3, 0.5))
	var long := func(pose: Transform3D) -> float:
		var nav := NavGrid.new(w, [Vector3(0, 0, -2), Vector3(0, 0, 2)], [], [[load, pose]])
		nav.build()
		var ways := nav.ways_from(nav.nearest(Vector3(0, 0, -2)))
		return ways.distance[nav.nearest(Vector3(0, 0, 2))]
	t.check(long.call(Transform3D.IDENTITY) > 7 and long.call(Transform3D(Basis.IDENTITY, Vector3(0, 3, 0))) < 6,
			"the pawn goes round it, or through when it is out of the way")


## Moving the part with the Select tool takes along what it carries; sizes and paint stay.
static func _moves(t: TestRun) -> void:
	var r := Rig.new()
	var w := r.w
	var beam := NodeKey.piece(w.next_piece_id)
	w.raw_set(beam, BuildWorld.PieceNode.new("beam", "wood", Vector3(1.25, 4.1, 0.75), 0, 0, 0, Vector3(3, 0.2, 0.2), "#336699"))
	t.check(w.attach(r.id, r.bar + [beam]) == "" and w.structure_of(r.id).nodes.has(beam), "a stretched, painted beam goes along")
	var box: MovingLoad.Box = w.load_of(r.id).boxes.filter(func(b: MovingLoad.Box) -> bool: return b.color == Color("336699")).front()
	t.check(box != null and box.half.is_equal_approx(Vector3(1.5, 0.1, 0.1)), "in its own size and paint")
	var turned := w.structure_of(r.id).moved(1, Vector3i.ZERO, {}, 50)
	t.check(turned.nodes[NodeKey.piece(50)].size == Vector3(3, 0.2, 0.2) and turned.nodes[NodeKey.piece(50)].paint == "#336699", "also in a copy")
	var text := _text(w)
	var again := BuildWorld.new()
	t.check(again.load_save(JSON.parse_string(text)) == "" and _text(again) == text, "and in a save")
	var ids := w.decor.map(DecorShape.id_of)
	var before := Budget.new()
	before.sync(w)
	t.check(before.parts.Machines >= 3 * w.load_of(r.id).boxes.size(), "the budget counts what it carries")
	t.check(w.move_things(w.all_nodes(), ids, [], Vector3i(4, 0, 0)) == "", "the whole can be moved")
	var s := w.structure_of(r.id)
	t.check(s.nodes.has(NodeKey.cell(6, 7, 0)) and not s.nodes.has(r.bar[0]) and s.nodes.size() == 5, "with what it carries")
	w.undo()
	t.check(_text(w) == text, "and back in one step")
	w.place(_column(6, 0), "stone")
	t.check(w.move_things(w.all_nodes().filter(func(k: int) -> bool: return not k in _column(6, 0)), ids, [], Vector3i(4, 0, 0)) == "Something is in the way.",
			"but not into other blocks")
	w.remove_things([], [r.id])
	t.check(w.structures.is_empty(), "deleting it lets go")


static func _column(x: int, z: int) -> Array:
	return range(0, 9).map(func(y: int) -> int: return NodeKey.cell(x, y, z))


static func _demos(t: TestRun) -> void:
	for type: String in ["mech_bearing", "mech_piston"]:
		for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			var part := RotationParts.place(type, Vector3(2, 2, 2), n)
			var s := RotationParts.shape_of(part)
			t.check(s.dir == -n and (s.ends[0][0] - s.centre).dot(n) > 0.2, "%s: faces what was clicked %s" % [type, n])
		var scene := PartDemo.scene_of(type)
		var site := MachineSite.new()
		site.loads[9] = scene.load
		var sim := RotationSim.new(scene.parts)
		var movers := Movers.new(sim, scene.parts, [], site)
		var signals := PartDemo.Signals.new()
		var most := 0.0
		for step in 3:
			scene.act.call(sim, signals, step)
			for i in 150:
				sim.update(1 / 60.0, signals)
				movers.update(1 / 60.0)
			most = maxf(most, movers.movers[0].pos)
		t.check(most > movers.movers[0].reach * 0.5 and movers.movers[0].pos < most * 0.7, "%s: the demo moves it out and back" % type)


## A whole house of 1,500 blocks on one bearing, with two people about.
static func _speed(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place_decor(RotationParts.json("mech_shaft", Vector3(0.25, 0.25, 0.25), Vector3.UP))
	var id := w.place_decor(RotationParts.json("mech_bearing", Vector3(0.25, 0.75, 0.25), Vector3.UP))
	var keys: Array[int] = []
	for y in range(2, 9):
		for x in range(-10, 11):
			for z in range(-10, 11):
				if y in [2, 8] or absi(x) == 10 or absi(z) == 10:
					keys.append(NodeKey.cell(x, y, z))
	for y in 2:
		for x in range(-10, 11, 5):
			for z in range(-10, 11, 5):
				if x != 0 or z != 0:
					keys.append(NodeKey.cell(x, y, z))
	w.place(keys, "iron")
	var at := Time.get_ticks_usec()
	var why := w.attach(id, keys.filter(func(k: int) -> bool: return NodeKey.cell_of(k).y >= 2))
	var attach_ms := (Time.get_ticks_usec() - at) / 1000.0
	var movers := Movers.new(RotationSim.new(w.decor), w.decor, [], w)
	var m := movers.movers[0]
	var bodies: Array[Vector3] = [Vector3(2, 1.5, 2), Vector3(5.7, 0, 5.7)]
	at = Time.get_ticks_usec()
	for i in 1000:
		movers._take_along(m, 0.0001, bodies)
	var move_us := (Time.get_ticks_usec() - at) / 1000.0
	at = Time.get_ticks_usec()
	for i in 10000:
		movers.update(1 / 60.0, bodies)
	var idle_us := (Time.get_ticks_usec() - at) / 10000.0
	print("PERF carried: %d blocks in %d boxes, attach %.1f ms, a frame %.0f us moving, %.1f us at rest" % [
			w.structure_of(id).nodes.size() if why == "" else 0, m.load.boxes.size() if m.load != null else 0, attach_ms, move_us, idle_us])
	t.check(why == "" and move_us < 1000 and idle_us < 50, "speed: a house on a bearing %s" % why)
