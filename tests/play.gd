## Plays the builder with simulated clicks and keys, in the real scene:
## godot --headless --fixed-fps 60 --path . -s tests/play.gd
extends SceneTree

const Kind := BuildTools.Kind
const FOLDER := "user://test-blueprints"

var t := TestRun.new()
var m: Main


func _initialize() -> void:
	OS.add_logger(t)
	await process_frame  # headless sets its own size first
	root.size = Vector2i(1280, 720)
	m = load("res://demo/main.tscn").instantiate()
	m.sites.blueprints = BlueprintFolder.new(FOLDER)
	_clear_folder()
	m.sites.blueprints.items.clear()
	root.add_child(m)
	await _frames(2)
	for part: Callable in [_opens, _builds, _edits, _furnishes, _shapes_ground, _reacts, _hangs_windows, _roofs_and_blueprints, _machines,
			_pawn, _plays, _saves]:
		await part.call()
	m.free()
	_clear_folder()
	OS.remove_logger(t)
	print("\n%d passed, %d failed" % [t.passed, t.failed])
	quit(0 if t.failed == 0 and t.passed > 0 else 1)


func _clear_folder() -> void:
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))


# ---------- hands ----------
func _frames(n := 1) -> void:
	for i in n:
		await process_frame


func _move(screen: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = screen
	e.global_position = screen
	Input.parse_input_event(e)
	await _frames()


func _button(screen: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = screen
	e.global_position = screen
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	await _frames()


## Where a point in the world is on screen. Points under the UI can't be clicked.
func _at(p: Vector3) -> Vector2:
	return m.camera.unproject_position(p)


func _click(p: Vector3) -> void:
	await _drag(p, p)


func _drag(from: Vector3, to: Vector3) -> void:
	await _move(_at(from))
	await _button(_at(from), true)
	await _move(_at(to))
	await _button(_at(to), false)


func _key(key: Key, ctrl := false) -> void:
	await _hold(key, true, ctrl)
	await _hold(key, false, ctrl)


func _hold(key: Key, pressed: bool, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.ctrl_pressed = ctrl
	e.pressed = pressed
	Input.parse_input_event(e)
	await _frames()


func _empty(look := {}) -> void:
	m.open_empty()
	m.camera.pitch = 0.9
	m.camera.yaw = 0.0
	for key: String in look:
		m.camera.set(key, look[key])
	m.camera.look()
	m.tools.mat = "stone"
	m.tools.yaw_steps = 0
	m.tools.thin = true
	m.tools.height = 3


# ---------- checks ----------
func _opens() -> void:
	for name: String in ["seed", "yard", "tavern", "gatehouse", "features", "roofkit", "rotation"]:
		m.open_scene(name)
		await _frames(2)
		t.check(m.blocks.triangles > 0 and m.world.dirty_chunks.is_empty(), "%s: opens and is drawn" % name)
	m.set_walls_down(true)
	m.camera.yaw = 0.7
	m.camera.pitch = 0.62
	m.open_scene("seed")
	await _frames(2)
	t.check(m.tools.hit_at(_at(Vector3(1, 0.5, 1))).key == NodeKey.cell(2, 0, 2), "walls down: the floor can be clicked")
	m.set_walls_down(false)
	t.check(m.tools.hit_at(_at(Vector3(1, 0.5, 1))).key != NodeKey.cell(2, 0, 2), "walls up: the roof is in the way")


func _builds() -> void:
	_empty()
	m.tools.pick(Kind.WALL, "wall")
	await _drag(Vector3(1, 0, 0), Vector3(5, 0, 0))
	t.check(m.world.walls.size() == 8 * 6, "wall: a 4 m drag is 48 walls")
	t.check(m.blocks.triangles == 12 + 2 * 8, "wall: drawn as one box with a footing on both sides")
	m.set_details(false)
	t.check(m.blocks.triangles == 12, "wall: Textures off takes the footing away")
	m.set_details(true)
	await _key(KEY_Z, true)
	t.check(m.world.walls.is_empty() and m.blocks.chunk_count() == 0, "Ctrl+Z takes the wall away")
	await _key(KEY_Y, true)
	t.check(m.world.walls.size() == 48, "Ctrl+Y brings it back")

	_empty()
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	t.check(m.world.walls.size() == 4 * 48 and m.world.cells.size() == 64, "room: four walls and a floor")

	_empty()
	m.tools.pick(Kind.STAMP, "b1")
	await _click(Vector3(3, 0, 0.1))
	t.check(m.world.cells.size() == 8, "stamp: a 1 m block is 8 cells")
	m.tools.pick(Kind.STAMP, "b05")
	await _click(Vector3(0.2, 0, 0.2))
	await _click(Vector3(0.2, 0.2, 0.5))  # the side that faces the camera
	t.check(m.world.cells.size() == 10 and m.world.cells.has(NodeKey.cell(0, 0, 1)),
			"stamp: a click on a block's side builds against that side")

	_empty()
	m.tools.pick(Kind.PIECE, "floor")
	await _click(Vector3(1, 0, 1))
	var p: BuildWorld.PieceNode = m.world.pieces.values()[0]
	t.check(absf(p.box.position.y) < 1e-4 and p.pos.is_equal_approx(Vector3(1, 0.1, 1)), "piece: rests on the ground")
	await _key(KEY_R)
	m.tools.nudge = Vector3(0, 1, 0)
	await _click(Vector3(-3, 0, 1))
	t.check(m.world.pieces.size() == 1, "piece: one that hangs in the air falls")
	m.tools.pick(Kind.WALL, "wall")
	await _move(_at(Vector3(1, 0.2, 1)))
	await _button(_at(Vector3(1, 0.2, 1)), true, MOUSE_BUTTON_MIDDLE)
	await _button(_at(Vector3(1, 0.2, 1)), false, MOUSE_BUTTON_MIDDLE)
	t.check(m.tools.kind == Kind.PIECE and m.tools.id == "floor" and m.tools.yaw_steps == 0,
			"middle click takes over a piece")


func _edits() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	m.tools.height = 1
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	var wall := NodeKey.wall(0, 0, -4, 0)
	var side := m.world.box_of(wall).get_center() + Vector3(0, 0, 0.075)
	m.tools.pick(Kind.PAINT, "paint")
	m.tools.mat = "brick"
	await _click(side)
	t.check(m.world.walls[wall].paint0 == Catalog.materials["brick"].color, "paint: the wall under the cursor")
	m.tools.pick(Kind.REPLACE, "replace")
	await _click(side)
	t.check(m.world.walls[wall].mat == "brick", "replace: new material")
	m.tools.pick(Kind.CARVE, "carve")
	var before := m.world.walls.size()
	await _click(side)
	t.check(not m.world.walls.has(wall) and m.world.walls.size() == before - 1, "carve: takes one wall away")
	await _key(KEY_Z, true)
	t.check(m.world.walls.has(wall), "carve: undone")


func _furnishes() -> void:
	_empty()
	m.tools.height = 2  # low enough to look over the front wall
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	m.tools.pick(Kind.DECOR, "table")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.decor.size() == 1 and DecorShape.pos_of(m.world.decor[0]).is_equal_approx(Vector3.ZERO),
			"decor: a table on the floor")
	m.tools.pick(Kind.DECOR, "mug")
	await _click(Vector3(0.2, 0.78, 0.1))
	t.check(m.world.decor.size() == 2 and absf(m.world.decor[1].pos.y - DecorShape.bounds(m.world.decor[0]).end.y) < 1e-3,
			"decor: a mug on the table")
	m.tools.pick(Kind.DECOR, "torch")
	await _click(Vector3(1, 1.5, -1.925))
	var torch: Dictionary = m.world.decor[-1]
	t.check(torch.type == "torch" and absf(torch.pos.z + 1.925) < 1e-3 and absf(torch.yaw) < 1e-6,
			"decor: a torch hangs flat on the wall and faces the room")
	m.tools.pick(Kind.DECOR, "bed")
	await _click(Vector3(1, 1.5, -1.925))
	t.check(m.world.decor.size() == 3, "decor: no bed on a wall")
	m.tools.pick(Kind.CARVE, "carve")
	await _click(Vector3(0.2, 0.85, 0.1))
	t.check(m.world.decor.size() == 2, "carve: takes decor away")


func _shapes_ground() -> void:
	_empty()
	m.tools.pick(Kind.TERRAIN, "raise")
	await _move(_at(Vector3.ZERO))
	await _button(_at(Vector3.ZERO), true)
	await _frames(40)
	await _button(_at(Vector3.ZERO), false)
	var high := m.world.terrain.height_at(0, 0)
	t.check(high > 0.5 and not m.world.in_terrain_stroke(), "terrain: holding the button raises the ground")
	t.check(m.world.terrain.dirty.is_empty(), "terrain: redrawn")
	await _key(KEY_Z, true)
	t.check(m.world.terrain.is_level(), "terrain: a stroke is one undo step")
	m.tools.pick(Kind.CELLAR, "cellar")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	t.check(m.world.terrain.height_at(0, 0) < -2.9 and not m.world.cells.is_empty(), "cellar: dug and lined")
	m.tools.pick(Kind.FOUNDATION, "foundation")
	await _drag(Vector3(4, 0, -2), Vector3(6, 0, 0))
	t.check(m.world.cells.has(NodeKey.cell(9, 0, -2)), "foundation: filled up")


## Paint a path up to a house by hand, then X, undo and the switch.
func _hangs_windows() -> void:
	_empty({"yaw": 0.0, "pitch": 0.35})
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-3, 0, -4), Vector3(3, 0, -1))
	var walls := m.world.walls.size()
	m.tools.pick(Kind.PIECE, "windowFrame")
	m.tools.mat = "wood"
	var left := Vector3(-0.5, 1.75, -0.95)
	var right := Vector3(0.6, 1.75, -0.95)
	await _move(_at(left))
	t.check(m.ghost._boxes.visible and m.world.walls.size() == walls, "windows: the ghost shows it in the wall")
	await _click(left)
	t.check(m.world.walls.size() == walls - 4 and m.world.pieces.size() == 1, "windows: a click cuts and hangs it")
	t.check(m.reactions.get_child_count() == 3, "windows: the wall slides open")
	await _click(right)
	t.check(m.world.joined.size() == 2, "windows: a second one beside it joins")
	await _frames(40)
	m.tools.pick(Kind.PAINT, "paint")
	await _move(_at(left))
	t.check(m.ui.hint.text.contains("became one"), "windows: pointing tells about X")
	await _key(KEY_X)
	t.check(m.world.joined.is_empty() and m.world.pieces.size() == 2 and m.reactions.get_child_count() == 1,
			"windows: X parts them, and no wall moves")
	await _key(KEY_X)
	t.check(m.world.joined.size() == 2, "windows: X joins them again")
	m.tools.pick(Kind.PIECE, "windowFrame")
	await _click(Vector3(-2, 0.4, -0.95))
	t.check(m.world.pieces.values().any(func(p: BuildWorld.PieceNode) -> bool: return p.def_id == "doorOpen"),
			"windows: one at the floor becomes a door")
	for i in 3:
		await _key(KEY_Z, true)
	t.check(m.world.joined.size() == 2 and m.world.pieces.size() == 2, "windows: undo steps back through it")


