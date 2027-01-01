## Plays the builder with simulated clicks and keys, in the real scene:
## godot --headless --fixed-fps 60 --path . -s tests/play.gd
## Names after "--" play only those parts, such as: -- towers stretches
extends SceneTree

const Kind := BuildTools.Kind
const FOLDER := "user://test-blueprints"
const WINDOW := Vector2i(1672, 940)  ## high enough that the dock covers none of what is clicked
const PREFS := "user://test-ui.cfg"

var t := TestRun.new()
var m: Main


func _initialize() -> void:
	OS.add_logger(t)
	await process_frame  # headless sets its own size first
	root.size = WINDOW
	m = load("res://demo/main.tscn").instantiate()
	m.sites.blueprints = BlueprintFolder.new(FOLDER)
	_clear_folder()
	m.sites.blueprints.items.clear()
	DirAccess.remove_absolute(PREFS)
	m.ui.prefs = UiPrefs.new(PREFS)
	root.add_child(m)
	await _frames(2)
	for part: Callable in [_opens, _fits_the_window, _palette, _folds, _builds, _lays_floors, _floor_blocks, _edits, _selects, _stretches, _towers, _counterweight, _braces, _rooftops, _furnishes,
			_shapes_ground, _weathers, _reacts, _hangs_windows, _roofs_and_blueprints, _generates, _machines,
			_surfaces, _liquids, _rotating, _wind_and_water, _traps, _works, _vault, _arcane, _wires, _sets_parts, _hovers, _castle, _fortress,
			_hideout, _attaches, _flow, _steam, _crane_yard, _ready_made, _pawn, _rooms, _trades, _cutaway, _hidden_rooms, _moods,
			_plays, _opens_doors, _climbs, _budget, _saves]:
		var only := OS.get_cmdline_user_args()
		if not only.is_empty() and not part.get_method().trim_prefix("_") in only:
			continue
		await part.call()
	m.free()
	_clear_folder()
	DirAccess.remove_absolute(PREFS)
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
	for name: String in ["seed", "yard", "tavern", "gatehouse", "mill", "traps", "works", "vault", "arcane", "pools", "castle", "fortress", "cranes", "cistern", "steam", "hideout", "clocktower",
			"features", "roofkit", "rotation", "fourstory"]:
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


func _fits_the_window() -> void:
	var ui := m.ui
	var wide := []
	root.size = Vector2i(1152, 648)  # how the project opens
	for tab: String in BuilderUi.TABS:
		ui.tab = tab
		for group: String in BuilderUi.GROUPS.get(tab, [""]):
			ui.group[tab] = group
			ui.rebuild_tools()
			await _frames(2)
			if ui.dock.size.x > root.size.x:
				wide.append([tab, group])
	t.check(wide.is_empty(), "panels: every tab fits a 1152 px window %s" % [wide])
	t.check(ui.top_left.get_global_rect().end.x < ui.top_right.global_position.x, "panels: the top bar fits too")
	t.check(root.get_visible_rect().encloses(ui.budget.get_global_rect()), "panels: the budget meter is on screen")
	root.size = WINDOW
	ui.tab = "Furnish"
	ui.open_pawn(true)
	ui.trades_button.button_pressed = true
	ui.find("barrel")
	await _frames(3)
	t.check(ui._tool_buttons.size() >= 5 and ui._tool_buttons[0][0].text == "Barrel", "furnish: the search lists barrels from every group")
	t.check(ui.trade_panel.get_global_rect().end.y <= ui.dock.global_position.y, "furnish: the trades stay above the taller dock")
	ui.trades_button.button_pressed = false
	ui.open_pawn(false)
	ui.find("")
	await _frames(2)
	ui.group.merge({"Build": "Structure", "Furnish": "Tables & seats", "Machines": "Signals"}, true)
	ui.tab = "Build"
	ui.rebuild_tools()


func _tool_button(text: String) -> Button:
	for row: Array in m.ui._tool_buttons:
		if row[0].text == text:
			return row[0]
	return null


func _palette() -> void:
	var ui := m.ui
	_empty()
	var bare := []
	for tool: Array in ui._all_tools().values():
		if tool[0] in Thumbs.MODELS:
			if tool[0] == Kind.DECOR:
				continue
			ui._thumbs._pose(tool[0], tool[1])
			if ui._thumbs._holder.find_children("*", "GeometryInstance3D", true, false).is_empty() or ui._thumbs._camera.size > 40:
				bare.append(tool[1])
		elif not tool[0] == Kind.TERRAIN and not ToolIcons.SHAPES.has(tool[1]):
			bare.append(tool[1])
	t.check(bare.is_empty(), "palette: a picture for every tool %s" % [bare])

	ui.tab = "Build"
	await _key(KEY_SLASH)
	t.check(root.gui_get_focus_owner() == ui._find, "search: / goes to the box")
	ui.find("portcullis")
	await _frames(2)
	await _press_control(_tool_button("Portcullis"))
	t.check(m.tools.kind == Kind.PART and m.tools.id == "mech_portcullis" and ui.tab == "Build", "search: finds a machine from the Build tab")
	t.check(ui.open_tab() == "Machines", "search: and works as if its own tab were open")
	ui.find("wall")
	t.check(ui._tool_buttons[0][0].text == "Wall" and ui._tool_buttons[0][1] == Kind.WALL, "search: a tool by its whole name first")
	ui.find("a")
	t.check(ui._tool_buttons.size() == BuilderUi.FOUND, "search: shows no more than fits a glance")
	ui.find("qqq")
	t.check(ui._tool_buttons.is_empty(), "search: nothing found")
	ui.find("")
	await _frames(2)

	ui.tab = "Machines"
	ui.group.Machines = "Signals"
	ui.rebuild_tools()
	await _frames(2)
	var at := _tool_button("Lever").get_global_rect().get_center()
	await _button(at, true, MOUSE_BUTTON_RIGHT)
	await _button(at, false, MOUSE_BUTTON_RIGHT)
	t.check(ui.prefs.pinned == ["PART:logic_lever"] and not m.camera.orbiting, "favorites: a right click pins a part")
	ui.tab = BuilderUi.MINE
	ui.rebuild_tools()
	t.check(ui._tool_buttons.map(func(row: Array) -> String: return row[2]) == ["logic_lever", "mech_portcullis"], "favorites: pinned ones, then the last used")
	var kept := UiPrefs.new(PREFS)
	t.check(kept.pinned == ui.prefs.pinned and kept.recent == ui.prefs.recent, "favorites: kept for the next time")
	ui.prefs.pinned.append("BLUEPRINT:gone")
	ui.rebuild_tools()
	t.check(ui._tool_buttons.size() == 2, "favorites: a deleted blueprint is left out")
	ui.prefs.pinned.clear()
	for i in 20:
		ui.prefs.used("PIECE:%d" % i)
	t.check(ui.prefs.recent.size() == UiPrefs.RECENT and ui.prefs.recent[0] == "PIECE:19", "recent: the last twelve")
	ui.prefs.recent.clear()
	ui.tab = "Build"
	ui.rebuild_tools()


