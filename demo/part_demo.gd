class_name PartDemo
extends PanelContainer
## The little animated scene shown while a key is held over a rotating part:
## real parts and the real RotationSim in a small viewport, with a line that
## changes as the scene goes through its steps.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const STEP_SECONDS := 2.5

var _type := ""
var _sim: RotationSim
var _view: RotationView
var _mech: MechTraps
var _heads := TrapHeads.new()
var _workshop: Workshop
var _working := WorkView.new()
var _engines := EngineView.new()
var _benches := Node3D.new()
var _movers: Movers
var _moved := MoverView.new()
var _water := MeshInstance3D.new()
var _cranes: Cranes
var _hoisted := CraneView.new()
var _crew := WorkerView.new()
var _clock: Clockwork
var _clock_view := ClockView.new()
var _feet: Array = []  ## of someone who steps on a treadle
var _start_drop := 0.0  ## a crane's rope at the first step, or 0
var _signals := Signals.new()
var _lines: Array = []
var _step := -1
var _time := 0.0
var _act := Callable()
var _title := Label.new()
var _text := Label.new()
var _viewport := SubViewport.new()
var _camera := Camera3D.new()


## Stands in for LogicSim: the demo switches parts itself.
class Signals:
	var version := 0
	var on := {}
	func signal_of(id: int) -> bool: return on.get(id, false)
	func set_sensor(id: int, v: bool) -> void: put(id, v)
	func put(id: int, v: bool) -> void:
		on[id] = v
		version += 1


func _ready() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	add_child(box)
	_title.add_theme_font_size_override("font_size", 16)
	box.add_child(_title)
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(340, 210)
	frame.stretch = true
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(frame)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	frame.add_child(_viewport)
	_text.custom_minimum_size = Vector2(340, 40)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 13)
	box.add_child(_text)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_viewport.add_child(_camera)
	_viewport.add_child(_heads)
	_viewport.add_child(_moved)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(Liquids.SKINS[0].color, 0.6)
	blue.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.material_override = blue
	_water.mesh = BoxMesh.new()
	_viewport.add_child(_water)
	_viewport.add_child(_hoisted)
	_viewport.add_child(_clock_view)
	_viewport.add_child(_crew)
	_viewport.add_child(_benches)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.9, 0)
	sun.light_energy = 1.5
	_viewport.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.10, 0.13, 0.15)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.7
	_viewport.add_child(world)


