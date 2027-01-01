## Artheria: Architect. Ties the parts together: the building (file, world), what
## draws it, the tools and the UI. Every edit ends in changed().
##
## Keys: 0 to 9 open the built-in scenes (SCENE_KEYS), R yaw15 (Shift back), T/G pitch, V roll,
## C cutaway, Shift+PgUp/PgDn storey up/down while it is on, X makes an automatic doorway plain, F flip,
## arrows/PgUp/PgDn nudge, middle click copies a piece, Ctrl+Z/Y, WASD pan,
## Delete removes the selection or what is under the cursor, Esc goes back to Select,
## Tab hides and shows the panels, / searches the parts,
## Q/E rotate the camera, right/middle drag orbit, wheel zoom.
## Command line, after "--": --capture=<png> --scene=seed|yard|tavern|gatehouse|glasshouse|mill|traps|works|vault|arcane|pools|castle|temple|cranes|cistern|steam|hideout|towers|fortress|clocktower|
## features|roofkit|rotation|fourstory|garden|gallery|town --building=<file> --tab=<name> --find=<words> --segment=N --use=<ids>
## --zoom=N --walls-down --cutaway --rooms --trades --play --minimal-ui --demo-edit --capture-frames=N
class_name Main
extends Node3D

const WALLS_DOWN := 1.6  ## height of the cut, metres
const SCENE_KEYS := {KEY_0: "seed", KEY_1: "yard", KEY_2: "tavern", KEY_3: "gatehouse", KEY_4: "mill", KEY_5: "traps",
		KEY_6: "works", KEY_7: "vault", KEY_8: "pools", KEY_9: "castle"}

var file := BuildingExport.BuildingFile.new()
var world := file.world
var segment := 0  ## of the day: 0-7 day, 8-15 night
var walls_down := false

var camera := CameraRig.new()
var blocks := ChunkRenderer.new()
var props := PropRenderer.new()
var roofs := RoofRenderer.new()
var ground := TerrainRenderer.new()
var liquids := LiquidRenderer.new()
var pools := LivePools.new(self)
var ghost := Ghost.new()
var flames := Flames.new()
var day := DayRig.new()
var rooms := RoomView.new()
var picker := Picker.new()
var budget := Budget.new()
var machines := Machines.new(self)
var pawn := Pawn.new(self)
var doors := PlayDoors.new()
var player := Player.new(self)
var sites := SiteTools.new(self)
var liquid_tools := LiquidTools.new(self)
var stretching := StretchTool.new(self)
var weather := WeatherTools.new(self)
var select := SelectTool.new(self)
var wire_tool := WireTool.new(self)
var houses := HouseTool.new(self)
var attaching := AttachTool.new(self)
var towers := TowerTool.new(self)
var tools := BuildTools.new(self)
var reactions := ReactionView.new(self)
var cutaway := CutView.new(self)
var ui := BuilderUi.new(self)
var hidden: HiddenRoomTool  ## made in _ready: its switch goes into the UI
var moods: RoomMoods  ## the same

# What the decor nodes were made for; entries are replaced, never changed.
var _decor: Array = []
var _links: Array = []
var _structures: Array = []
var _selected: Rooms.Room


func _ready() -> void:
	for node: Node in [day, blocks, props, roofs, ground, liquids, pools, ghost, camera, flames, rooms, machines, pawn, doors, player,
			sites, weather, liquid_tools, attaching, towers, stretching, select, wire_tool, houses, tools, reactions, cutaway, ui]:
		add_child(node)
	hidden = HiddenRoomTool.new(rooms, ui.room_panel)
	hidden.edited.connect(changed)
	hidden.covers_changed.connect(machines.apply_cut)
	add_child(hidden)
	moods = RoomMoods.new(rooms, ui.room_panel, player)
	moods.edited.connect(changed)
	add_child(moods)
	picker.sync(world)
	picker.heed(cutaway.cut)
	rooms.cut = cutaway.cut
	cutaway.moved.connect(_apply_cutaway)
	cutaway.room_changed.connect(rooms.redraw)
	ui.room_panel.room_selected.connect(_room_selected)

	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1) if arg.contains("=") else ""
	segment = posmod(int(args.get("--segment", "0")), Stations.SEGMENTS_PER_DAY)
	day.set_segment(segment, true)
	walls_down = args.has("--walls-down")
	RenderingServer.global_shader_parameter_set("cut_y", minf(cut(), 1e6))
	rooms.hide_above = cut()
	hidden.set_cut(cut())
	if args.has("--cutaway"):
		ui.view.switch("cutaway", true)
	if args.has("--rooms"):
		ui.view.switch("rooms", true)
	if args.has("--trades"):
		ui.open_pawn(true)
		ui.trades_button.button_pressed = true
	if args.has("--tab"):
		ui.tab = args["--tab"]
		if args.has("--find"):
			ui.find(args["--find"])
		ui.rebuild_tools()
	if args.has("--building"):
		open_path(args["--building"])
	else:
		open_scene(args.get("--scene", "seed"))
	if args.has("--demo-edit"):
		_demo_edit()
	for id: String in args.get("--use", "").split(",", false):  # pull these levers
		machines.use(int(id))
	if args.has("--zoom"):
		camera.dist = float(args["--zoom"])
		camera.look()
	if args.has("--minimal-ui"):
		ui.go_minimal()
	if args.has("--play"):
		player.play()
	if args.has("--capture"):
		_capture(args["--capture"], int(args.get("--capture-frames", "36")))