func _reacts() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -4), Vector3(2, 0, -1))
	var walls := m.world.walls.size()
	m.tools.pick(Kind.TERRAIN, "paint4")
	m.sites.brush_size = 1.2
	await _move(_at(Vector3(0, 0, 5)))
	await _button(_at(Vector3(0, 0, 5)), true)
	for i in 60:
		await _move(_at(Vector3(0, 0, 5 - i * 0.1)))
	await _frames(8)
	t.check(m.reactions._shown.size() == 1 and m.world.walls.size() == walls, "react: an outline shows the coming doorway")
	await _button(_at(Vector3(0, 0, -1)), false)
	t.check(m.world.reactions.size() == 1 and m.world.walls.size() < walls, "react: letting go opens it")
	t.check(m.world.dirty_chunks.is_empty() and m.reactions.get_child_count() == 3, "react: drawn, and the halves slide apart")
	await _frames(40)
	t.check(m.reactions.get_child_count() == 1, "react: the move ends")
	m.sites.brush_size = 3.0

	var door := Vector3(0, 1.5, -1)
	await _move(_at(door))
	t.check(m.ui.hint.text.contains("X makes it plain"), "react: pointing at it tells about X")
	await _key(KEY_X)
	t.check(m.world.walls.size() == walls and m.world.pieces.is_empty(), "react: X puts the wall back")
	await _key(KEY_X)
	t.check(m.world.walls.size() < walls, "react: X again lets it react")
	await _key(KEY_Z, true)
	await _key(KEY_Z, true)
	t.check(m.world.reactions.size() == 1 and not m.world.reactions[0].plain, "react: each X is one undo step")

	m.camera.yaw = 0.0
	m.camera.look()
	m.player.toggle()
	m.player.position = Vector3(0, 0.1, 1.5)
	await _frames(5)
	await _hold(KEY_W, true)
	await _frames(70)
	await _hold(KEY_W, false)
	t.check(m.player.position.z < -1.5 and m.player.is_on_floor(), "react: the player walks in through the door")
	await _key(KEY_ESCAPE)
	m.reactions.set_reacting(false)
	m.open_empty()
	t.check(not m.world.react, "react: the switch holds for the next building")
	m.reactions.set_reacting(true)