## Show the demo of a part. False when it has none.
func open(type: String) -> bool:
	if type == _type and visible: return true
	if not RotationParts.is_part(type): return false
	_type = type
	var scene := scene_of(type)
	var decor: Array = scene.parts
	_signals = Signals.new()
	_sim = RotationSim.new(decor, scene.get("links", []))
	if _view: _view.queue_free()
	_view = RotationView.new()
	_viewport.add_child(_view)
	_view.rebuild(_sim, decor, scene.get("links", []))
	_lines = scene.lines
	_act = scene.get("act", Callable())
	var box := RotationParts.bounds_of(decor[0])
	for d: Dictionary in decor: box = box.merge(RotationParts.bounds_of(d))
	var water: AABB = scene.get("water", AABB())
	_water.visible = water.has_volume()
	_water.mesh.size = water.size
	_water.position = water.get_center()
	_mech = MechTraps.new(_sim)
	for t in _mech.traps:
		t.reach = scene.get("reach", t.reach)
		box = box.merge(MechTraps.swept(t))
	_heads.rebuild(_mech)
	for child in _benches.get_children():
		child.queue_free()
	_working.clear()
	_engines.clear()
	for i in _sim.ids.size():
		if _sim.shapes[i].kind == RotationParts.Kind.ENGINE:
			var stand := Node3D.new()
			stand.position = _sim.shapes[i].centre + Vector3.DOWN * _sim.shapes[i].size.y / 2
			_benches.add_child(stand)
			_engines.build(stand, _sim.ids[i], _sim.shapes[i])
	_workshop = Workshop.new(_sim)
	for job in _workshop.jobs:
		var bench := Node3D.new()
		bench.position = job.shape.centre + Vector3.DOWN * job.shape.size.y / 2
		_benches.add_child(bench)
		_working.build(bench, job)
	var site: MachineSite = null
	if scene.has("load"):
		site = MachineSite.new()
		site.loads[scene.on] = scene.load
	_feet = []
	_clock = Clockwork.new(_sim, decor)
	_clock_view.rebuild(_clock, _sim, decor)
	for p in _clock.pieces:
		match p.kind:
			RotationParts.Kind.TREADLE: box = box.merge(Clockwork.plate_box(p.shape))
			RotationParts.Kind.WEIGHT: box = box.expand(Clockwork.weight_foot(p.shape) + Vector3.DOWN * p.reach)
			RotationParts.Kind.BELL, RotationParts.Kind.ESCAPEMENT: box = box.expand(p.shape.centre + Vector3.DOWN * 0.8)
	_movers = Movers.new(_sim, decor, scene.get("links", []), site)
	for mover in _movers.movers:
		if mover.load != null:
			for step in 5:
				box = box.merge(Movers.pose(mover, mover.reach * step / 4) * mover.load.bounds)
		elif mover.shape.kind == RotationParts.Kind.WINCH:
			box = box.expand(mover.shape.centre + Vector3.UP * 1.6)
		elif mover.shape.kind == RotationParts.Kind.HANGING_WEIGHT:
			box = box.merge(Movers.stone_box(mover.shape, mover.reach))
		else:
			box = box.merge(Movers.rest_box(mover.shape)).expand(mover.shape.centre + Vector3.UP * 2.5)
	_moved.rebuild(_movers, decor, false, true)
	_cranes = Cranes.new(_sim, decor, scene.get("links", []))
	_start_drop = scene.get("drop", 0.0)
	for c in _cranes.cranes:
		box = box.expand(c.foot + Vector3.UP * (Cranes.TOP + 0.3))
	_hoisted.rebuild(_cranes)
	_crew.rebuild(_sim, decor)
	var turned := Basis.from_euler(Vector3(-0.45, 0.6, 0))
	_camera.transform = Transform3D(turned, box.get_center() + turned.z * 12)
	var seen := Transform3D(turned.inverse(), Vector3.ZERO) * box
	_camera.size = maxf(seen.size.y, seen.size.x * 210.0 / 340) * 0.95
	_title.text = RotationParts.PARTS[type].name
	_time = 0.0
	_step = -1
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	visible = true
	return true


func close() -> void:
	if not visible: return
	visible = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not visible: return
	_time += delta
	var step := int(_time / STEP_SECONDS) % _lines.size()
	if step != _step:
		_step = step
		if step == 0 and _start_drop > 0:
			_cranes.reset()
			_cranes.cranes[0].drop = _start_drop
		_text.text = _lines[step]
		if _act.is_valid(): _act.call(_sim, _signals, step)
		_step_clockwork(step)
	_sim.update(delta, _signals)
	_clock.update(delta, _feet, [], _signals)
	_view.refresh()
	_clock_view.refresh()
	_mech.update(delta)
	_heads.refresh()
	_workshop.update()
	_working.refresh()
	_engines.refresh(_sim)
	_movers.update(delta)
	_moved.refresh()
	_cranes.update(delta)
	_hoisted.refresh()
	_crew.refresh()


## What a visitor does in the demos of parts that wait for one.
func _step_clockwork(step: int) -> void:
	for p in _clock.pieces:
		match p.kind:
			RotationParts.Kind.TREADLE: _feet = [Clockwork.plate_box(p.shape).get_center()] if step == 0 else []
			RotationParts.Kind.WEIGHT:
				if step == 0: _clock.use(p.id)
			RotationParts.Kind.SLUICE:
				if step == 0: p.pos = 0


# ---------- scenes ----------
static func _part(id: int, type: String, cell: Vector3, dir: Vector3, extra := {}) -> Dictionary:
	var d := RotationParts.json(type, cell * 0.5, dir)
	d.id = id
	d.merge(extra)
	return d