func _folds() -> void:
	var ui := m.ui
	_empty()
	await _frames(2)
	var one_line := ui.segment_panel.size.y
	await _press_control(ui._segment)
	await _frames(2)
	t.check(ui._status.is_visible_in_tree() and ui.segment_panel.size.y > one_line * 2, "pawn: a click on its line opens the panel")
	t.check(UiPrefs.new(PREFS).pawn_open, "pawn: and it stays that way")
	await _press_control(ui._segment)
	await _frames(2)
	t.check(not ui._status.is_visible_in_tree() and one_line < 50, "pawn: one line again (%s)" % one_line)
	var top := ui.dock_top()
	await _press_control(ui._fold)
	await _frames(2)
	t.check(ui.dock_top() > top + 100 and ui.hint.is_visible_in_tree() and ui.dock.get_global_rect().end.y <= root.size.y, "dock: folds down to its tabs and the hint")
	await _press_control(ui.dock.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Edit")[0])
	await _frames(2)
	t.check(ui.tab == "Edit" and is_equal_approx(ui.dock_top(), top), "dock: a tab opens it again")
	await _key(KEY_TAB)
	t.check(not ui.dock.is_visible_in_tree() and not ui.budget.is_visible_in_tree() and ui.dock_top() == root.size.y, "Tab: hides every panel")
	await _key(KEY_TAB)
	t.check(ui.dock.is_visible_in_tree(), "Tab: and shows them")
	t.check(not ui._perf.visible, "numbers: off until asked")
	await _view("numbers")
	t.check(ui._perf.visible and ui.prefs.numbers and not ui.budget.get_global_rect().intersects(ui._perf.get_global_rect()), "numbers: above the budget meter")
	await _view("numbers")
	await _view("walls")
	t.check(m.walls_down and ui.view.has_theme_stylebox_override("normal"), "view: the menu shows that something is hidden")
	await _view("cutaway")
	t.check(m.cutaway.on and not m.walls_down, "view: cutaway takes over from walls down")
	await _view("cutaway")
	t.check(not m.cutaway.on and not ui.view.has_theme_stylebox_override("normal"), "view: as usual again")
	ui.tab = "Build"
	ui.rebuild_tools()


func _builds() -> void:
	_empty()
	m.tools.pick(Kind.WALL, "wall")
	await _drag(Vector3(1, 0, 0), Vector3(5, 0, 0))
	t.check(m.world.walls.size() == 8 * 6, "wall: a 4 m drag is 48 walls")
	t.check(m.blocks.triangles == 12 + 2 * 8, "wall: drawn as one box with a footing on both sides")
	m.set_details(false)
	t.check(m.blocks.triangles == 12, "wall: Textures off takes the footing away")
	t.check(not Surfaces.textured and Surfaces.material.get_shader_parameter("textured") == 0.0, "surfaces: Textures off reaches machine parts")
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


func _lays_floors() -> void:
	_empty()
	m.tools.pick(Kind.FLOOR, "floor")
	await _drag(Vector3(-2, 0, -2), Vector3(3, 0, 1))
	t.check(m.world.cells.size() == 10 * 6 and m.world.cells.has(NodeKey.cell(-4, -1, -4)), "floor: a 5 x 3 m drag, flush with the ground")
	t.check(m.blocks.triangles <= 48, "floor: drawn as one surface (%d triangles)" % m.blocks.triangles)
	await _drag(Vector3(2, 0, 0), Vector3(5, 0, 1))
	t.check(m.world.cells.size() == 60 + 4 * 2, "floor: a drag from the floor extends it")
	await _key(KEY_Z, true)
	t.check(m.world.cells.size() == 60, "floor: one undo step takes the extension away")
	await _key(KEY_Z, true)
	t.check(m.world.cells.is_empty(), "floor: and one the whole floor")

	_empty()
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	var before := m.world.cells.size()
	m.tools.pick(Kind.FLOOR, "floor")
	await _drag(Vector3(-2, 3, -2), Vector3(2, 3, 2))
	t.check(m.world.cells.size() == before, "floor: 4 m of stone upstairs is refused")
	t.check(m.ui.hint.text.contains("would fall"), "floor: and the hint says why")
	m.tools.mat = "wood"
	await _drag(Vector3(-2, 3, -2), Vector3(2, 3, 2))
	t.check(m.world.cells.size() == before + 64 and m.world.cells.has(NodeKey.cell(0, 6, 0)), "floor: wood lies on the wall tops")


func _floor_blocks() -> void:
	_empty()
	m.tools.pick(Kind.FLOOR, "floorBlock2")
	await _click(Vector3(0.7, 0, 0.7))
	t.check(m.world.cells.size() == 16 and m.world.cells.has(NodeKey.cell(0, -1, 0)), "floor block: one click, flush with the ground")
	await _click(Vector3(2.7, 0, 0.7))
	t.check(m.world.cells.size() == 32 and m.world.cells.has(NodeKey.cell(4, -1, 0)), "floor block: the next joins up")
	await _click(Vector3(2.7, 0, 0.7))
	t.check(m.world.cells.size() == 32 and m.ui.hint.text.contains("already"), "floor block: not twice in one place")

	_empty()
	m.tools.pick(Kind.STAMP, "b2")
	await _click(Vector3(0, 0, 0))
	var before := m.world.cells.size()
	m.tools.pick(Kind.FLOOR, "floorBlock1")
	m.tools.mat = "wood"
	await _click(Vector3(0.3, 1.75, 1))
	t.check(m.world.cells.size() == before + 4 and m.world.cells.has(NodeKey.cell(0, 3, 2)), "floor block: carries on from a side")


func _edits() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	m.tools.height = 1
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	var wall := NodeKey.wall(0, 0, -4, 0)
	var side := m.world.box_of(wall).get_center() + Vector3(0, 0, 0.075)
	m.tools.pick(Kind.PAINT, "paint")
	m.ui.refresh_buttons()
	t.check(m.ui._rows.Color.visible and not m.ui._materials.visible, "paint: offers colours, not materials")
	m.tools.mat = "brick"
	m.ui._paints[m.ui.PAINTS.Blue].pressed.emit()
	await _click(side)
	t.check(m.world.walls[wall].paint0 == m.ui.PAINTS.Blue and m.world.walls[wall].mat != "brick", "paint: the wall under the cursor, not its material")
	m.tools.color = ""
	await _click(side)
	t.check(m.world.walls[wall].paint0 == null, "paint: comes off again")
	m.tools.pick(Kind.REPLACE, "replace")
	await _click(side)
	t.check(m.world.walls[wall].mat == "brick", "replace: new material")
	m.tools.pick(Kind.CARVE, "carve")
	var before := m.world.walls.size()
	await _click(side)
	t.check(not m.world.walls.has(wall) and m.world.walls.size() == before - 1, "carve: takes one wall away")
	await _key(KEY_Z, true)
	t.check(m.world.walls.has(wall), "carve: undone")


func _selects() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	m.tools.height = 1
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	m.tools.pick(Kind.DECOR, "table")
	await _click(Vector3(0, 0, 0))
	m.tools.pick(Kind.WALL, "wall")
	await _press_control(m.ui.dock.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Select")[0])
	t.check(m.tools.kind == Kind.SELECT and m.ui._selected.visible, "select: a button on every tab")
	var table: int = m.world.decor[0].id
	var walls := m.world.walls.size()
	var cells := m.world.cells.size()
	await _click(Vector3(0, 0.7, 0))
	t.check(m.select.ids.has(table) and m.select.count() == 1 and m.ui.hint.text.contains("table selected"), "select: a click takes the table")
	await _drag(Vector3(0, 0.7, 0), Vector3(1, 0.7, 0.5))
	t.check(DecorShape.pos_of(m.world.decor[0]).is_equal_approx(Vector3(1, 0, 0.5)) and m.select.ids.has(table), "select: dragging moves it")
	await _key(KEY_LEFT)
	t.check(DecorShape.pos_of(m.world.decor[0]).is_equal_approx(Vector3(0.5, 0, 0.5)), "select: so do the arrow keys")
	await _key(KEY_DELETE)
	t.check(m.world.decor.is_empty() and m.select.count() == 0, "select: Delete removes it")
	await _key(KEY_Z, true)
	t.check(m.world.decor.size() == 1, "select: Ctrl+Z brings it back")
	await _drag(Vector3(-3, 0, -3), Vector3(3, 0, 3))
	t.check(m.select.count() == walls + cells + 1, "select: a rectangle takes the hut")
	await _press_control(m.ui._selected.get_child(0))
	t.check(m.world.mats.is_empty() and m.world.decor.is_empty(), "select: the Delete button clears it")
	await _key(KEY_Z, true)
	t.check(m.world.walls.size() == walls, "select: in one undo step")
	var side := Vector3(0.2, 0.7, -1.925)
	await _click(side)
	var e := InputEventMouseButton.new()
	e.position = _at(side)
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.double_click = true
	Input.parse_input_event(e)
	await _frames()
	await _button(_at(side), false)
	t.check(m.select.keys.size() == 16, "select: a double-click takes the whole wall")
	await _press_control(m.ui._selected.get_child(2))
	t.check(m.select.keys.size() == walls + cells and m.select.ids.size() == 1, "select: Whole building")
	await _key(KEY_ESCAPE)
	t.check(m.select.count() == 0, "select: Esc lets go")
	m.tools.pick(Kind.PAINT, "paint")
	await _move(_at(side))
	await _key(KEY_DELETE)
	t.check(m.world.walls.size() == walls - 1, "delete key: works with any tool, on what is under the cursor")
	await _key(KEY_ESCAPE)
	t.check(m.tools.kind == Kind.SELECT, "Esc goes back to Select")


func _sets_parts() -> void:
	_empty()
	for x: float in [0, 2]:
		m.world.place_decor(MachineCatalog.part_json("trap_spikes", Vector3(x, 0, 0), 0))
	var lever := m.world.place_decor(MachineCatalog.part_json("logic_lever", Vector3(0, 0, 2), 0))
	m.changed()
	var panel := m.ui.part_panel
	m.tools.pick(Kind.SELECT, "select")
	m.ui.refresh_buttons()
	await _click(Vector3(0, 0, 0))
	t.check(panel.visible and panel.ids.size() == 1, "settings: clicking a part shows them")
	t.check(not panel.get_global_rect().intersects(m.ui.budget.get_global_rect()), "settings: clear of the budget meter")
	await _press_control(panel.find_child("hurt", true, false).get_child(3))
	t.check(m.world.decor[0].get("hurt") == 40.0 and panel.visible, "settings: + makes the spikes stronger")
	var shift := InputEventKey.new()
	shift.keycode = KEY_SHIFT
	shift.physical_keycode = KEY_SHIFT
	shift.pressed = true
	Input.parse_input_event(shift)
	await _click(Vector3(2, 0, 0))
	shift = shift.duplicate()
	shift.pressed = false
	Input.parse_input_event(shift)
	await _frames(2)
	t.check(panel.ids.size() == 2, "settings: two of a kind are set together")
	await _press_control(panel.find_child("time", true, false).get_child(1))
	t.check(m.world.decor[0].get("time") == 1.0 and m.world.decor[1].get("time") == 1.0, "settings: one click for both")
	await _key(KEY_Z, true)
	t.check(not m.world.decor[0].has("time") and not m.world.decor[1].has("time"), "settings: one undo step")
	m.select.clear()
	t.check(not panel.visible, "settings: gone with the selection")
	m.select.ids[lever] = true
	m.select._told()
	await _frames(2)
	await _press_control(panel.find_child("key", true, false).get_child(1))
	await _key(KEY_W)
	t.check(panel.waiting, "settings: a key that Play uses is refused")
	await _key(KEY_G)
	t.check(m.world.decor_by_id(lever).get("key") == "G" and not panel.waiting, "settings: a key for the lever")
	m.player.toggle()
	await _frames(2)
	await _key(KEY_G)
	t.check(m.machines.sim.signal_of(lever), "settings: the key pulls it in Play")
	t.check(not panel.visible, "settings: no panel in Play")
	m.player.stop()
	await _frames(2)
	t.check(not m.world.decor_by_id(lever).get("on", false), "settings: back as it was after Play")


func _towers() -> void:
	_empty({dist = 30.0})
	m.tools.pick(Kind.TOWER, "tower6")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.pieces.size() == 12 and m.world.pieces[1].size.y == 3, "tower: one click builds a ring")
	var front := Vector3(0, 1.5, 3)
	await _click(front)
	t.check(m.world.pieces.size() == 24 and RoundTower.centre_of(m.world.pieces[24]).is_equal_approx(Vector3(0, 3, 0)),
			"tower: a click on it adds a storey")
	m.tools.pick(Kind.TOWER, "Door")
	await _click(front)
	t.check(m.world.pieces[1].def_id == "round6Door", "tower: a door where the wall was clicked")
	m.pawn.put(Vector3(0, 0, 5))
	m.player.toggle()
	m.camera.yaw = 0  # looking along -z
	m.camera.look()
	m.player.position = Vector3(0, 0.55, 2.6)
	await _frames(5)
	await _hold(KEY_W, true)
	await _frames(60)
	await _hold(KEY_W, false)
	t.check(m.player.position.z < 1.5, "tower: the player walks in through the door (%.1f)" % m.player.position.z)
	await _key(KEY_ESCAPE)
	m.tools.pick(Kind.TOWER, "Door")
	await _click(front)
	t.check(m.world.pieces[1].def_id == "round6", "tower: another click closes it")
	m.tools.pick(Kind.TOWER, "corner4")
	await _key(KEY_R)
	m.tools.yaw_steps = 6
	await _click(Vector3(7, 0, 0))
	t.check(m.world.pieces.size() == 27 and absf(m.world.pieces[25].yaw - PI / 2) < 1e-4, "tower: a round corner, turned")


func _counterweight() -> void:
	_empty({dist = 24.0})
	m.ui.tab = "Build"
	m.ui.group["Build"] = "Castle"
	t.check(m.ui._tools().any(func(tool: Array) -> bool: return tool[1] == "grate"), "grate: is with the castle pieces")
	m.tools.pick(Kind.PIECE, "grate")
	await _click(Vector3(6, 0, 0))
	t.check(m.world.pieces.size() == 1 and m.world.pieces[1].def_id == "grate", "grate: placed with a click")
	var post := []
	for y in 12:
		post.append(NodeKey.cell(0, y, 0))
	m.world.place(post, "stone")
	m.changed()
	m.ui.tab = "Machines"
	m.tools.pick(Kind.PART, "mech_weight")
	await _click(Vector3(0.25, 5.25, 0.5))
	t.check(m.world.decor.size() == 1 and m.world.decor[0].type == "mech_weight", "weight: hung on a wall")
	var weight: Clockwork.Piece = m.machines.clock.pieces[0]
	await _hold(KEY_H, true)
	await _frames(3)
	t.check(m.machines.demo.visible, "weight: has a demo")
	await _hold(KEY_H, false)
	m.tools.pick(Kind.USE, "use")
	await _click(weight.shape.centre)
	await _frames(120)
	t.check(weight.pos > 0.4 and weight.reach > 3.5, "weight: Use lets it go (%.2f of %.2f)" % [weight.pos, weight.reach])


func _braces() -> void:
	_empty({dist = 24.0})
	m.world.place(Scenes._block_keys(Vector3i(-8, 0, -1), Vector3i(8, 14, 0)), "stone")
	m.world.place(Scenes._block_keys(Vector3i(8, 0, 9), Vector3i(9, 4, 10)), "stone")
	m.changed()
	m.camera.pitch = 0.5
	m.camera.look()
	m.tools.pick(Kind.PIECE, "buttress")
	await _click(Vector3(-1.9, 3.1, 0))
	var p := m.world.pieces[1]
	t.check(p.size.y == 3 and p.box.position.is_equal_approx(Vector3(-2.5, 0, 0)) and absf(p.box.end.z - 1.5) < 0.01, "buttress: from the floor to the click, its back to the wall %s" % p.box)
	m.tools.pick(Kind.PIECE, "arch4")
	await _click(Vector3(1.2, 5.1, 0))
	p = m.world.pieces[2]
	t.check(p.box.is_equal_approx(AABB(Vector3(1, 2, 0), Vector3(0.5, 3, 4))) and (p.at * Vector3(2, 0, 0)).z < 0.01, "arch: its top meets the wall at the click %s" % p.box)
	m.tools.yaw_steps = 6
	await _click(Vector3(4.25, 2, 4.75))
	p = m.world.pieces[3]
	t.check(absf(p.box.position.y - 2) < 0.01 and absf(p.box.end.z - 5) < 0.01 and absf(p.box.position.x - 4) < 0.01, "arch: or its foot stands on a pier %s" % p.box)


func _rooftops() -> void:
	_empty({dist = 24.0})
	m.world.place(BuilderOps.room_keys(-8, -6, 8, 6, 0, 6, false), "stone")
	m.world.place_roof(RoofDef.make(false, Rect2(-4, -3, 8, 6), 3, 45, "x"))
	m.changed()
	var roof: RoofDef = m.world.roof_defs()[0]
	var on := func(x: float, z: float) -> Vector3: return Vector3(x, roof.top_at(x, z), z)
	m.tools.mat = "tile"
	m.tools.pick(Kind.PIECE, "dormer45")
	await _click(on.call(-1.5, 2.5))
	t.check(m.world.pieces.size() == 1 and m.world.pieces[1].def_id == "dormer45" and m.world.pieces[1].yaw == 0, "dormer: placed on a slope")
	await _click(on.call(1.5, 0.5))
	t.check(m.world.pieces.size() == 1, "dormer: not right under the ridge")
	m.tools.pick(Kind.PIECE, "chimney")
	await _click(on.call(1.5, 1))
	t.check(m.world.pieces.size() == 2, "chimney: placed on a slope")
	m.world.place_round(RoundTower.tower(4, "stone", Vector3(8, 0, 0), 3, true))
	m.changed()
	m.tools.pick(Kind.PIECE, "spire4")
	await _click(Vector3(8, 1.5, 2))
	var top: BuildWorld.PieceNode = m.world.pieces.values()[-1]
	t.check(top.def_id == "spire4" and absf(top.box.position.y - 3) < 0.01, "spire: a click on a round tower puts it on top")


func _stretches() -> void:
	_empty()
	m.world.place_piece("beam", "wood", Vector3(0, 0.1, 0))
	m.changed()
	m.tools.pick(Kind.STRETCH, "stretch")
	var top := Vector3(0.9, 0.2, 0)
	await _drag(top, top + Vector3(2.02, 0, 0))
	var p := m.world.pieces[1]
	t.check(p.size == Vector3(4, 0.2, 0.2) and p.pos.is_equal_approx(Vector3(1, 0.1, 0)), "stretch: the dragged end moves, the other stays")
	await _drag(Vector3(-0.9, 0.2, 0), Vector3(0.12, 0.2, 0))
	t.check(m.world.pieces[1].box.position.is_equal_approx(Vector3(0, 0, -0.1)), "stretch: the other end, shorter")
	await _key(KEY_Z, true)
	await _key(KEY_Z, true)
	t.check(m.world.pieces[1].size.x == 2, "stretch: a drag is one undo step")
	await _key(KEY_Y, true)
	m.tools.copy_piece(_at(top))
	await _click(Vector3(0, 0, 3))
	t.check(m.world.pieces.size() == 2 and m.world.pieces[2].size.x == 4, "stretch: a copied beam keeps its length")
	m.tools.pick(Kind.PIECE, "beam")
	await _click(Vector3(0, 0, 5))
	t.check(m.world.pieces[3].size.x == 2, "stretch: a new one has the usual length")
	_empty()
	m.tools.pick(Kind.PART, "mech_shaft")
	await _click(Vector3(0.25, 0, 0.25))
	m.tools.pick(Kind.STRETCH, "stretch")
	await _drag(Vector3(0.45, 0.35, 0.25), Vector3(1.95, 0.35, 0.25))
	t.check(m.world.decor.size() == 1 and absf(DecorShape.bounds(m.world.decor[0]).size.x - 2) < 1e-4, "stretch: a shaft")


func _furnishes() -> void:
	_empty()
	m.tools.height = 2  # low enough to look over the front wall
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	m.tools.pick(Kind.DECOR, "table")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.decor.size() == 1 and DecorShape.pos_of(m.world.decor[0]).is_equal_approx(Vector3.ZERO),
			"decor: a table on the floor")
	m.tools.pick(Kind.PAINT, "paint")
	m.tools.color = m.ui.PAINTS.Red
	await _click(Vector3(0.1, 0.78, 0))
	t.check(m.world.decor[0].get("paint") == m.ui.PAINTS.Red and m.world.walls.values().all(
			func(n: BuildWorld.WallNode) -> bool: return n.paint0 == null), "paint: a table")
	await _key(KEY_Z, true)
	t.check(not m.world.decor[0].has("paint"), "paint: undone")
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
	var own := func() -> int: return m.ground._tiles.filter(func(n: MeshInstance3D) -> bool: return n.cast_shadow != 0).size()
	var level := func() -> int: return m.ground._level_shadow.mesh.surface_get_array_index_len(0) / 6
	var tiles := m.ground._tiles.size()
	t.check(own.call() == 0 and level.call() == tiles, "terrain: level tiles cast one shadow mesh")
	m.player.toggle()
	m.player.position = Vector3(10, 1, 10)
	await _frames(40)
	t.check(m.player.is_on_floor() and absf(m.player.position.y) < 0.1, "terrain: level ground is solid")
	m.player.toggle()
	m.tools.pick(Kind.TERRAIN, "raise")
	await _move(_at(Vector3.ZERO))
	await _button(_at(Vector3.ZERO), true)
	await _frames(40)
	await _button(_at(Vector3.ZERO), false)
	var high := m.world.terrain.height_at(0, 0)
	t.check(high > 0.5 and not m.world.in_terrain_stroke(), "terrain: holding the button raises the ground")
	t.check(m.world.terrain.dirty.is_empty(), "terrain: redrawn")
	t.check(own.call() > 0 and own.call() + level.call() == tiles, "terrain: a raised tile casts its own shadow")
	await _key(KEY_Z, true)
	t.check(m.world.terrain.is_level(), "terrain: a stroke is one undo step")
	t.check(own.call() == 0 and level.call() == tiles, "terrain: levelled again, it joins the others")
	m.tools.pick(Kind.CELLAR, "cellar")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	t.check(m.world.terrain.height_at(0, 0) < -2.9 and not m.world.cells.is_empty(), "cellar: dug and lined")
	m.tools.pick(Kind.FOUNDATION, "foundation")
	await _drag(Vector3(4, 0, -2), Vector3(6, 0, 0))
	t.check(m.world.cells.has(NodeKey.cell(9, 0, -2)), "foundation: filled up")