# ---------- after an edit ----------
## Bring everything drawn or worked out in line with the world. Each part only
## redoes what changed. Call after every edit, undo and load.
func changed() -> void:
	budget.sync(world)  # before blocks: that clears the list of changed chunks
	liquids.sync(world)
	blocks.sync(world, cut())
	roofs.sync(world, walls_down)
	weather.view.sync(world.weathering)
	ground.sync(world.terrain)
	ground.settle_trees()
	if not _same(world.decor, _decor) or not _same(world.links, _links) or not _same(world.structures, _structures):
		_decor = world.decor.duplicate()
		_links = world.links.duplicate()
		_structures = world.structures.duplicate()
		props.sync(world)
		picker.sync(world)
		flames.sync(world)
		machines.sync()
	else:
		machines.turning.feel(world)  # wind and water may have changed
	picker.use(world)
	reactions.sync()
	if player.playing:
		make_solid()
	sites.forget_structure()
	select.prune()
	pawn.forget_ways()
	rooms.refresh(world)
	hidden.setup(world, machines.sim, machines.movers)
	moods.setup(world)
	moods.view.apply_cut(cutaway.cut)
	ui.refresh_stats()
	ui.refresh_segment()
	ui.trade_panel.refresh()


func set_details(on: bool) -> void:
	ChunkRenderer.set_textures(on)
	Surfaces.set_textures(on)
	PropRenderer.set_textures(on)
	machines.view.set_textures(on)
	machines.piping.set_textures(on)
	ground.set_textures(on)
	blocks.trims = on
	changed()


static func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if not is_same(a[i], b[i]):
			return false
	return true


## Colliders for the player.
func make_solid() -> void:
	blocks.make_solid()
	roofs.make_solid()
	ground.make_solid()
	props.make_solid()


func say(text: String) -> void:
	ui.hint.text = text
	ui.hint.tooltip_text = PartInfo.in_lines(text, 90)  # the dock shows its first lines


## A path or a window calls for an opening and there is none: tell the reason.
func say_why_not() -> void:
	if not world.react_notes.is_empty():
		say("No opening here: %s." % world.react_notes[0].to_lower())


func undo() -> void:
	if world.undo():
		changed()


func redo() -> void:
	if world.redo():
		changed()


## Height above which nothing is drawn or clicked; INF with the walls up.
func cut() -> float:
	return WALLS_DOWN if walls_down else INF


func set_walls_down(on: bool) -> void:
	walls_down = on
	RenderingServer.global_shader_parameter_set("cut_y", minf(cut(), 1e6))
	machines.apply_cut()
	rooms.hide_above = cut()
	hidden.set_cut(cut())
	changed()
	cutaway.update()


## Meshes ask in their shader; these are asked here.
func _apply_cutaway() -> void:
	machines.apply_cut()
	flames.apply_cut(cutaway.cut)
	moods.view.apply_cut(cutaway.cut)


# Only a click: after an edit the selected room is selected again.
func _room_selected(room: Rooms.Room) -> void:
	if room != null and RoomPanel.same_room(_selected, [room] as Array[Rooms.Room]) == null:
		cutaway.go_to(room)
	_selected = room


func is_night() -> bool:
	return segment >= Stations.SEGMENTS_PER_DAY / 2


func advance_segment() -> void:
	segment = posmod(segment + 1, Stations.SEGMENTS_PER_DAY)
	day.set_segment(segment)
	flames.light_up(segment, machines.sim, cutaway.cut)
	pawn.note_input()
	pawn.seek()
	ui.refresh_segment()


func bounds_of(keys: Array) -> AABB:
	var all := AABB(Vector3.ZERO, Vector3.ONE * 8)
	for i in keys.size():
		all = world.box_of(keys[i]) if i == 0 else all.merge(world.box_of(keys[i]))
	return all