func _roofs_and_blueprints() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 1))
	m.tools.pick(Kind.ROOF, "gable")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.roof_defs().size() == 1 and m.world.roof_defs()[0].along_x, "roof: one click covers the house")
	t.check(m.roofs.mesh != null, "roof: drawn")
	m.tools.pick(Kind.COPY, "copy")
	await _click(Vector3(0, 4, -0.5))  # on the roof
	t.check(m.tools.kind == Kind.BLUEPRINT and FileAccess.file_exists(FOLDER + "/Untitled.blueprint.json")
			or m.tools.id == "building", "copy: kept as a file and in hand")
	var walls := m.world.walls.size()
	await _key(KEY_R)
	await _click(Vector3(5, 0, 0))
	t.check(m.world.walls.size() == 2 * walls and m.world.roof_defs().size() == 2, "blueprint: placed with its roof")
	t.check(not m.world.roof_defs()[1].along_x, "blueprint: R turned it")
	await _key(KEY_Z, true)
	t.check(m.world.walls.size() == walls, "blueprint: one undo step")


func _machines() -> void:
	m.open_scene("gatehouse")
	await _frames(2)
	var ids := {}
	for d: Dictionary in m.world.decor:
		ids[d.type + str(ids.has(d.type)) if ids.has(d.type) else d.type] = d.id
	var gate: int = ids.mech_portcullis
	t.check(m.machines.sim.openness(gate) == 0 and m.pawn != null, "gatehouse: starts shut")
	for id: int in [ids.logic_lever, ids.logic_levertrue]:
		await _click(DecorShape.bounds(m.world.decor_by_id(id)).get_center())
	await _frames(150)
	t.check(m.machines.sim.openness(gate) == 1, "gatehouse: both levers raise the gate")
	t.check(not m.flames._flames[0].quad.visible, "gatehouse: torches are out by day")
	for i in 8:
		m.advance_segment()
	await _frames(20)
	t.check(m.flames._flames[0].quad.visible, "gatehouse: torches burn at night")
	m.segment = 0

	_empty()
	m.tools.pick(Kind.STAMP, "b2")
	await _click(Vector3(0, 0, 0))
	m.tools.pick(Kind.PART, "logic_lever")
	await _click(Vector3(-0.5, 1, 1))
	m.tools.pick(Kind.PART, "logic_not")
	await _click(Vector3(0.5, 1, 1))
	t.check(m.world.decor.size() == 2, "machines: parts go on a wall")
	await _click(Vector3(0.5, 1, 1.1))
	t.check(m.world.decor.size() == 2, "machines: not on top of each other")
	var a := DecorShape.bounds(m.world.decor[0]).get_center()
	var b := DecorShape.bounds(m.world.decor[1]).get_center()
	m.tools.pick(Kind.LINK, "link")
	await _drag(a, b)
	t.check(m.world.links.size() == 1 and m.world.links[0].from == m.world.decor[0].id, "link: dragged from part to part")
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(b)
	t.check(m.world.decor[1].get("inv") == true, "adjust: a gate is inverted")