func _weathers() -> void:
	_empty()
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	var face := Vector3(0, 1, -1.925)
	var air := Vector3(0, 1, -1.75)
	var triangles := m.blocks.triangles
	for id: String in ["decay", "overgrowth"]:
		m.tools.pick(Kind.WEATHER, id)
		m.weather.size = "small"
		await _move(_at(face))
		await _button(_at(face), true)
		await _frames(20)
		await _button(_at(face), false)
	var level := m.world.weathering.level_at(air)
	t.check(level.x > 0.5 and level.y > 0.5, "brushes: holding the button ages the wall")
	t.check(m.world.weathering.level_at(air - Vector3(0, 0, 0.5)) == Vector2.ZERO, "brushes: not its other side")
	t.check(m.blocks.triangles == triangles and m.world.dirty_chunks.is_empty(), "brushes: no mesh is rebuilt")
	t.check(ChunkRenderer.material.get_shader_parameter("weather_size") != Vector3.ZERO, "brushes: the shader sees it")
	await _key(KEY_Z, true)
	level = m.world.weathering.level_at(air)
	t.check(level.x > 0.5 and level.y == 0, "brushes: Ctrl+Z takes one stroke off")
	m.tools.pick(Kind.WEATHER, "clean")
	m.weather.size = "large"
	await _move(_at(face))
	await _button(_at(face), true)
	await _frames(60)
	await _button(_at(face), false)
	t.check(m.world.weathering.is_empty(), "brushes: clean takes it off")
	t.check(ChunkRenderer.material.get_shader_parameter("weather_size") == Vector3.ZERO, "brushes: and the shader stops looking")
	m.weather.size = "medium"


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


func _generates() -> void:
	_empty()
	m.ui.tab = "Generate"
	m.ui.rebuild_tools()
	m.tools.pick(Kind.HOUSE, "tenement")
	m.houses.number = 7
	var made := m.houses.blueprint()
	await _click(Vector3(0, 0, 0))
	t.check(m.world.decor.size() == made.world.decor.size() and m.world.walls.size() == made.world.walls.size() and m.world.roof_defs().size() == 1,
			"generate: one click places a furnished house (%d things in it)" % m.world.decor.size())
	t.check(m.houses.number == 8 and m.houses.blueprint() != made, "generate: the next one is another house")
	await _key(KEY_Z, true)
	t.check(m.world.all_nodes().is_empty() and m.world.decor.is_empty(), "generate: one undo step")
	m.houses.keep()
	t.check(m.tools.kind == Kind.BLUEPRINT and m.sites.blueprints.items.has("Burgh tenement"), "generate: kept as a blueprint")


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
	t.check(not m.flames._flames[0].shown, "gatehouse: torches are out by day")
	var lit := func() -> int: return m.flames._flames.filter(func(f: Flames.Flame) -> bool: return f.shown).size()
	t.check(m.flames._copies.visible_instance_count == lit.call(), "gatehouse: only lit flames are drawn by day")
	for i in 8:
		m.advance_segment()
	await _frames(20)
	t.check(m.flames._flames[0].shown, "gatehouse: torches burn at night")
	t.check(lit.call() > 0 and m.flames._copies.visible_instance_count == lit.call(), "gatehouse: and by night")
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


## The same part or light on a floor, a wall and a ceiling.
func _surfaces() -> void:
	_empty({"pitch": 0.35, "dist": 9.0, "target": Vector3(0, 1.2, 0)})
	var keys := BuilderOps.wall_run_keys(-6, -5, 6, -5, 0, 7, false)  # a back wall with a roof over the room
	m.world.place(keys + TestRun.block(-6, 6, -4, 6, 7, 2), "iron")
	m.changed()
	for tool: Array in [[Kind.PART, "logic_lever"], [Kind.PART, "trap_spikes"], [Kind.PART, "elec_insulator"], [Kind.DECOR, "torch"],
			[Kind.DECOR, "lantern"], [Kind.DECOR, "banner"]]:
		var n := m.world.decor.size()
		m.tools.pick(tool[0], tool[1])
		await _click(Vector3(0, 0, 0))
		await _click(Vector3(0, 1.5, -2))
		await _key(KEY_F)
		await _click(Vector3(1.5, 0, 0.5))
		var made: Array = m.world.decor.slice(n)
		var faces := made.map(func(d: Dictionary) -> String: return d.get("face", BuilderCatalog.decor[d.type].rule if d.type in BuilderCatalog.decor else ""))
		t.check(faces == ["floor", "wall", "ceiling"], "%s: floor, wall and ceiling by where it is clicked %s" % [tool[1], faces])
		t.check(made.size() == 3 and absf(DecorShape.bounds(made[2]).end.y - 3) < 0.01, "%s: hangs from the ceiling" % tool[1])
		await _frames(2)
		for i in made.size():
			await _key(KEY_Z, true)
	m.tools.pick(Kind.PART, "mech_door")
	await _click(Vector3(0, 1.5, -2))
	t.check(m.ui.hint.text.contains("only works on a floor"), "door: says that it needs a floor")
	_empty()
	m.tools.pick(Kind.PART, "logic_lever")
	await _key(KEY_F)
	await _click(Vector3(0, 0, 0))
	t.check(m.world.decor.is_empty() and m.ui.hint.text.contains("no ceiling"), "lever: no ceiling, no lever")


func _liquids() -> void:
	_empty()
	m.tools.thin = false
	m.tools.height = 1
	m.tools.pick(Kind.ROOM, "room")
	await _drag(Vector3(-2, 0, -2), Vector3(2, 0, 2))
	var wet := m.world.liquids.cells
	m.tools.pick(Kind.FILL, "fill")
	await _click(Vector3(0, 0, 0))
	var layer := wet.size()
	t.check(layer > 40 and m.liquids.triangles() == 8,
			"fill: one layer, one quad in each of the four chunks it touches")
	await _click(Vector3(0, Liquids.SURFACE, 0))
	t.check(wet.size() == 2 * layer, "fill: a click on the surface adds a layer")
	await _click(Vector3(4, 0, 0))
	t.check(wet.size() == 2 * layer and m.ui.hint.text.contains("run out"), "fill: none on open ground")
	m.liquid_tools.skin = 1
	m.tools.pick(Kind.RESKIN, "reskin")
	await _click(Vector3(0, 0.5 + Liquids.SURFACE, 0))
	t.check(wet.values().all(func(s: int) -> bool: return s == 1), "change liquid: water to lava in one click")
	t.check(m.liquids._lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size() == 1, "lava: lights its room")
	m.tools.pick(Kind.CARVE, "carve")
	await _click(Vector3(0.2, 0.5 + Liquids.SURFACE, 0.2))
	t.check(wet.size() == 2 * layer - 1, "carve: takes one liquid block")
	m.player.start = Vector3(1, 0.55, 0.8)
	m.player.toggle()
	await _frames(30)
	t.check(m.player._health < 100 and m.ui.hint.text.begins_with("Lava!"), "play: lava hurts")
	m.player.toggle()
	wet = m.world.liquids.cells  # leaving Play loads the building again
	m.player.start = Player.START
	m.tools.pick(Kind.DRAIN, "drain")
	await _click(Vector3(0, 0.5 + Liquids.SURFACE, 0.8))
	t.check(wet.is_empty() and m.liquids.triangles() == 0, "drain: empties the pool")
	m.tools.pick(Kind.POUR, "pour")
	await _drag(Vector3(3.2, 0, 0.2), Vector3(4.2, 0, 0.7))
	t.check(wet.size() == 6, "liquid block: a drag places a rectangle")
	await _key(KEY_Z, true)
	t.check(wet.is_empty(), "liquid block: one undo step")