# ---------- opening and saving ----------
## view: camera properties to set.
func open(building: BuildingExport.BuildingFile, view := {}) -> void:
	player.stop(false)
	player.start = Player.START
	file = building
	file.world.react = world.react
	world = file.world
	for key: String in view:
		camera.set(key, view[key])
	camera.look()
	tools.cancel()
	changed()
	pawn.seek()


func open_scene(name: String) -> void:
	if Scenes.FIXTURES.has(name):
		_open_file(Scenes.make(name))
		return
	if name == "gatehouse":
		pawn.put(Vector3(-4, 0, 3))
	elif name == "mill":
		segment = 2  # the pawn's turn in the treadwheel
		pawn.put(Vector3(9, 0, 4))
	elif name == "traps":
		pawn.put(Vector3(-8, 0, 5))
	elif name == "works":
		pawn.put(Vector3(-3, 0, 6))
	elif name == "watermill":
		pawn.put(Vector3(2, 0, 5))
	elif name == "vault":
		pawn.put(Vector3(-7, 0, 5))
	elif name == "arcane":
		pawn.put(Vector3(-4, 0, 3))
	elif name == "castle":
		pawn.put(Vector3(-7, 0, 8))
	elif name == "cranes":
		pawn.put(Vector3(-4, 0, 6.5))
	elif name == "steam":
		pawn.put(Vector3(-3, 0, 4))
	elif name == "clocktower":
		pawn.put(Vector3(-1, 0, 6))
	elif name in ["workshop", "bakery"]:
		pawn.put(Vector3(-2, 0, 4))
	elif name == "hideout":
		pawn.put(Vector3(-2.5, 1.5, -2.5))
	open(Scenes.make(name), Scenes.VIEWS.get(name, Scenes.VIEWS.seed))
	if name == "gatehouse":
		player.start = Vector3(-1.5, 0.1, 1.8)  # outside, by the left lever
		ui.tab = "Machines"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Click both levers to raise the gate. Or press Play and use E.")
	elif name == "mill":
		player.start = Vector3(4.5, 0.1, 4)
		ui.tab = "Machines"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Click the lever to stop the millstone. Point at any part to read its speed and power.")
	elif name == "traps":
		player.start = Vector3(-9, 2.55, 0)
		ui.tab = "Machines"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play and walk to the chest at the far end (D). Hits are counted here.")
	elif name == "works":
		player.start = Vector3(-6.5, 0.05, 0.25)
		ui.tab = "Machines"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play and walk right (D), past the blades, the crusher and the saws. The plate lets the boulder go.")
	elif name == "castle":
		player.start = Vector3(0.25, 1.55, 6.5)
		ui.tab = "Machines"
		ui.group.Machines = "Moving"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Advance the day to night: the bridge goes up and the gate comes down. In Play, the levers by the tower (E) call the lift.")
	elif name == "bakery":
		player.start = Vector3(-1, 0.05, 3)
		ui.tab = "Machines"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play: the grain is ground, mixed with water and carried to the cask on the right.")
	elif name == "clocktower":
		player.start = Vector3(-3, 0.05, 6)
		ui.tab = "Machines"
		ui.group.Machines = "Clockwork"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play. Step on the left plate, walk through the tripwire, turn the hourglass over (E), and open the sluice on the right with its crank.")
	elif name == "steam":
		player.start = Vector3(3, 0.05, 4.5)
		ui.tab = "Machines"
		ui.group.Machines = "Sources"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play. The left boilers feed themselves. The right one has no pump: in two minutes it whistles, then bursts.")
	elif name == "cranes":
		player.start = Vector3(0.25, 0.05, 6.5)
		ui.tab = "Machines"
		ui.group.Machines = "Moving"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Each lever sets one worker going. From the left: lower the rope, raise it, swing the boom left, swing it right.")
	elif name == "workshop":
		player.start = Vector3(1.5, 0.05, 3)
		ui.tab = "Machines"
		ui.group.Machines = "Rotation"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Click a lever to stop its machine. Point at a part to read its speed and power.")
	elif name == "watermill":
		player.start = Vector3(0, 0.1, 5)
		ui.tab = "Machines"
		ui.group.Machines = "Sources"
		tools.pick(BuildTools.Kind.PART, "mech_sail")
		ui.rebuild_tools()
		say("Click the windmill's hub to add an arm, or its sails to make the arms longer. Shift+click takes a sail off.")
	elif name == "hideout":
		player.start = Vector3(0, 1.55, 2.8)
		ui.tab = "Machines"
		ui.group.Machines = "Moving"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play. The lever by the bookcase (E) slides it aside, the one by the door raises the bridge.")
	elif name == "arcane":
		player.start = Vector3(-3.75, 0.05, 0.5)
		ui.tab = "Power"
		ui.group.Power = "Supply"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Click the crank a few times to fill the crystal. Then press Play and step on the glyph plate by the chest.")
	elif name == "vault":
		player.start = Vector3(-6, 0.05, 1)
		ui.tab = "Power"
		ui.group.Power = "Wiring"
		tools.pick(BuildTools.Kind.USE, "use")
		ui.rebuild_tools()
		say("Press Play and walk right (D). The lever on the wall cuts the power (E). Point at a part to read its network.")