## Frames until the pawn has found its way and walked it. Headless frames take no
## time, its search on another thread does.
func _arrival() -> void:
	for i in 3000:
		if m.pawn._search != null:
			OS.delay_msec(1)
		await _frames()
		if i > 60 and m.pawn._search == null and m.pawn._path.is_empty():
			return


func _pawn() -> void:
	m.segment = 0
	m.open_scene("seed")
	await _arrival()
	var stove: Dictionary = m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == "stove")[0]
	t.check(m.pawn._path.is_empty() and m.pawn.position.distance_to(DecorShape.pos_of(stove)) < 1.5,
			"pawn: walks to the stove")
	t.check(m.ui._status.text.contains("Pawn: at cook (stove)"), "pawn: the panel says so")
	m.segment = 2
	m.advance_segment()  # the forge, outside
	await _arrival()
	t.check(m.ui._status.text.contains("Pawn: at blacksmith (forge)"), "pawn: out of the door to the forge")
	m.segment = 0


func _plays() -> void:
	m.open_scene("seed")
	await _frames(2)
	var before := TestRun.canon(m.world.serialize())
	m.camera.yaw = PI  # looking along +z
	m.camera.look()
	m.player.toggle()
	await _frames(30)
	t.check(m.player.is_on_floor() and absf(m.player.position.y - 0.5) < 0.05, "play: stands on the floor")
	await _hold(KEY_D, true)
	await _frames(90)
	await _hold(KEY_D, false)
	t.check(m.player.position.x < -0.3 and m.player.position.x > -3.7, "play: furniture and walls stop the player")
	m.player.position = Vector3(-2.9, 0.55, 0)
	await _frames(5)
	await _key(KEY_E)
	t.check(m.player.held == "candle" and m.world.decor.size() == 12, "play: E picks up the candle")
	m.player.position = Vector3(0, 0.55, 1.5)
	await _frames(10)
	await _key(KEY_E)
	t.check(m.player.held == "" and m.world.decor.size() == 13, "play: E puts it down")
	m.player.position = Vector3(0, 0.55, 3)
	await _hold(KEY_W, true)
	await _frames(60)
	await _hold(KEY_W, false)
	t.check(m.player.position.z > 3.5 and m.player.position.z < 4, "play: a door leaf stops the player")
	m.player.position = Vector3(0, 0.55, 6)
	await _frames(30)
	t.check(m.player.is_on_floor() and absf(m.player.position.y) < 0.05, "play: stands on the ground outside")
	await _key(KEY_ESCAPE)
	t.check(not m.player.playing and TestRun.canon(m.world.serialize()) == before, "play: leaving puts everything back")


func _saves() -> void:
	const PATH := "user://test-save.json"
	m.open_scene("features")
	var before := TestRun.canon(m.world.serialize())
	m.save_world(PATH)
	m.open_empty()
	m.open_path(PATH)
	t.check(TestRun.canon(m.world.serialize()) == before, "save: loads the same")
	t.check(m.export_building(PATH, "Delver"), "export: written")
	var file := BuildingExport.parse(FileAccess.get_file_as_string(PATH))
	t.check(file.error == "" and file.world.roofs.size() == m.world.roofs.size(), "export: can be read")
	t.check(m.ui.hint.text.contains("below ground"), "export: warns about the cellar")
	m.open_path("user://no-such-file.json")
	t.check(m.ui.hint.text.begins_with("Load failed") and not m.world.mats.is_empty(), "load: a missing file changes nothing")
	DirAccess.remove_absolute(PATH)