func _wind_and_water() -> void:
	_empty({"pitch": 0.1, "yaw": 0.0, "dist": 16.0, "target": Vector3(0, 4, 0)})
	m.world.place(BuilderOps.wall_run_keys(-12, -1, 12, -1, 0, 18, false), "stone")
	m.changed()
	m.tools.pick(Kind.PART, "mech_hub")
	await _click(Vector3(0.25, 5.25, 0))
	t.check(m.world.decor.size() == 1, "sails: a hub goes on a wall")
	if m.world.decor.is_empty():
		return
	var id: int = m.world.decor[0].id
	var middle := RotationParts.shape_of(m.world.decor[0]).centre + Vector3(0, 0, 0.25)
	var sails := func() -> Array[int]: return RotationParts.sails_of(m.world.decor_by_id(id))
	m.tools.pick(Kind.PART, "mech_sail")
	await _click(Vector3(-4, 2.25, 0))
	t.check(m.ui.hint.text == "Sails go on a windmill hub.", "sails: a click beside the hub says where they go")
	await _click(middle)
	await _click(middle)
	t.check(sails.call() == [1, 1], "sails: a click on the hub adds an arm")
	await _click(middle + Vector3(0, 1, 0))
	t.check(sails.call() == [2, 1], "sails: a click on a sail makes an arm longer")
	t.check(m.machines.turning.net_of(id).power == 36, "sails: three give 36 power")
	await _hold(KEY_SHIFT, true)
	await _click(middle)
	await _hold(KEY_SHIFT, false)
	t.check(sails.call() == [1, 1], "sails: Shift+click takes one off")
	await _key(KEY_Z, true)
	t.check(sails.call() == [2, 1], "sails: Ctrl+Z puts it back")

	var wheel := m.world.place_decor(RotationParts.json("mech_water_wheel", Vector3(3.25, 0.75, 0.25), Vector3.BACK))
	m.changed()
	var speed := func() -> float: return m.machines.turning.speed_of(wheel)
	t.check(speed.call() == 0, "water wheel: still when dry")
	m.world.pour_liquid([NodeKey.cell(6, 0, 0)], 0)
	m.changed()
	t.check(speed.call() == 6, "water wheel: water poured under it sets it going")
	m.world.drain_liquid(NodeKey.cell(6, 0, 0))
	m.changed()
	t.check(speed.call() == 0, "water wheel: drained, it stops")


func _rotating() -> void:
	m.segment = 0
	m.open_scene("mill")
	await _frames(5)
	var ids := {}
	for d: Dictionary in m.world.decor:
		ids[d.type + ("2" if ids.has(d.type) else "")] = d.id
	var turning := func(id: int) -> float: return absf(m.machines.turning.speed_of(id, 0))
	t.check(turning.call(ids.mech_millstone) > 0, "mill: the wind turns the millstone")
	await _click(DecorShape.bounds(m.world.decor_by_id(ids.logic_lever)).get_center())
	await _frames(30)
	t.check(turning.call(ids.mech_millstone) == 0 and turning.call(ids.mech_windmill) > 0,
			"mill: the lever lets the clutch out, the sails go on")
	t.check(turning.call(ids.mech_treadwheel) == 0, "mill: nobody in the treadwheel yet")
	m.segment = 1
	m.advance_segment()
	await _arrival()
	await _frames(10)
	t.check(turning.call(ids.mech_treadwheel) > 0 and turning.call(ids.mech_millstone2) > 0,
			"mill: the pawn works the treadwheel")
	m.segment = 0

	m.open_scene("workshop")
	await _frames(5)
	var jobs := m.machines.workshop.jobs
	t.check(jobs.size() == 3 and jobs.all(func(j: Workshop.Job) -> bool: return m.machines.turning.speed_of(j.id) != 0),
			"workshop: one windmill runs all three machines")
	var levers := m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == "logic_lever")
	await _click(DecorShape.bounds(levers[1]).get_center())
	await _frames(30)
	t.check(jobs.filter(func(j: Workshop.Job) -> bool: return m.machines.turning.speed_of(j.id) != 0).size() == 2,
			"workshop: a lever stops one of them")

	_empty({"pitch": 0.45, "yaw": 0.6, "dist": 9.0, "target": Vector3(0, 0.5, 0)})
	var place := func(type: String, at: Vector3) -> Dictionary:
		var before := m.world.decor.size()
		m.tools.pick(Kind.PART, type)
		await _click(at)
		return m.world.decor[-1] if m.world.decor.size() == before + 1 else {}
	var box: Dictionary = await place.call("mech_gearbox", Vector3(0.25, 0, 0.25))
	t.check(not box.is_empty(), "rotation: a gearbox goes on the floor")
	var space := RotationParts.hold_box(box)
	var c := space.get_center()
	var shaft: Dictionary = await place.call("mech_shaft", Vector3(c.x, c.y, space.end.z))
	t.check(not shaft.is_empty(), "rotation: a shaft snaps to its side")
	var next := RotationParts.hold_box(shaft)
	var tip := Vector3(next.get_center().x, next.get_center().y, next.end.z)
	var crank: Dictionary = await place.call("mech_crank", tip)
	t.check(not crank.is_empty(), "rotation: a crank on the end of the shaft, in mid-air")
	m.world.place_decor(MachineCatalog.part_json("logic_lever", Vector3(0.75, 0, -1.25), 0.0, false))
	m.changed()
	t.check((await place.call("mech_cog", Vector3(0.75, 0, -1.25))).is_empty(), "rotation: not inside a lever")
	m.tools.pick(Kind.USE, "use")
	await _click(RotationParts.boxes(crank)[0].get_center())
	await _frames(3)
	t.check(turning.call(box.id) > 0, "rotation: turning the crank turns the gearbox")
	var way := signf(m.machines.turning.speed_of(crank.id, 0))
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(RotationParts.boxes(crank)[0].get_center())
	await _frames(3)
	t.check(signf(m.machines.turning.speed_of(crank.id, 0)) == -way, "adjust: a crank is reversed")
	await _key(KEY_Z, true)
	t.check(not m.world.decor_by_id(crank.id).has("inv"), "adjust: Ctrl+Z turns it back")

	await _move(_at(RotationParts.boxes(crank)[0].get_center()))
	await _hold(KEY_H, true)
	await _frames(2)
	t.check(m.machines.demo.visible, "H: shows how the part works")
	await _hold(KEY_H, false)
	await _frames(2)
	t.check(not m.machines.demo.visible, "H: gone when released")

	_empty()
	var one: Dictionary = await place.call("mech_pulley", Vector3(0.25, 0, 0.25))
	var two: Dictionary = await place.call("mech_pulley", Vector3(0.25, 0, -2.75))
	t.check(not one.is_empty() and not two.is_empty(), "belt: two pulleys on the floor")
	m.tools.pick(Kind.LINK, "link")
	await _drag(RotationParts.boxes(one)[0].get_center(), RotationParts.boxes(two)[0].get_center())
	t.check(m.world.links.size() == 1 and m.world.links[0].port == "belt", "belt: dragged from pulley to pulley")
	await _key(KEY_Z, true)
	t.check(m.world.links.is_empty(), "belt: Ctrl+Z takes it off")


func _traps() -> void:
	m.segment = 0
	m.open_scene("traps")
	await _frames(3)
	var sim := func() -> LogicSim: return m.machines.sim
	var of := func(type: String) -> Dictionary:
		return m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == type)[0]
	var gate: int = of.call("mech_portcullis").id
	t.check(sim.call().openness(gate) == 1, "trap hall: the portcullis starts open")
	var before := TestRun.canon(m.world.serialize())
	m.camera.yaw = 0.0
	m.camera.look()
	m.player.toggle()
	await _frames(10)
	t.check(not m.machines._lamps[of.call("logic_hidden_plate").id].visible, "trap hall: no lamp gives a plate away in Play")
	await _hold(KEY_D, true)
	await _frames(110)
	t.check(sim.call().openness(gate) == 0, "trap hall: it falls behind the player")
	t.check(m.machines.hits >= 1 and m.machines.lost >= 35, "trap hall: the spikes hit and are counted")
	t.check(m.ui.hint.text.contains("health lost"), "trap hall: and shown")
	await _frames(140)
	await _hold(KEY_D, false)
	t.check(m.player.position.y < 1, "trap hall: the trapdoor drops the player in the pit")
	t.check(sim.call().strikes_of(of.call("trap_darts").id) > 0, "trap hall: the tripwire set off the darts")
	await _key(KEY_ESCAPE)
	t.check(TestRun.canon(m.world.serialize()) == before, "trap hall: as it was after Play")

	_empty()
	var keys := []
	for x in range(-4, 4):
		for z in range(-4, 4):
			keys.append(NodeKey.cell(x, 3, z))
			if x in [-4, 3]:
				for y in 3:
					keys.append(NodeKey.cell(x, y, z))
	m.world.place(keys, "stone")
	m.changed()
	m.tools.pick(Kind.PART, "trap_trapdoor")
	await _click(Vector3(0.1, 2, 0.1))
	t.check(m.world.decor.size() == 1 and m.world.cells.size() == keys.size() - 4, "trapdoor: placed with its hole")
	await _click(Vector3(0.1, 2, 0.1))
	t.check(m.world.decor.size() == 1, "trapdoor: not twice in one place")
	m.tools.pick(Kind.PART, "trap_spikes")
	await _click(Vector3(-0.9, 2, 1.1))
	m.tools.pick(Kind.ADJUST, "adjust")
	var spikes: Dictionary = m.world.decor[-1]
	for i in 2:
		await _click(Vector3(-0.9, 2.01, 1.1))
	t.check(JsonText.num(m.world.decor_by_id(spikes.id).time) == 10, "adjust: spikes ready again after 10 s")
	await _click(Vector3(-0.9, 2.01, 1.1))
	t.check(Traps.rearm_of(m.world.decor_by_id(spikes.id)) == 0, "adjust: or only once")


func _works() -> void:
	m.segment = 0
	m.open_scene("works")
	await _frames(20)
	var of := func(type: String) -> MechTraps.Trap:
		return m.machines.mech.traps.filter(func(p: MechTraps.Trap) -> bool: return p.type == type)[0]
	var id := (of.call("mech_ram") as MechTraps.Trap).id
	t.check(m.machines.turning.nets.all(func(n: RotationSim.Net) -> bool: return n.state == RotationSim.State.OK),
			"machine hall: nothing is jammed or overloaded")
	t.check(of.call("mech_boulder").armed and m.machines.turning.speed_of(id) == 0, "machine hall: boulder held, wall waiting")
	m.camera.yaw = 0.0
	m.camera.look()
	m.player.toggle()
	await _frames(5)
	m.player.position = Vector3(-3.5, 0.05, 0.25)
	await _frames(60)
	t.check(m.machines.hits >= 1 and m.ui.hint.text.contains("Boulder"), "machine hall: the plate lets the boulder roll over the player")
	m.player.position = Vector3(3, 0.05, 0.25)
	await _frames(60)
	t.check(of.call("mech_ram").pos > 0, "machine hall: the second plate sets the wall going")
	m.player.position = Vector3(7, 0.05, 0.25)
	await _frames(240)
	t.check(m.player.position.x < 6.95 and m.player.position.y < 0.5, "machine hall: the wall pushes the player along")
	await _key(KEY_ESCAPE)

	_empty({"pitch": 0.6, "yaw": 0.5, "dist": 12.0})
	m.tools.pick(Kind.PART, "mech_ram")
	await _click(Vector3(0.1, 0, 0.1))
	t.check(m.world.decor.size() == 1 and m.world.decor[0].type == "mech_ram", "closing wall: placed on the ground")
	await _hold(KEY_H, true)
	await _frames(3)
	t.check(m.machines.demo.visible and m.machines.demo._mech.traps.size() == 1, "closing wall: has a demo")
	await _hold(KEY_H, false)