func open_empty() -> void:
	open(BuildingExport.BuildingFile.new(), {target = Vector3(0, 1, 0), dist = 24.0})


func open_path(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		say("Load failed: %s" % error_string(FileAccess.get_open_error()))
		return
	var building := BuildingExport.parse(text)
	if building.error != "":
		say("Load failed: %s" % building.error)
		return
	_open_file(building)


func _open_file(building: BuildingExport.BuildingFile) -> void:
	world = building.world
	var box := bounds_of(world.all_nodes())
	open(building, {target = box.get_center(), dist = maxf(14, box.size.length() * 0.85)})


func _write(path: String, text: String) -> bool:
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out != null and out.store_string(text):
		return true
	say("Could not write %s: %s" % [path, error_string(FileAccess.get_open_error())])
	return false


func save_world(path: String) -> void:
	if _write(path, JsonText.stringify(world.serialize(), "  ")):
		say("Saved %s" % path)


func export_building(path: String, game: String) -> bool:
	var problem := BuildingExport.problem(file)
	if problem != "":
		say("Export failed: %s" % problem)
		return false
	if not _write(path, BuildingExport.export_text(file)):
		return false
	say("Exported for %s: %s.%s" % [game, path, sites.export_note()])
	return true


# ---------- input ----------
func _unhandled_input(e: InputEvent) -> void:
	pawn.note_input()
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_TAB:
		ui.show_panels(not ui.panels.visible)
		return
	if player.playing:
		if e is InputEventKey:
			player.take(e)
		else:
			camera.take(e)
		return
	if e is InputEventMouseButton and e.pressed:
		get_viewport().gui_release_focus()  # out of the search box, so the keys move the camera again
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE and e.pressed \
			and tools.copy_piece(e.position):
		return
	if camera.take(e):
		return
	if e is InputEventKey and e.pressed:
		if e.ctrl_pressed:
			match e.keycode:
				KEY_Z: undo()
				KEY_Y: redo()
			return
		if e.keycode == KEY_SLASH:
			ui.start_search()
			get_viewport().set_input_as_handled()
			return
		if e.keycode == KEY_C:
			ui.view.switch("cutaway", not cutaway.on)
			return
		if cutaway.on and e.shift_pressed and e.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			if not cutaway.climb(1 if e.keycode == KEY_PAGEUP else -1):
				say("No storey further %s." % ("up" if e.keycode == KEY_PAGEUP else "down"))
			return
		if SCENE_KEYS.has(e.keycode):
			open_scene(SCENE_KEYS[e.keycode])
			return
	tools.take(e)


func _process(delta: float) -> void:
	if not player.playing and camera.fly(delta):
		pawn.note_input()


# ---------- captures ----------
func _demo_edit() -> void:
	tools.place(BuilderOps.wall_run_keys(12, -4, 12, 6, 0, 6, true))
	world.place_decor(BuilderOps.decor_json("table", Vector3(7.5, 0, -1), 0))
	changed()
	var keys := BuilderOps.wall_run_keys(-16, 14, -8, 14, 0, 6, true)
	var boxes: Array[AABB] = []
	boxes.assign(keys.map(world.box_of))
	ghost.show_boxes(boxes, BuilderOps.placement_valid(world, keys))


func _capture(path: String, frames: int) -> void:
	var start := Time.get_ticks_msec()
	for i in frames:
		await RenderingServer.frame_post_draw
	print("PERF scene=%s chunks=%d meshTris=%d drawCalls=%d prims=%d frameMs=%.2f rebuildMs=%.2f cells=%d walls=%d pieces=%d decor=%d cost=%d" % [
			file.name, blocks.chunk_count(), blocks.triangles,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			(Time.get_ticks_msec() - start) / float(frames), blocks.rebuild_ms, world.cells.size(), world.walls.size(),
			world.pieces.size(), world.decor.size(), BuilderOps.cost(world)])
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	print("CAPTURE saved %s %dx%d" % [path, image.get_width(), image.get_height()])
	get_tree().quit()