## parts, links, one caption per step, and what happens at each step.
## Sources in a demo are cranks: a windmill would dwarf the part being shown.
static func scene_of(type: String) -> Dictionary:
	var wind := func(sim: RotationSim, _s: Signals, _i: int) -> void: sim.use(1)
	var crank := _part(1, "mech_crank", Vector3.ZERO, -X)
	# A crank geared down to half its speed, which a gearshift can reverse.
	var slow := [_part(1, "mech_crank", Vector3(-3, 1, -1), -X), _part(2, "mech_gearshift", Vector3(-2, 1, -1), X),
			_part(3, "mech_cog", Vector3(-1, 1, -1), X), _part(4, "mech_large_cog", Vector3(-1, 0, 0), X)]
	var there_and_back := func(sim: RotationSim, s: Signals, i: int) -> void:
		s.put(2, i == 2)
		sim.use(1)
	# Two cranks that help each other, for machines that one can't turn.
	var both := func(sim: RotationSim, _s: Signals, _i: int) -> void:
		sim.use(1)
		sim.use(2)
	var from_above := [_part(1, "mech_crank", Vector3(1, 3.5, 1), Y), _part(2, "mech_crank", Vector3(-1, 3.5, -1), Y),
			_part(3, "mech_cog", Vector3(1, 2.5, 1), Y), _part(4, "mech_large_cog", Vector3(0, 2.5, 0), Y),
			_part(5, "mech_shaft", Vector3(0, 1.5, 0), Y), _part(6, "mech_cog", Vector3(-1, 2.5, -1), Y)]
	match RotationParts.PARTS[type].kind:
		RotationParts.Kind.CRANK:
			return {"parts": [crank, _part(2, "mech_shaft", X, X), _part(3, "mech_cog", X * 2, X)],
				"lines": ["Use a crank and it turns for %d seconds." % int(RotationParts.CRANK_SECONDS),
					"It gives little power. Gear it down to drive a machine.", "Adjust turns it the other way."],
				"act": func(sim: RotationSim, _s: Signals, i: int) -> void: if i == 0: sim.use(1)}
		RotationParts.Kind.WORKER:
			return {"parts": [RotationParts.json(type, Vector3.ZERO, -X).merged({"id": 1}), _part(2, "mech_shaft", Vector3(1, 0.5, 0.5), X),
					_part(3, "mech_large_cog", Vector3(2, 0.5, 0.5), X)],
				"links": [MachineSite.LogicLink.new(90, 1, "")],
				"lines": ["A worker turns a crank, as strong as you but without a break.",
					"Link a lever to them and they work only while it is on.", "On a treadwheel they walk inside it, with twice the power."],
				"act": func(_sim: RotationSim, s: Signals, i: int) -> void: s.put(1, i != 1)}
		RotationParts.Kind.ENGINE:
			return {"parts": [_part(1, type, Vector3.ZERO, Z), _part(2, "mech_shaft", -Z, Z), _part(3, "mech_large_cog", Z * -2, Z)],
				"links": [MachineSite.LogicLink.new(90, 1, "")],
				"lines": ["Click the side of a boiler with it. The boiler needs water, and a firebox or lava under it.",
					"It gives more than two windmills. Link a lever and it runs only while that is on.",
					"In Play it uses water and timber. Pipe water in, or the boiler runs dry and bursts."],
				"act": func(_sim: RotationSim, s: Signals, i: int) -> void: s.put(1, i != 1)}
		RotationParts.Kind.WALKER:
			var wheel := _part(1, "mech_treadwheel", Vector3.ZERO, Z)
			return {"parts": [wheel, RotationParts.place("mech_worker", Vector3.ZERO, Z, 0, wheel).merged({"id": 2}),
					_part(3, "mech_shaft", Vector3(0, 0, -1.5), Z), _part(4, "mech_large_cog", Vector3(0, 0, -2.5), Z)],
				"lines": ["A worker in a treadwheel keeps it turning.", "Link a lever to them and they walk only while it is on."]}
		RotationParts.Kind.CRANE:
			var crane := _part(1, type, Vector3(0, 1.5, 0), X, {"boom": 2.0})
			var parts := [crane, MachineCatalog.part_json("mech_crate", Vector3(2, 0, 0), 0).merged({"id": 2})]
			var links := []
			for i in 3:
				var n: Vector3 = [-X, X, Z][i]
				parts.append(RotationParts.place("mech_worker", Vector3.UP * 1.25 + n * 0.75, n, 0, crane).merged({"id": i + 3}))
				links.append(MachineSite.LogicLink.new(90, i + 3, ""))
			return {"parts": parts, "links": links, "drop": 2.9,
				"lines": ["Turn one axle and the rope comes down. The tongs grab the crate they land on.", "Turned the other way it goes up.",
					"The axle across it swings the boom.", "The tongs let go where the crate lands.", "Link a lever to the crane and the tongs follow its signal instead."],
				"act": func(_sim: RotationSim, s: Signals, i: int) -> void:
					for k in 3:
						s.put(k + 3, k == [0, 1, 2, 0, 0][i])}
		RotationParts.Kind.TREADWHEEL:
			return {"parts": [_part(1, type, Vector3.ZERO, Z), _part(2, "mech_shaft", Vector3(0, 0, -1.5), Z),
					_part(3, "mech_large_cog", Vector3(0, 0, -2.5), Z)],
				"lines": ["Empty, a treadwheel stands still.", "It turns while you or a pawn walks inside.",
					"Slow, but with twice the power of a crank."],
				"act": func(sim: RotationSim, _s: Signals, i: int) -> void: sim.set_worked(1, i > 0)}
		RotationParts.Kind.WINDMILL:
			return {"parts": [_part(1, type, Vector3.ZERO, -X), _part(2, "mech_shaft", X * 2, X), _part(3, "mech_shaft", X * 3, X)],
				"lines": ["Put it on an outside wall. Its axle comes out on the inside.",
					"Eight more metres up it turns half as fast again. A wall in front takes the wind away.",
					"In a normal wind it drives two millstones."]}
		RotationParts.Kind.HUB, RotationParts.Kind.SAIL:
			var hub := _part(1, "mech_hub", Vector3.ZERO, -X)
			for i in 12: hub = RotationParts.with_sail(hub, i >= 8)
			return {"parts": [hub, _part(2, "mech_shaft", X * 2, X), _part(3, "mech_shaft", X * 3, X)],
				"lines": ["Put a hub on an outside wall, then pick Sail.", "Click the hub for another arm, up to eight.",
					"Click a sail to make the arms longer, up to four sails.", "Each sail adds 12 power."]}
		RotationParts.Kind.WATER_WHEEL, RotationParts.Kind.LARGE_WATER_WHEEL:
			var large := type == "mech_large_water_wheel"
			var r := 1.75 if large else 0.75
			var deep := 1.0 if large else 0.5
			return {"parts": [_part(1, type, Vector3.ZERO, Z), _part(2, "mech_shaft", Z * (1.5 if large else 1.0), Z)],
				"water": AABB(Vector3(-r - 0.5, -r, -deep / 2), Vector3(r * 2 + 1, 0.42, deep)),
				"lines": ["Liquid under the wheel turns it at half power. Keep the axle dry.",
					"Liquid falling on one side gives full power and decides which way it turns.",
					"As high on both sides, it stands still. Lava pushes a little less."]}
		RotationParts.Kind.SPEED_GAUGE, RotationParts.Kind.LOAD_GAUGE:
			return {"parts": [crank, _part(2, "mech_shaft", X, X), _part(3, type, X * 2, X), _part(4, "mech_shaft", X * 3, X),
					_part(5, "mech_saw", X * 4, X)],
				"lines": ["It sits on a shaft like any other piece and passes rotation on."]
					+ (["The needle shows how fast the shaft turns."] if type == "mech_speed_gauge"
					else ["The needle shows how much of the power is in use.", "In the red the network is overloaded and stops."]),
				"act": wind}
		RotationParts.Kind.SHAFT:
			return {"parts": [crank, _part(2, type, X, X), _part(3, type, X * 2, X), _part(4, type, X * 3, X)],
				"lines": ["Shafts pass rotation along a straight line.", "Click the end of one to carry it on."], "act": wind}
		RotationParts.Kind.COG:
			return {"parts": [crank, _part(2, type, X, X), _part(3, type, Vector3(1, 1, 0), X), _part(4, type, Vector3(1, 2, 0), X)],
				"lines": ["Cogs side by side mesh.", "Each one turns the opposite way to the next."], "act": wind}
		RotationParts.Kind.LARGE_COG:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_cog", Vector3(1, 1, 1), X), _part(4, "mech_shaft", Vector3(2, 1, 1), X)],
				"lines": ["Click the rim to place a small cog on the diagonal.",
					"The small cog turns twice as fast, so what it drives needs twice the power.",
					"Driven the other way round, it halves the speed."], "act": wind}
		RotationParts.Kind.GEARBOX:
			return {"parts": [crank, _part(2, type, X, Z), _part(3, "mech_shaft", Vector3(1, 1, 0), Y), _part(4, "mech_shaft", Vector3(1, -1, 0), Y),
					_part(5, "mech_shaft", X * 2, X)],
				"lines": ["A gearbox takes rotation round a corner.", "The far side turns the other way.", "R chooses which two faces stay closed."], "act": wind}
		RotationParts.Kind.PULLEY:
			return {"parts": [crank, _part(2, type, X, X), _part(3, type, Vector3(1, 3, 3), X), _part(4, "mech_shaft", Vector3(2, 3, 3), X)],
				"links": [MachineSite.LogicLink.new(2, 3, "belt")],
				"lines": ["Drag with Link from one pulley to another to stretch a belt.",
					"Both turn the same way at the same speed, up to %d m apart." % int(RotationParts.MAX_BELT)], "act": wind}
		RotationParts.Kind.CLUTCH:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_cog", X * 2, X)],
				"lines": ["Without a signal, a clutch passes rotation on.", "With a signal, the far side stops."],
				"act": func(sim: RotationSim, s: Signals, i: int) -> void:
					sim.use(1)
					s.put(2, i == 1)}
		RotationParts.Kind.GEARSHIFT:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_cog", X * 2, X)],
				"lines": ["Without a signal, rotation passes straight through.", "With a signal, the far side turns the other way."],
				"act": func(sim: RotationSim, s: Signals, i: int) -> void:
					sim.use(1)
					s.put(2, i == 1)}
		RotationParts.Kind.SENSOR:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["While its shaft turns, the sensor sends a signal.", "Link it to a gate, door or light.",
					"Adjust sets the lowest speed that counts."], "act": wind}
		RotationParts.Kind.TREADLE:
			var gate := MachineCatalog.part_json("mech_portcullis", Vector3(1, -3.5, 0), 0)
			gate.id = 3
			return {"parts": [_part(1, type, X, -X), _part(2, "mech_winch", X * 2, X, {"inv": true}), gate],
				"links": [MachineSite.LogicLink.new(2, 3, "rope")],
				"lines": ["Step on the plate and its shaft makes three turns.", "Step off and it turns back.",
					"With a winch on its shaft it opens a gate for as long as you stand there. A crate works too."]}
		RotationParts.Kind.WEIGHT:
			return {"parts": [_part(1, type, Vector3.ZERO, X, {"rise": 2.0}), _part(2, "mech_shaft", X, X), _part(3, "mech_cog", X * 2, X), _part(4, "mech_crank", X * 3, X)],
				"lines": ["Let go, the weight falls and turns the shaft, once a metre.", "A linked tripwire or plate lets go of it for you.",
					"Turn the shaft to wind it up again. Leaving Play does that too."],
				"act": func(sim: RotationSim, _s: Signals, i: int) -> void: if i == 2: sim.use(4)}
		RotationParts.Kind.BELL:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["The bell swings from its shaft and rings once a turn.", "A crank rings it by hand, a windmill all day.",
					"Behind an escapement it strikes the time."], "act": wind}
		RotationParts.Kind.HOURGLASS:
			return {"parts": [crank, _part(2, type, X, X, {"time": 5.0}), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["Half a turn of its shaft turns the glass over. A catch holds it while the sand runs.",
					"When the sand has run out it sends a signal. Link it to a gate.", "In Play you can turn it over by hand."], "act": wind}
		RotationParts.Kind.WATER_CLOCK:
			return {"parts": [_part(1, type, Vector3.ZERO, X), _part(2, "mech_shaft", X * 1.5, X), _part(3, "mech_cog", X * 2.5, X)],
				"lines": ["As the water runs out, the float sinks and turns the shaft.", "Slow and steady: four turns a minute.",
					"In Play it runs dry. Join a pipe with water, or fill it by hand."]}
		RotationParts.Kind.RATCHET:
			return {"parts": [_part(1, "mech_crank", Vector3.ZERO, -X, {"inv": true}), _part(2, "mech_gearshift", X, X), _part(3, type, X * 2, X), _part(4, "mech_cog", X * 3, X)],
				"lines": ["Turned one way, the pawl catches and the far side turns too.", "Turned the other way it clicks over the teeth.",
					"Put one behind a crank, and what you wound up stays up."],
				"act": func(sim: RotationSim, s: Signals, i: int) -> void:
					sim.use(1)
					s.put(2, i == 1)}
		RotationParts.Kind.COUNTERWEIGHT:
			var gate := MachineCatalog.part_json("mech_portcullis", Vector3(1.5, -3.5, 0), 0)
			gate.id = 5
			return {"parts": [crank, _part(2, "mech_gearshift", X, X), _part(3, type, X * 2, X), _part(4, "mech_winch", X * 3, X, {"inv": true}), gate],
				"links": [MachineSite.LogicLink.new(4, 5, "rope")],
				"lines": ["On the shaft of a winch, bridge or lift, the lever takes over part of the load.",
					"A hand crank can raise a drawbridge with one.", "It is no help to saws or mills."], "act": there_and_back}
		RotationParts.Kind.CAM:
			return {"parts": [crank, _part(2, type, X, X, {"lobes": 2.0}), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["Each lobe lifts the follower, and the signal is on while it is up.", "Adjust sets one to four lobes.",
					"Link it to traps or lights and a slow shaft runs a programme."], "act": wind}
		RotationParts.Kind.ROD:
			var pushed := MovingLoad.new()
			for i in 2:
				pushed.add(Transform3D(Basis.IDENTITY, Vector3(0.5, 0, 0.5 + i * 0.5)), Vector3(0.5, 0.5, 0.48), RotationView.STONE if i else RotationView.CLOTH)
			return {"parts": [_part(1, "mech_crank", X * 3, X), _part(2, "mech_crank", -X, -X, {"inv": true}), _part(3, "mech_shaft", Vector3.ZERO, X),
					_part(9, type, X, X), _part(5, "mech_shaft", X * 2, X)], "load": pushed, "on": 9,
				"lines": ["The crank pin pushes the rod out and pulls it back, once a turn.", "Attach your own blocks to its plate.",
					"The shaft only turns one way, so a windmill can drive it."], "act": both}
		RotationParts.Kind.ESCAPEMENT:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_large_cog", X * 2, X)],
				"lines": ["Drive the side behind it and the pendulum swings.", "Each beat lets the front go on by an eighth of a turn.",
					"Drive it faster and the front keeps the same time."], "act": wind}
		RotationParts.Kind.GOVERNOR:
			return {"parts": [_part(1, "mech_crank", Vector3(0, -1, 0), Vector3.DOWN, {"rpm": 32.0}), _part(2, "mech_shaft", Vector3.ZERO, Y), _part(3, type, Y, Y), _part(4, "mech_cog", Y * 2, Y)],
				"lines": ["The faster it turns, the further the balls fly out.", "At the set speed they hold the shaft back.",
					"Put one behind a windmill and what it drives never runs too fast."], "act": wind}
		RotationParts.Kind.BLOCK:
			var gate := MachineCatalog.part_json("mech_portcullis", Vector3(2.5, -3.5, 0), 0)
			gate.id = 5
			return {"parts": [crank, _part(2, "mech_gearshift", X, X), _part(3, "mech_winch", X * 2, X, {"inv": true}), _part(4, type, Vector3(5, 3, 0), X), gate],
				"links": [MachineSite.LogicLink.new(3, 4, "rope"), MachineSite.LogicLink.new(4, 5, "rope")],
				"lines": ["Link the winch to the block and the block to the portcullis.", "The gate rises half as fast, for half the power.",
					"The rope can go over several."], "act": there_and_back}
		RotationParts.Kind.SLUICE:
			return {"parts": [_part(1, "mech_crank", Vector3(0, 1, 0), -X, {"rpm": 12.0}), _part(2, type, X, X)],
				"water": AABB(Vector3(-0.6, -0.8, -1.4), Vector3(2.2, 0.8, 1.6)),
				"lines": ["Two turns of its shaft raise the board.", "In Play, water runs through the wall to the lower side.",
					"Fill a channel with it, and a water wheel in there turns."], "act": wind}
		RotationParts.Kind.DYNAMO:
			return {"parts": [crank, _part(2, type, X, X)],
				"lines": ["A dynamo makes electric power while it turns, more the faster it goes.",
					"Drag cables with Link from it to batteries, relays, shock floors and turrets.",
					"A windmill turns one that runs six shock floors."], "act": wind}
		RotationParts.Kind.WINCH:
			var gate := MachineCatalog.part_json("mech_portcullis", Vector3(1, -3.5, 0), 0)
			gate.id = 3
			return {"parts": [crank, _part(2, "mech_gearshift", X, X), _part(4, type, X * 2, X, {"inv": true}), gate],
				"links": [MachineSite.LogicLink.new(4, 3, "rope")],
				"lines": ["Drag a rope with Link from a winch to a portcullis.", "One metre a turn, and it stays where the shaft stops.",
					"Turned the other way it comes down, but never on someone."], "act": there_and_back}
		RotationParts.Kind.HANGING_WEIGHT:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X), _part(4, "mech_large_cog", X * 3, X)],
				"lines": ["Use it to let the stone go. It turns the shaft as it drops.", "Use it again to stop it, or link a lever to it.",
					"Turn the shaft the other way and it is wound up again."],
				"act": func(sim: RotationSim, _s: Signals, i: int) -> void:
					if i == 2: sim.use(1)
					if i != 1 and sim.is_on(2) == (i == 2): sim.use(2)}
		RotationParts.Kind.BRIDGE:
			return {"parts": slow + [_part(9, type, Vector3.ZERO, X)],
				"lines": ["Turning its shaft raises the bridge.", "Turned the other way it comes down.", "It waits while someone is on it or under it."],
				"act": there_and_back}
		RotationParts.Kind.LIFT:
			return {"parts": slow + [_part(9, type, Vector3.ZERO, X)],
				"lines": ["Turning its shaft raises the platform, and you with it.", "Adjust sets how high. It stops under a ceiling.",
					"Turned the other way it comes down."], "act": there_and_back}
		RotationParts.Kind.PUMP:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["Join a pipe or cask under it and one on top.", "While it turns it lifts what is below: water, lava, acid, grain or ore.",
					"Either way round. Turn it faster and it lifts more."], "act": wind}
		RotationParts.Kind.HOSE:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X)],
				"lines": ["Hang it over a basin, with a pipe or cask on top.", "Turned one way it drains the basin, the other way it fills it.",
					"Put a gearshift before it, and a signal floods the room."], "act": wind}
		RotationParts.Kind.CONVEYOR:
			return {"parts": [crank, _part(2, type, X, X), _part(3, type, X + Vector3.BACK, X), _part(4, type, X + Vector3.BACK * 2, X),
						_part(5, type, X + Vector3.FORWARD, X)],
				"lines": ["Belts in a row turn as one. Any of them can take the shaft.", "They carry grain and ore from a cask behind to one in front, two metres a turn.",
					"Turn the shaft the other way and they run back."], "act": wind}
		RotationParts.Kind.SAWMILL:
			return {"parts": [crank, _part(2, "mech_crank", X * 3, X, {"inv": true}), _part(3, type, X * 1.5, X)],
				"lines": ["A saw bench cuts a timber in two every %d turns." % int(Workshop.TURNS[RotationParts.Kind.SAWMILL]),
					"One crank is too weak for it. Two will do.", "Its shaft runs through, so benches can stand in a row."], "act": both}
		RotationParts.Kind.PRESS:
			return {"parts": from_above + [_part(9, type, Vector3(0, -1, 0), Y)],
				"lines": ["Drive a press from above. The hammer falls once a turn.",
					"Three blows make a plate out of ore.", "It needs a lot of power: a windmill turns two."], "act": both}
		RotationParts.Kind.MIXER:
			return {"parts": from_above + [_part(9, type, Vector3(0, -0.5, 0), Y)],
				"lines": ["Drive a mixer from above.", "The paddles stir flour and water into dough. %d turns make a batch."
					% int(Workshop.TURNS[RotationParts.Kind.MIXER])], "act": both}
		RotationParts.Kind.BEARING, RotationParts.Kind.PISTON:
			var turns: bool = type == "mech_bearing"
			var carried := MovingLoad.new()
			for i in 4:
				carried.add(Transform3D(Basis.IDENTITY, Vector3(0.5, 0, i * 0.5)), Vector3(0.5, 0.5, 0.48),
						RotationView.STONE if i % 2 else RotationView.CLOTH)
			return {"parts": slow + [_part(9, type, Vector3.ZERO, X, {} if turns else {"rise": 1.0})], "load": carried, "on": 9,
				"lines": ["Attach your own blocks to its face, and they %s as one piece." % ("turn" if turns else "slide"),
					"Adjust sets how far. It waits for whoever is in the way." if turns else "Adjust sets how far. Whoever stands on them rides along.",
					"Turned the other way they come back."], "act": there_and_back}
		RotationParts.Kind.SAW:
			return {"parts": [crank, _part(2, type, X, X), _part(3, type, X * 2, X), _part(4, "mech_shaft", X * 3, X)],
				"lines": ["A saw cuts whoever touches it while it turns.", "It passes rotation on, so saws can sit in a row."], "act": wind}
		RotationParts.Kind.BLADE:
			return {"parts": [crank, _part(2, type, X, X), _part(3, "mech_shaft", X * 2, X)], "reach": 2.0,
				"lines": ["The blade swings across its axle, once there and back a turn.",
					"It hangs down to just above the floor, 3.5 m at most.", "A clutch before it stops it where it is."], "act": wind}
		RotationParts.Kind.CRUSHER:
			return {"parts": [_part(1, "mech_crank", Vector3(0, 1.5, 0), Y), _part(2, type, Vector3.ZERO, Y)], "reach": 1.5,
				"lines": ["Drive a crusher from above. It slams down once a turn.", "Which way it is turned makes no difference."],
				"act": wind}
		RotationParts.Kind.RAM:
			return {"parts": [_part(1, "mech_crank", Vector3.ZERO, -X, {"inv": true}), _part(2, type, X, X)], "reach": 2.5,
				"lines": ["The wall moves half a metre a turn, 3 m at most.", "It crushes what is caught between it and something solid.",
					"Reverse it to pull it back, for example with a gearshift."], "act": wind}
		RotationParts.Kind.BOULDER:
			return {"parts": [crank, _part(2, type, X * 2, X)], "reach": 4.0,
				"lines": ["While its shaft turns, the boulder is hauled back and held.", "Then the shaft stops.",
					"The boulder rolls until it meets a wall, 20 m at most."],
				"act": func(sim: RotationSim, _s: Signals, i: int) -> void: if i == 0: sim.use(1)}
		_:
			return {"parts": [_part(1, "mech_crank", Vector3(2, 4.5, 2), Y), _part(2, "mech_cog", Vector3(2, 3.5, 2), Y),
					_part(3, "mech_large_cog", Vector3(1, 3.5, 1), Y), _part(4, "mech_cog", Vector3(1, 2.5, 1), Y),
					_part(5, "mech_large_cog", Vector3(0, 2.5, 0), Y), _part(6, "mech_shaft", Vector3(0, 1.5, 0), Y),
					_part(7, type, Vector3.ZERO, Y)],
				"lines": ["Drive a millstone from above.", "The faster it turns, the more it grinds and the more power it needs.",
					"A crank can only manage it geared down, as here."], "act": wind}