func _vault() -> void:
	m.segment = 0
	m.open_scene("vault")
	await _frames(20)
	var of := func(type: String) -> int:
		return m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == type)[0].id
	var plate: int = of.call("trap_shock")
	var gun: int = of.call("trap_turret")
	t.check(m.machines.power.live(plate) and m.machines.power.live(gun), "vault: everything has power")
	m.player.toggle()
	await _frames(5)
	m.player.position = Vector3(0.5, 0.05, 0.5)
	await _frames(30)
	t.check(m.machines.hits >= 1 and m.machines.lost > 5, "vault: the shock floor hurts")
	m.player.position = Vector3(5.2, 0.05, 1.3)
	await _frames(5)
	var before: int = m.machines.hits
	await _frames(240)
	t.check(m.machines.hits > before and m.ui.hint.text.contains("Turret"), "vault: a turret shoots the player")
	m.machines.use(of.call("logic_lever"))
	await _frames(20)
	t.check(not m.machines.power.live(plate) and not m.machines.power.live(gun), "vault: the lever cuts the power")
	before = m.machines.hits
	m.player.position = Vector3(0.5, 0.05, 0.5)
	await _frames(120)
	t.check(m.machines.hits == before, "vault: nothing hurts without power")
	await _key(KEY_ESCAPE)

	_empty({"pitch": 0.8, "yaw": 0.5, "dist": 12.0})
	m.tools.pick(Kind.PART, "elec_battery")
	await _click(Vector3(-1.9, 0, 0.1))
	m.tools.pick(Kind.PART, "trap_shock")
	await _click(Vector3(1.6, 0, 0.6))
	t.check(m.world.decor.size() == 2, "cable: battery and shock floor placed")
	var ends: Array = m.world.decor.map(func(d: Dictionary) -> Vector3: return DecorShape.bounds(d).get_center())
	m.tools.pick(Kind.LINK, "link")
	await _click(ends[0])
	await _click(ends[1])
	await _frames(5)
	t.check(m.world.links.size() == 1 and m.world.links[0].port == "cable", "cable: two clicks connect them")
	t.check(m.machines.power.live(m.world.decor[1].id), "cable: carries power")
	await _key(KEY_Z, true)
	await _frames(5)
	t.check(m.world.links.is_empty() and not m.machines.power.live(m.world.decor[1].id), "cable: undo takes it off")


func _arcane() -> void:
	m.segment = 0
	m.open_scene("arcane")
	await _frames(5)
	var of := func(type: String) -> int:
		return m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == type)[0].id
	var crystal: int = of.call("elec_crystal")
	var plate: int = of.call("trap_shock")
	var rune: MeshInstance3D = m.machines._runes[of.call("logic_glyph")]
	for i in 4:
		m.machines.use(of.call("mech_crank"))
		await _frames(60)
	await _frames(240)  # until the crank stands still
	var full: float = m.machines.power.fullness(crystal)
	t.check(full > 0.02 and not m.machines.power.live(plate), "arcane: the crank fills the crystal, the floor stays off (%.2f)" % full)
	t.check(rune.material_override == MachineWorks.glow(0), "arcane: the rune is dark")
	m.player.toggle()
	await _frames(5)
	m.player.position = Vector3(1.5, 0.1, 0.5)
	await _frames(30)
	var line: int = of.call(Wires.RUNE)
	t.check(m.machines.wire_view.is_lit(line, m.machines.power, m.machines.sim), "arcane: the rune line glows")
	t.check(rune.material_override == MachineWorks.glow(1), "arcane: the rune glows under the player")
	t.check(m.machines.power.live(plate) and m.machines.power.fullness(crystal) < full, "arcane: and the crystal feeds the floor")
	m.player.position = Vector3(-3, 0.1, 2.5)
	await _frames(30)
	t.check(not m.machines.power.live(plate) and rune.material_override == MachineWorks.glow(0), "arcane: stepping off stops both")
	await _key(KEY_ESCAPE)


func _hideout() -> void:
	m.segment = 0
	m.open_scene("hideout")
	await _rooms_found()
	var spin: Movers.Mover
	var shelf: Movers.Mover
	var bridge: Movers.Mover
	for mover in m.machines.movers.movers:
		if mover.shape.kind == RotationParts.Kind.PISTON:
			shelf = mover
		elif mover.shape.axis == 1:
			spin = mover
		else:
			bridge = mover
	var levers: Array = m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == "logic_lever")
	m.player.toggle()
	await _frames(3)
	t.check(m.hidden.covers() == 1, "hideout: the room behind the bookcase is dark")
	m.player.position = Vector3(1.35, 1.52, 0.25)
	await _frames(20)
	t.check(m.player.is_on_floor(), "hideout: the turning floor bears the player")
	var hub := spin.shape.centre
	var from := m.player.position
	var turned := spin.pos
	await _frames(300)
	var flat := Vector3(hub.x, from.y, hub.z)
	var angle := (from - flat).signed_angle_to(m.player.position - flat, Vector3.UP)
	t.check(absf(angdiff(angle, (spin.pos - turned) * TAU * spin.shape.dir.y)) < 0.03
			and absf((m.player.position - flat).length() - (from - flat).length()) < 0.03, "hideout: and turns the player with it (%.2f)" % angle)
	m.player.position = Vector3(5.5, 1.55, 0)  # behind the bookcase
	await _frames(5)
	m.player.position = Vector3(2.6, 1.55, 3)
	m.machines.use(levers[0].id)
	await _frames(700)
	t.check(shelf.pos == 2 and m.hidden.covers() == 0, "hideout: the lever slides the bookcase and shows the room")
	var node: Node3D = m.machines.lifting._carried[shelf.load]
	t.check(node.position.is_equal_approx(Vector3(0, 0, 2)) and node.get_child_count() == 4, "hideout: blocks and bookcase move as one")
	# A bridge that comes down waits for who is under it.
	m.machines.use(levers[1].id)
	await _frames(500)
	t.check(bridge.pos == 0.25 and Movers.pose(bridge).basis.z.y > 0.99, "hideout: the bridge goes up")
	m.player.position = Vector3(0, 0.05, 6)
	m.machines.use(levers[1].id)
	await _frames(500)
	t.check(bridge.held and bridge.pos > 0.02, "hideout: it does not come down on the player")
	m.player.position = Vector3(8, 0.05, 6)
	await _frames(400)
	t.check(bridge.pos == 0, "hideout: then it does")
	m.player.position = Vector3(0, 1.6, 6)
	await _frames(30)
	t.check(m.player.is_on_floor() and absf(m.player.position.y - 1.5) < 0.02, "hideout: and bears them")
	await _key(KEY_ESCAPE)
	t.check(m.world.structures.size() == 3 and m.machines.movers.movers.all(func(p: Movers.Mover) -> bool: return p.pos == 0 or p.moving),
			"hideout: everything back in place after Play")


static func angdiff(a: float, b: float) -> float:
	return wrapf(a - b, -PI, PI)


func _attaches() -> void:
	_empty({"pitch": 0.5, "yaw": 0.5, "dist": 16.0})
	m.world.place(BuilderOps.wall_run_keys(-6, 0, 6, 0, 0, 6, false), "stone")
	m.changed()
	m.tools.pick(Kind.PART, "mech_shaft")
	m.world.place([NodeKey.cell(-7, 0, 1), NodeKey.cell(-7, 1, 1), NodeKey.cell(-7, 2, 1)], "stone")
	var crank := m.world.place_decor(RotationParts.json("mech_crank", Vector3(1.25, 1.25, 1.25), Vector3.BACK))
	var leg: Array[int] = [NodeKey.cell(3, 0, 1), NodeKey.cell(3, 1, 1), NodeKey.cell(3, 2, 1)]
	m.world.place(leg, "stone")
	m.world.place_decor(RotationParts.json("mech_gearbox", Vector3(1.25, 1.25, 0.75), Vector3.UP))
	m.changed()
	m.tools.pick(Kind.ATTACH, "attach")
	await _drag(Vector3(-1.75, 0.75, 0.5), Vector3(-0.75, 1.75, 0.5))
	t.check(m.world.structures.is_empty() and m.ui.hint.text.contains("first"), "attach: asks for a bearing first")
	m.world.remove_decor(crank)
	m.world.remove_decor(m.world.decor[0].id)
	var id := m.world.place_decor(RotationParts.json("mech_piston", Vector3(1.25, 1.25, 0.75), Vector3.FORWARD))
	m.changed()
	var nodes := m.world.mats.size()
	await _drag(Vector3(0.25, 0.75, 0.5), Vector3(0.75, 1.75, 0.5))
	t.check(m.world.structures.is_empty() and m.ui.hint.text.contains("face"), "attach: says what doesn't reach the face")
	await _drag(Vector3(0.25, 0.75, 0.5), Vector3(2.25, 1.75, 0.5))
	t.check(m.world.structures.is_empty() and m.ui.hint.text.contains("fall"), "attach: refuses to leave blocks hanging")
	await _drag(Vector3(0.25, 0.75, 0.5), Vector3(2.25, 2.75, 0.5))
	var s := m.world.structure_of(id)
	t.check(s != null and s.nodes.size() == 25 and m.world.mats.size() == nodes - 25, "attach: drag a box over the blocks")
	var hit := m.tools.hit_at(_at(Vector3(0.25, 0.75, 0.5)))
	t.check(hit != null and hit.riding and hit.decor_id == id and hit.normal.is_equal_approx(Vector3.BACK), "attach: they can be pointed at")
	m.tools.pick(Kind.CARVE, "carve")
	await _click(Vector3(0.25, 0.75, 0.5))
	t.check(m.world.structure_of(id) == s and m.ui.hint.text.contains("let go"), "attach: carving asks to let go first")
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(DecorShape.bounds(m.world.decor_by_id(id)).get_center())
	t.check(m.world.decor_by_id(id).get("rise") == 3.0, "piston: Adjust sets how far")
	m.tools.pick(Kind.ATTACH, "attach")
	await _hold(KEY_SHIFT, true)
	await _click(Vector3(0.25, 0.75, 0.5))
	await _hold(KEY_SHIFT, false)
	t.check(m.world.structures.is_empty() and m.world.mats.size() == nodes, "attach: Shift+click lets go")
	await _key(KEY_Z, true)
	t.check(m.world.structure_of(id) != null, "attach: Ctrl+Z")


func _crane_yard() -> void:
	m.segment = 0
	m.open_scene("cranes")
	await _frames(5)
	var levers: Array = m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == "logic_lever")
	var crate := m.machines.cranes.crates[0]
	var pull := func(i: int, frames: int) -> void:
		m.machines.use(levers[i].id)
		await _frames(frames)
		m.machines.use(levers[i].id)
		await _frames(10)
	await _frames(60)
	t.check(m.machines.turning.rpm.has(8.0), "cranes: the treadwheel turns with a worker in it")
	await pull.call(0, 600)
	await pull.call(1, 450)
	await pull.call(2, 660)
	await pull.call(0, 450)
	t.check(m.machines.cranes.cranes[0].load == null and absf(crate.pos.y - 1) < 0.01, "cranes: a crate goes up onto the deck %s" % crate.pos)
	t.check(m.picker.box_of_decor(crate.id).position.is_equal_approx(crate.box().position), "cranes: and is picked where it is now")
	m.player.toggle()
	await _frames(5)
	t.check(crate.pos == crate.home, "cranes: Play starts with the crates where they were put")
	m.player.position = crate.pos + Vector3(0, 1.05, 0)
	await _frames(30)
	t.check(absf(m.player.position.y - 1) < 0.02 and m.player.is_on_floor(), "cranes: a crate bears the player")
	await _key(KEY_ESCAPE)

	_empty({"pitch": 0.6, "yaw": 0.5, "dist": 14.0})
	m.tools.pick(Kind.PART, "mech_crane")
	await _click(Vector3(0.2, 0, 0.2))
	t.check(m.world.decor.size() == 1 and m.world.decor[0].type == "mech_crane", "crane: placed on the ground")
	m.tools.pick(Kind.PART, "mech_worker")
	await _click(Vector3(1.0, 1.25, 0.25))
	t.check(m.world.decor.size() == 2 and m.world.decor[1].type == "mech_worker", "worker: placed at the crane's axle")
	await _hold(KEY_H, true)
	await _frames(3)
	t.check(m.machines.demo.visible, "worker: has a demo")
	await _hold(KEY_H, false)
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(Vector3(0.25, 1.5, 0.25))
	t.check(m.world.decor[0].get("boom") == 4.0, "crane: Adjust sets the boom")
	m.tools.pick(Kind.PART, "mech_treadwheel")
	await _click(Vector3(-4, 0, 0.2))
	m.tools.pick(Kind.PART, "mech_worker")
	await _click(DecorShape.bounds(m.world.decor[-1]).get_center() + Vector3(0, 1.25, 0))
	t.check(m.world.decor[-1].type == "mech_walker", "worker: walks in a treadwheel clicked")


func _wires() -> void:
	m.segment = 0
	_empty({"pitch": 0.8, "yaw": 0.0, "dist": 14.0})
	await _press_control(m.ui.dock.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Power")[0])
	t.check(m.ui.tab == "Power" and m.ui._tool_grid.get_child_count() > 3, "power tab: opens and has tools")
	m.tools.mat = "wood"
	m.tools.pick(Kind.WALL, "wall")
	await _drag(Vector3(-4, 0, -2), Vector3(4, 0, -2))
	m.tools.pick(Kind.PART, "logic_lever")
	await _click(Vector3(-3.25, 1.25, -1.925))
	m.tools.pick(Kind.PART, "mech_door")
	await _click(Vector3(2, 0, 0))
	m.tools.pick(Kind.WIRE, "wire")
	await _drag(Vector3(-3.25, 1.25, -1.925), Vector3(-3.25, 0.2, -1.925))
	t.check(m.world.decor.size() == 5, "wire: down the wall from the lever")
	await _drag(Vector3(-3.25, 0, -1.7), Vector3(1.75, 0, -0.2))
	t.check(m.world.decor.size() == 5 + 11 + 3, "wire: along the floor and round a corner (%d)" % m.world.decor.size())
	t.check(m.ui.hint.text.contains("Swing door"), "wire: says what it touches")
	m.tools.pick(Kind.USE, "use")
	await _click(DecorShape.bounds(m.world.decor[0]).get_center())
	await _frames(60)
	t.check(m.machines.sim.openness(2) == 1 and m.world.links.is_empty(), "wire: the lever opens the door without a link")
	await _move(_at(Vector3(-1.25, 0, -1.75)))
	t.check(m.ui.hint.text.contains("Signal: on"), "wire: pointing at it tells what is on it")
	var before := m.world.decor.size()
	m.tools.pick(Kind.PART, "logic_button")
	await _click(Vector3(0.25, 0, -1.75))
	t.check(m.world.decor.size() == before + 1 and absf(m.world.decor[-1].pos.y) < 1e-3, "wire: a part can stand on it")
	await _key(KEY_Z, true)
	m.tools.pick(Kind.CARVE, "carve")
	await _click(Vector3(-1.25, 0, -1.75))
	t.check(m.world.decor.size() == before - 1 and m.machines.wires.runs.size() == 2, "wire: Delete cuts it in two")
	await _frames(60)
	t.check(m.machines.sim.openness(2) == 0, "wire: and the door shuts")
	await _key(KEY_Z, true)
	await _key(KEY_Z, true)
	t.check(m.world.decor.size() == 5, "wire: a drag is one undo step")
	m.tools.pick(Kind.WIRE, "rune")
	await _drag(Vector3(-3.25, 0, -1.7), Vector3(1.75, 0, -0.2))
	t.check(m.world.decor.size() == 5 + 11 + 3 and m.world.decor[-1].type == Wires.RUNE and m.ui.hint.text.contains("rune line"), "rune line: dragged like wire")
	m.tools.pick(Kind.USE, "use")
	await _frames(60)
	t.check(m.machines.sim.openness(2) == 1, "rune line: and opens the door, through the wire on the wall")


func _fortress() -> void:
	m.open_scene("fortress")
	await _frames(20)
	var of := func(type: String) -> Movers.Mover:
		return m.machines.movers.movers.filter(func(p: Movers.Mover) -> bool: return p.shape.type == type)[0]
	var ids := func(type: String) -> Array:
		return m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == type).map(func(d: Dictionary) -> int: return d.id)
	await _frames(60)
	t.check(of.call("mech_bridge").pos == 0 and of.call("mech_piston").pos == 0, "fortress: bridge down and gate shut at first")
	var cranks: Array = ids.call("mech_crank")
	m.machines.use(ids.call("mech_weight")[0])
	await _frames(800)
	t.check(of.call("mech_bridge").pos == 1, "fortress: the stone raises the bridge (%.2f)" % of.call("mech_bridge").pos)
	for i in 3:
		m.machines.use(cranks[0])
		await _frames(250)
	t.check(of.call("mech_bridge").pos == 0, "fortress: the crank lowers it (%.2f)" % of.call("mech_bridge").pos)
	for i in 5:
		m.machines.use(cranks[1])
		await _frames(250)
	t.check(of.call("mech_piston").pos == 3, "fortress: the lower crank opens the grate (%.2f)" % of.call("mech_piston").pos)
	for i in 5:
		m.machines.use(cranks[2])
		await _frames(250)
	t.check(of.call("mech_piston").pos == 0, "fortress: the upper crank shuts it (%.2f)" % of.call("mech_piston").pos)


func _hovers() -> void:
	_empty()
	var chair := m.world.place_decor(BuilderOps.decor_json("chair", Vector3(-2, 0, 0), 0))
	var glass := m.world.place_decor(RotationParts.json("mech_hourglass", Vector3(1.25, 0.75, 0.25), Vector3.RIGHT))
	m.world.set_decor_field(glass, "time", 30.0)
	var gate := m.world.place_decor(MachineCatalog.part_json("mech_portcullis", Vector3(4, 0, 0), 0))
	m.world.cycle_link(glass, gate)
	m.changed()
	var card := m.ui.hover_card
	var said := func() -> String:
		return "\n".join(card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	await _move(_at(Vector3(-2, 0.4, 0)))
	await _frames(5)
	t.check(not card.visible, "hover: nothing while the mouse just passes")
	await _frames(40)
	t.check(card.visible and card.over == chair and said.call().contains("Price"), "hover: a card on a chair")
	await _move(_at(Vector3(1.25, 0.75, 0.25)))
	await _frames(2)
	t.check(not card.visible, "hover: gone when the mouse leaves")
	await _frames(40)
	t.check(card.over == glass and said.call().contains("30") and said.call().contains("Linked to portcullis"), "hover: settings and links of a part (%s)" % said.call())
	var room := Rect2(Vector2.ZERO, Vector2(root.size))
	t.check(room.encloses(card.get_global_rect()) and not card.get_global_rect().intersects(m.ui.dock.get_global_rect()), "hover: on the screen, clear of the dock")
	await _button(_at(Vector3(1.25, 0.75, 0.25)), true, MOUSE_BUTTON_RIGHT)
	await _frames(2)
	t.check(not card.visible, "hover: hidden while the camera turns")
	await _button(_at(Vector3(1.25, 0.75, 0.25)), false, MOUSE_BUTTON_RIGHT)
	await _move(m.ui.dock.get_global_rect().get_center())
	await _frames(40)
	t.check(not card.visible, "hover: not through the dock")
	m.ui.tab = "Machines"
	m.ui.group.Machines = "Clockwork"
	m.ui.rebuild_tools()
	await _frames(3)
	var bell := m.ui.dock.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.tooltip_text.begins_with("Tower bell"))
	t.check(bell.size() == 1 and bell[0].tooltip_text.contains("rings once a turn") and bell[0].tooltip_text.contains("budget"), "hover: the palette tells the same")
	t.check(m.ui.dock.size.x <= root.size.x, "clockwork: the dock still fits")


func _castle() -> void:
	m.segment = 0
	m.open_scene("castle")
	await _frames(20)
	var of := func(type: String) -> Movers.Mover:
		return m.machines.movers.movers.filter(func(p: Movers.Mover) -> bool: return p.shape.type == type)[0]
	var levers: Array = m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == "logic_lever")
	await _frames(1500)
	t.check(of.call("mech_winch").pos == Movers.GATE_LIFT and of.call("mech_bridge").pos == 0, "castle: open by day")
	m.segment = 12
	await _frames(1200)
	t.check(of.call("mech_winch").pos == 0 and of.call("mech_bridge").pos == 1, "castle: shut at night")
	m.segment = 0
	await _frames(1200)
	m.player.toggle()
	await _frames(5)
	m.player.position = Vector3(0.25, 1.55, 3)
	await _frames(30)
	t.check(absf(m.player.position.y - 1.5) < 0.02 and m.player.is_on_floor(), "castle: the bridge bears the player")
	m.player.position = Vector3(5.25, 7.1, 2.5)
	await _frames(30)
	m.machines.use(levers[1].id)
	await _frames(1500)
	t.check(m.player.position.y < 0.1 and of.call("mech_lift").pos == 0, "castle: the lift takes the player down")
	m.machines.use(levers[0].id)
	await _frames(1500)
	t.check(absf(m.player.position.y - 7.06) < 0.02, "castle: and up again")
	await _key(KEY_ESCAPE)

	_empty({"pitch": 0.6, "yaw": 0.5, "dist": 14.0})
	m.tools.pick(Kind.PART, "mech_lift")
	await _click(Vector3(0.1, 0, 0.1))
	t.check(m.world.decor.size() == 1 and m.world.decor[0].type == "mech_lift", "lift: placed on the ground")
	await _hold(KEY_H, true)
	await _frames(3)
	t.check(m.machines.demo.visible, "lift: has a demo")
	await _hold(KEY_H, false)
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(DecorShape.bounds(m.world.decor[0]).get_center())
	t.check(m.world.decor[0].get("rise") == 4.0, "lift: Adjust sets how high")


func _steam() -> void:
	_empty({"pitch": 0.6, "yaw": 0.5, "dist": 10.0})
	m.tools.pick(Kind.PART, "steam_firebox")
	await _click(Vector3(0.1, 0, 0.1))
	m.tools.pick(Kind.PART, "steam_boiler")
	await _click(Vector3(0.3, 0.5, 0.3))  # off centre
	var boxes := m.world.decor.map(func(d: Variant) -> AABB: return DecorShape.bounds(d))
	t.check(boxes.size() == 2 and boxes[1].position.is_equal_approx(boxes[0].position + Vector3.UP * 0.5), "steam: a boiler lands square on its firebox")
	var side: Vector3 = boxes[1].get_center() + Vector3(0, -0.45, 0.5)  # low on its front
	m.tools.pick(Kind.PART, "mech_engine")
	await _click(side)
	t.check(m.world.decor.size() == 3 and DecorShape.bounds(m.world.decor[2]).position.y == 0, "steam: an engine on its side stands on the ground")
	var engine: int = m.world.decor[2].id
	t.check(m.machines.turning.speed_of(engine) != 0, "steam: and runs")
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(boxes[1].get_center() + Vector3.UP * 0.5)
	t.check(m.machines.turning.speed_of(engine) == 0, "steam: Adjust empties the boiler")
	await _click(boxes[1].get_center() + Vector3.UP * 0.5)
	t.check(m.machines.turning.speed_of(engine) != 0, "steam: and fills it again")

	m.open_scene("steam")
	var before := TestRun.canon(m.world.serialize())
	m.player.toggle()
	await _frames(2)
	m.player.position = Vector3(3.2, 0.1, -0.5)  # beside the boiler nobody fills
	var lone: Steam.Boiler = m.machines.steam.boilers[1]
	lone.water.take(lone.water.volume - 0.01)
	await _frames(60 * 8)
	t.check(lone.state == Steam.State.DRY and m.machines.lost == 0, "steam: it whistles first")
	await _frames(60 * 6)
	t.check(lone.state == Steam.State.BURST and m.machines.lost == Steam.HIT and m.machines.hits == 1, "steam: then hurts the player beside it (%d)" % m.machines.lost)
	m.player.toggle()
	await _frames(20)
	t.check(m.machines.steam.boilers[1].state == Steam.State.RUNNING and TestRun.canon(m.world.serialize()) == before, "steam: leaving Play mends it")
	m.player.start = Player.START


## Frames until the pawn has found its way and walked it. Headless frames take no
## time, its search on another thread does.
func _flow() -> void:
	_empty()
	m.tools.pick(Kind.PART, "flow_cask")
	await _click(Vector3(0.1, 0, 0.1))
	t.check(m.world.decor.size() == 1, "pipes: a click puts a cask down")
	var cask: int = m.world.decor[0].id
	m.tools.pick(Kind.ADJUST, "adjust")
	await _click(m.picker.box_of_decor(cask).get_center() + Vector3.UP * 0.5)
	t.check(m.world.decor_by_id(cask).get("holds") == "water", "pipes: Adjust fills it with water")
	m.tools.pick(Kind.PART, "flow_pipe")
	var top := m.picker.box_of_decor(cask).get_center() + Vector3(0.2, 0.5, 0.2)
	await _click(top)
	await _click(top + Vector3.UP * 0.5)
	t.check(m.world.decor.size() == 3 and m.machines.flow.mouths.size() == 1, "pipes: they stack, and the last end is open")
	m.world.undo()
	m.changed()
	t.check(m.machines.flow.ids.size() == 2, "pipes: undo takes one away")

	m.open_scene("cistern")
	# A water wheel with its lowest paddles in the top of the well.
	var top_cell := Vector3i(-7, 20, 0)
	while not m.world.liquids.cells.has(NodeKey.cell(top_cell.x, top_cell.y, top_cell.z)):
		top_cell.y -= 1
	var wheel := m.world.place_decor(RotationParts.json("mech_water_wheel", FlowParts.middle(top_cell + Vector3i.UP), Vector3.BACK))
	m.changed()
	await _frames(2)
	var before := TestRun.canon(m.world.serialize())
	m.player.start = Vector3(-1, 3, 4)
	m.player.toggle()
	await _frames(2)
	t.check(m.pools.pools.size() == 3 and m.liquids.triangles() == 0, "pools: Play draws those with pipes by themselves")
	t.check(m.machines.turning.speed_of(wheel) != 0, "pools: a water wheel in the well turns")
	var in_well := Vector3(-3.5, 0.5, 0)  # looked at over 3 m, deeper than the well
	var deep: float = m.pools.touching(in_well, 3).get("depth", 0.0)
	await _frames(600)
	var now: float = m.pools.touching(in_well, 3).get("depth", 0.0)
	t.check(deep > 1.5 and now < deep - 0.2, "pools: the well sinks around whoever stands in it (%.2f to %.2f)" % [deep, now])
	for pool in m.pools.pools:
		pool.vessel.take(pool.vessel.volume / 2)
	await _frames(2)
	t.check(m.machines.turning.speed_of(wheel) == 0, "pools: it stops when the water sinks below it")
	m.player.toggle()
	t.check(m.machines.turning.speed_of(wheel) != 0, "pools: and turns again after Play")
	await _frames(2)
	t.check(m.pools.pools.is_empty() and m.liquids.triangles() > 0 and TestRun.canon(m.world.serialize()) == before,
			"pools: leaving Play puts them back")
	m.player.start = Player.START


func _arrival() -> void:
	for i in 3000:
		if m.pawn._search != null:
			OS.delay_msec(1)
		await _frames()
		if i > 60 and m.pawn._search == null and m.pawn._path.is_empty():
			return


## Ready-made machines: placed, worked and taken apart by hand.
func _ready_made() -> void:
	_empty()
	m.ui.tab = "Machines"
	m.ui.group.Machines = "Ready-made"
	m.ui.rebuild_tools()
	t.check(m.ui._tools().filter(func(tool: Array) -> bool: return tool[0] == Kind.BLUEPRINT).size() == ExampleMachines.ABOUT.size(),
			"ready-made: a button each")
	m.tools.pick(Kind.BLUEPRINT, "Hand mill")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.decor.size() == 8 and m.ui.hint.text.contains("Use the crank"), "ready-made: one click places it and says what to do")
	var of := func(type: String) -> int:
		return DecorShape.id_of(m.world.decor.filter(func(d: Dictionary) -> bool: return d.type == type)[0])
	m.tools.pick(Kind.USE, "use")
	await _click(m.picker.box_of_decor(of.call("mech_crank")).get_center())
	await _frames(10)
	t.check(absf(m.machines.turning.speed_of(of.call("mech_millstone"))) == 6, "ready-made: the crank turns the stone")
	m.tools.pick(Kind.CARVE, "carve")
	await _click(m.picker.box_of_decor(of.call("mech_crank")).get_center())
	t.check(m.world.decor.size() == 7, "ready-made: Carve takes one part out")

	_empty()
	m.tools.pick(Kind.BLUEPRINT, "Treadwheel saw")
	await _click(Vector3(0, 0, 0))
	m.player.toggle()
	m.player.position = DecorShape.bounds(m.world.decor_by_id(of.call("mech_treadwheel"))).get_center() - Vector3(0, 1.1, 0)
	await _frames(30)
	t.check(absf(m.machines.turning.speed_of(of.call("mech_saw"))) == 16, "ready-made: walking in the wheel turns the saw")
	await _key(KEY_ESCAPE)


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
	m.segment = 1
	m.open_scene("garden")
	m.advance_segment()  # mid-day with crafts about: the tanning rack by the hedge
	await _arrival()
	t.check(m.ui._status.text.contains("Pawn: at tan (tanningRack)"), "pawn: works a craft station in the garden (%s)" % m.ui._status.text.get_slice("\n", 1))
	m.segment = 0
	m.open_scene("seed")
	await _arrival()
	m.segment = 0


## Frames until the rooms are worked out again.
func _rooms_found() -> void:
	for i in 3000:
		if m.rooms._wait < 0 and m.rooms._task < 0:
			return
		OS.delay_msec(1)
		await _frames()


func _trades() -> void:
	m.open_scene("seed")
	m.ui.view.switch("rooms", true)
	m.ui.open_pawn(true)
	await _frames(2)
	var at := m.ui.trades_button.get_global_rect().get_center()
	await _button(at, true)
	await _button(at, false)
	t.check(m.ui.trade_panel.visible and not m.ui.room_panel.visible, "trades: the button swaps the room list for the trades")
	var beds := m.ui.trade_panel.day.beds
	t.check(beds > 0 and m.ui.trade_panel.day.works.all(func(w: Trades.Work) -> bool: return w.tag != "bake"), "trades: a house with a bed and no oven")
	for i in 8:
		m.world.place_decor(BuilderOps.decor_json(["bakeOven", "forge", "loom", "potteryWheel"][i % 4], Vector3(9 + i * 3, 0, 9), 0.0))
	m.changed()
	await _frames(2)
	t.check(m.ui.trade_panel.day.spare().any(func(l: Trades.Line) -> bool: return l.good == "bread"), "trades: an oven bakes bread to spare")
	var panel := m.ui.segment_panel.get_global_rect()
	t.check(panel.end.y < m.ui.dock.get_global_rect().position.y, "trades: the list ends above the dock (%s)" % panel.end.y)
	m.open_scene("mill")
	await _frames(2)
	t.check(m.ui.trade_panel.day.works.any(func(w: Trades.Work) -> bool: return w.tag == "mech_millstone" and w.idle < w.count),
			"trades: the millstones of the mill have power")
	m.ui.trades_button.button_pressed = false
	t.check(not m.ui.trade_panel.visible, "trades: the button hides it again")
	m.ui.open_pawn(false)


func _rooms() -> void:
	m.open_scene("seed")
	await _rooms_found()
	t.check(m.rooms.rooms.list.size() == 1 and m.rooms.rooms.list[0].name == "Cottage room", "rooms: the seed house is one")
	t.check(not m.ui.room_panel.visible and m.rooms._tint.mesh == null, "rooms: not drawn until asked")
	await _view("rooms")
	t.check(m.ui.room_panel.visible and m.rooms._tint.mesh != null, "rooms: the button shows the tint and the list")
	await _frames(2)
	var at: Vector2 = m.ui.room_panel._list.get_child(0).get_global_rect().get_center()
	await _button(at, true)
	await _button(at, false)
	t.check(m.ui.room_panel.selected == m.rooms.rooms.list[0], "rooms: a click in the list selects one")
	m.open_empty()
	t.check(m.rooms.rooms == null and m.ui.room_panel.selected == null, "rooms: another building starts clean")
	m.ui.view.switch("rooms", false)

	# Two huts with a stove; the far one is the better kitchen.
	_empty()
	for x: int in [-10, 6]:
		m.world.place(BuilderOps.room_keys(x, 0, x + 6, 6, 1, 6, true), "stone")
		m.world.carve(BuilderOps.wall_run_keys(x + 2, 6, x + 4, 6, 1, 4, true))
		m.world.place(TestRun.block(x, 7, 0, x + 6, 8, 6), "iron")
	for d: Array in [["stove", -4], ["stove", 4], ["torch", 5], ["barrel", 5.5], ["storageShelf", 3.6]]:
		m.world.place_decor(BuilderOps.decor_json(d[0], Vector3(d[1], 0.5, 0.6), 0))
	m.segment = 0
	m.pawn.put(Vector3(-3.5, 0, 4))
	m.changed()
	await _rooms_found()
	await _arrival()
	t.check(m.rooms.rooms.list.size() == 2 and m.rooms.rooms.list[0].stars == 3, "rooms: two kitchens, one better")
	t.check(m.pawn.position.x > 2, "pawn: walks past a plain kitchen to the good one")
	for d: Dictionary in m.world.decor.duplicate():
		if d.type in ["torch", "barrel", "storageShelf"]:
			m.world.remove_decor(d.id)
	m.pawn.put(Vector3(-3.5, 0, 4))
	m.changed()
	await _rooms_found()
	await _arrival()
	t.check(m.pawn.position.x < -2, "pawn: equal rooms, the nearest one")


func _cutaway() -> void:
	var ui := m.ui
	m.camera.yaw = 0.7
	m.camera.pitch = 0.62
	m.open_scene("seed")
	await _rooms_found()
	var floor_cell := NodeKey.cell(2, 0, 2)
	t.check(m.cutaway.cut.room == null and m.tools.hit_at(_at(Vector3(1.2, 0.5, 1.2))).key != floor_cell, "cutaway: off until asked")
	var plain := ChunkRenderer.material.shader
	await _view("cutaway")
	await _frames(2)
	t.check(m.cutaway.cut.room != null and ChunkRenderer.material.shader != plain, "cutaway: the button opens the room looked at")
	t.check(m.tools.hit_at(_at(Vector3(1.2, 0.5, 1.2))).key == floor_cell, "cutaway: its floor can be clicked")
	t.check(m.world.dirty_chunks.is_empty() and m.blocks.triangles > 0, "cutaway: no mesh is built again")
	m.world.place_decor(BuilderOps.decor_json("barrel", Vector3(0.5, 0.5, 0.5), 0))
	m.changed()
	await _rooms_found()
	await _frames(2)
	t.check(m.cutaway.cut.room != null and m.rooms.rooms.list.has(m.cutaway.cut.room), "cutaway: stays open through an edit")
	m.camera.target = Vector3(20, 1, 0)
	m.camera.look()
	await _frames(2)
	t.check(m.cutaway.cut.room == null, "cutaway: looking elsewhere closes the house")

	m.set_walls_down(true)
	m.open_scene("fourstory")
	await _rooms_found()
	await _frames(2)
	t.check(m.cutaway.cut.room == null, "cutaway: rests while the walls are down")
	m.set_walls_down(false)
	m.camera.target = Vector3(0, 1.5, 0)
	m.camera.look()
	await _frames(2)
	var floors := [m.cutaway.cut.floor_y]
	for key: Key in [KEY_PAGEUP, KEY_PAGEUP, KEY_PAGEUP, KEY_PAGEUP, KEY_PAGEDOWN]:
		var e := InputEventKey.new()
		e.keycode = key
		e.shift_pressed = true
		e.pressed = true
		Input.parse_input_event(e)
		await _frames(2)
		floors.append(m.cutaway.cut.floor_y)
	t.check(floors == [0.5, 3.5, 6.5, 9.5, 9.5, 6.5], "cutaway: Shift+PgUp and PgDn change storey %s" % [floors])
	var lowest: Rooms.Room = m.rooms.rooms.list.filter(func(r: Rooms.Room) -> bool: return r.floor_y == 0.5)[0]
	ui.room_panel.select(lowest)
	await _frames(2)
	t.check(m.cutaway.cut.room == lowest, "cutaway: a room picked in the list is opened")
	ui.room_panel.select(null)
	await _key(KEY_C)
	await _frames()
	t.check(m.cutaway.cut.room == null and not ui.view.is_on("cutaway") and ChunkRenderer.material.shader == plain,
			"cutaway: C closes everything")


func _hidden_rooms() -> void:
	_empty()
	# Two rooms side by side, the right one behind a door with a lever.
	for x: int in [-10, 0]:
		m.world.place(BuilderOps.room_keys(x, 0, x + 10, 10, 0, 6, true), "stone")
	m.world.place(TestRun.block(-10, 6, 0, 10, 7, 10), "wood")
	m.world.carve(BuilderOps.wall_run_keys(0, 4, 0, 6, 0, 4, true))
	var door := m.world.place_decor(MachineCatalog.part_json("mech_door", Vector3(0, 0, 2.5), PI / 2))
	var lever := m.world.place_decor(MachineCatalog.part_json("logic_lever", Vector3(-1, 0, 1), 0.0))
	var inside := m.world.place_decor(MachineCatalog.part_json("logic_lever", Vector3(3, 0, 3), 0.0))
	m.world.cycle_link(lever, door)
	m.changed()
	await _rooms_found()
	m.ui.view.switch("rooms", true)
	for r in m.rooms.rooms.list:
		if r.middle().x > 0:
			m.ui.room_panel.select(r)
	await _frames(3)
	var at := m.hidden.switch.get_global_rect().get_center()
	await _move(at)
	await _button(at, true)
	await _button(at, false)
	t.check(m.world.room_settings.size() == 1 and m.hidden.note.text.begins_with("1 door"), "hidden: a click on the switch")
	await _key(KEY_Z, true)
	t.check(m.world.room_settings.is_empty() and not m.hidden.switch.button_pressed, "hidden: Ctrl+Z")
	await _key(KEY_Y, true)
	await _rooms_found()
	t.check(m.hidden.switch.button_pressed and m.hidden.covers() == 0, "hidden: Ctrl+Y, and no cover while building")

	m.player.start = Vector3(-2, 0.1, 2.5)
	m.player.toggle()
	await _frames(5)
	t.check(m.hidden.covers() == 1 and not m.machines._nodes[inside].visible and m.machines._nodes[door].visible,
			"hidden: covered in Play, with what is inside")
	m.player.position = Vector3(-1, 0.1, 1.5)
	await _frames(3)
	await _key(KEY_E)
	await _frames(20)
	t.check(m.hidden.covers() == 0 and m.machines._nodes[inside].visible, "hidden: E on the lever opens the door and shows it")
	await _key(KEY_ESCAPE)
	m.player.toggle()
	await _frames(5)
	t.check(m.hidden.covers() == 1, "hidden: covered again on the next Play")
	m.player.position = Vector3(3, 0.1, 1.5)
	await _frames(3)
	t.check(m.hidden.covers() == 0, "hidden: nobody stands in the dark")
	m.open_scene("seed")
	t.check(not m.hidden.playing and m.hidden.covers() == 0 and m.world.room_settings.is_empty(), "hidden: another building starts clean")
	m.ui.view.switch("rooms", false)
	m.player.start = Player.START


func _press_control(on: Control) -> void:
	var at := on.get_global_rect().get_center()
	await _move(at)
	await _button(at, true)
	await _button(at, false)


## Pick a row of the View menu, as a click on it does.
func _view(name: String) -> void:
	var menu := m.ui.view.get_popup()
	menu.index_pressed.emit(m.ui.view._names.find(name))
	await _frames()


func _moods() -> void:
	m.open_scene("seed")
	await _rooms_found()
	m.ui.view.switch("rooms", true)
	m.ui.room_panel.select(m.rooms.rooms.list[0])
	await _frames(3)
	var controls := m.moods.controls
	var crypt := RoomMood.clean(RoomMood.PRESETS[2].mood)
	await _press_control(controls._presets.get_child(3))
	t.check(m.moods.mood_of(m.ui.room_panel.selected) == crypt and m.world.room_settings.size() == 1, "mood: a click on a preset")
	t.check(m.moods.view._boxes > 0 and m.moods.sound._sound == "drone", "mood: drawn and heard")
	await _rooms_found()
	var drawn: RoomMoodView.Drawn = m.moods.view._drawn.values()[0]
	var light := drawn.lights[0]
	controls._sliders.bright.value = 1.0
	t.check(drawn.lights[0] == light and light.ambient_color_energy == 1.0
			and m.moods.mood_of(m.ui.room_panel.selected) == crypt, "mood: a slider only previews")
	controls._sliders.bright.drag_ended.emit(true)
	await _rooms_found()
	t.check(m.moods.mood_of(m.ui.room_panel.selected).bright == 1.0 and drawn.lights[0] == light, "mood: set on release")
	await _key(KEY_Z, true)
	await _rooms_found()
	t.check(m.moods.mood_of(m.ui.room_panel.selected) == crypt and is_equal_approx(controls._sliders.bright.value, crypt.bright),
			"mood: Ctrl+Z")
	t.check(JsonText.parse(BuildingExport.export_text(m.file)).rooms[0].mood.fog == crypt.fog, "mood: in the exported file")
	m.ui.view.switch("rooms", false)
	t.check(m.moods.sound._sound == "", "mood: silent with the panel shut")

	m.player.start = Vector3(0, 0.6, 2)
	m.player.toggle()
	await _frames(20)
	t.check(m.moods.sound._sound == "drone", "mood: heard inside in Play")
	m.player.position = Vector3(20, 0.1, 0)
	await _frames(20)
	t.check(m.moods.sound._sound == "", "mood: not outside")
	await _key(KEY_ESCAPE)
	m.player.start = Player.START
	m.open_scene("seed")
	t.check(m.moods.view._boxes == 0, "mood: another building starts clean")

	m.day.keep_daylight = true
	m.advance_segment()
	await _frames(300)
	t.check(m.day._hour == DayRig.DAYLIGHT and not m.day.is_processing(), "sun: keeps daylight")
	m.day.keep_daylight = false
	await _frames(300)
	t.check(m.day._hour == DayCycle.hour_of(m.segment), "sun: back to the clock")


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


func _opens_doors() -> void:
	m.open_scene("seed")
	m.camera.yaw = PI  # looking along +z
	m.camera.look()
	await _frames(2)
	var drawn := m.blocks.triangles
	m.player.toggle()
	m.player.position = Vector3(0, 0.55, 8)
	await _frames(20)
	t.check(not m.ui.use_button.visible and m.player._body.clip == "idle", "doors: nothing within reach, no button")
	m.player.position = Vector3(0, 0.55, 3)
	await _hold(KEY_W, true)
	await _frames(5)
	t.check(m.player._body.clip == "jog", "kori: runs")
	await _frames(55)
	await _hold(KEY_W, false)
	await _frames(2)
	t.check(m.ui.use_button.visible and m.ui.use_button.text.ends_with("Open door"), "doors: the button names the door")
	await _key(KEY_E)
	await _frames(40)
	t.check(m.player.position.z < 4 and m.ui.use_button.text.ends_with("Close door"), "doors: E opens it, away from the player")
	await _hold(KEY_W, true)
	await _frames(35)
	await _hold(KEY_W, false)
	t.check(m.player.position.z > 4.8, "doors: and the player walks out (%.1f m)" % m.player.position.z)
	m.player.position = Vector3(0, 0.55, 5.2)
	await _frames(2)
	var at := m.ui.use_button.get_global_rect().get_center()
	await _move(at)
	await _button(at, true)
	await _button(at, false)
	await _frames(40)
	t.check(m.ui.use_button.text.ends_with("Open door"), "doors: a click on the button shuts it")
	await _hold(KEY_S, true)
	await _frames(40)
	await _hold(KEY_S, false)
	t.check(m.player.position.z > 4, "doors: shut, it is solid again")
	await _key(KEY_E)
	await _frames(40)
	m.player.position = Vector3(0, 0.55, 4)
	await _frames(2)
	await _key(KEY_E)
	await _frames(40)
	t.check(m.doors.doors.values()[0].open == 1, "doors: never shut on the player")
	await _key(KEY_ESCAPE)
	t.check(not m.ui.use_button.visible and m.doors.get_children().all(func(n: Node) -> bool: return n.is_queued_for_deletion())
			and m.blocks.triangles == drawn, "doors: back in the walls after Play")

	# A swing door of the Machines tab, not linked to anything.
	_empty()
	m.world.place(TestRun.block(-6, 0, -6, 6, 1, 6), "stone")
	var door := m.world.place_decor(MachineCatalog.part_json("mech_door", Vector3(0, 0.5, 0), 0))
	m.changed()
	m.pawn.put(Vector3(-5, 0.5, -5))  # out of the door's way
	m.player.start = Vector3(0, 0.6, 1.2)
	m.player.toggle()
	await _frames(20)
	await _key(KEY_E)
	await _frames(90)
	t.check(m.machines.sim.openness(door) == 1 and absf(m.player.position.z - 1.2) < 0.05,
			"doors: a swing door opens by hand, away from the player")
	await _key(KEY_E)
	m.player.position = Vector3(0, 0.6, 2.6)
	await _frames(90)
	t.check(m.machines.sim.openness(door) == 0, "doors: and shuts once they step clear")
	await _key(KEY_ESCAPE)
	m.player.start = Player.START


func _climbs() -> void:
	# A template placed by hand, and the pawn sent to bed on an upper floor.
	_empty({dist = 45.0})
	m.tools.pick(Kind.BLUEPRINT, "Four-story house")
	await _click(Vector3(0, 0, 0))
	t.check(m.world.pieces.size() == 27 and m.world.decor.size() == 14, "template: one click places the house")
	m.pawn.put(Vector3(-2, 0, 8))
	m.segment = 7
	m.advance_segment()
	await _arrival()
	t.check(m.pawn._cut_off.is_empty() and absf(m.pawn._floor - 6.5) < 0.1, "template: the pawn walks upstairs to bed (%.1f m)" % m.pawn._floor)
	m.segment = 0

	# Up the first flight, which rises towards +x from (-1, 0.5, -3).
	m.player.toggle()
	m.camera.yaw = -PI / 2  # looking along +x
	m.camera.look()
	m.player.position = Vector3(-2, 0.55, -3)
	await _frames(5)
	await _hold(KEY_W, true)
	await _frames(130)
	await _hold(KEY_W, false)
	t.check(m.player.position.y > 3.4, "play: up the stairs to the first floor (%.1f m)" % m.player.position.y)
	# The ladder from the top floor to the roof, at (4, -3.9).
	m.camera.yaw = 0  # looking along -z
	m.camera.look()
	m.player.position = Vector3(4, 9.55, -2.5)
	await _frames(5)
	await _hold(KEY_W, true)
	await _frames(150)
	await _hold(KEY_W, false)
	t.check(m.player.position.y > 12.4, "play: up the ladder (%.1f m)" % m.player.position.y)
	await _hold(KEY_S, true)
	await _frames(20)
	await _hold(KEY_S, false)
	await _frames(20)
	t.check(m.player.is_on_floor() and absf(m.player.position.y - 12.5) < 0.05 and m.player.position.z > -3,
			"play: and off it onto the roof (%.1v)" % m.player.position)
	await _key(KEY_ESCAPE)

	_empty()
	m.tools.pick(Kind.WALL, "wall")
	await _drag(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	m.tools.pick(Kind.PIECE, "ladder")
	await _click(Vector3(0.1, 1.2, 0.075))
	await _click(Vector3(1.1, 0, 0.3))
	var ladders: Array = m.world.pieces.values()
	t.check(ladders.size() == 2 and ladders.all(func(p: BuildWorld.PieceNode) -> bool:
		return absf(p.pos.z - 0.125) < 1e-3 and absf(p.pos.y - 1) < 1e-3), "ladder: leans on the wall clicked, or beside the floor clicked")


func _budget() -> void:
	_empty()
	t.check(m.budget.total == 0 and m.ui.budget.text.text == "Build budget 0 / 1,000", "budget: an empty plot is free")
	m.tools.pick(Kind.DECOR, "chair")
	await _click(Vector3(1, 0, 1))
	t.check(m.budget.total == Budget.of_decor("chair"), "budget: placing a chair counts at once (%d)" % m.budget.total)
	m.undo()
	t.check(m.budget.total == 0, "budget: undo takes it off")
	m.ui._show_export()
	t.check(not m.ui._export_heavy.visible, "budget: no warning at export under the cap")
	m.world.place(TestRun.block(0, 0, 0, 4, 1, 4), "wood")
	for i in 100:
		m.world.place_decor(MachineCatalog.part_json("logic_lever", Vector3(i % 10, 0.5, i / 10), 0))
	m.changed()
	m.ui._show_export()
	t.check(m.budget.total > Budget.CAP, "budget: many machines go over (%d)" % m.budget.total)
	t.check(m.ui._export_heavy.visible and m.ui.budget.text.text.contains("slowly"), "budget: over it warns, also at export")
	await _frames(2)
	t.check(root.get_visible_rect().encloses(m.ui.budget.get_global_rect()), "budget: the longer warning stays on screen")
	const PATH := "user://test-heavy.json"
	t.check(m.export_building(PATH, "Delver"), "budget: over it still exports")
	DirAccess.remove_absolute(PATH)
	m.ui._export.hide()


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
