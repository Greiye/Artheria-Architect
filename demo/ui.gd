## Builder UI: top bar, segment panel and bottom dock (tabs, groups, tools, material,
## height, thickness), file dialogs and the export panel.
class_name BuilderUi
extends CanvasLayer

const Kind := BuildTools.Kind
const PANEL := Color(0.07, 0.09, 0.10, 0.90)
const BUTTON := Color(0.14, 0.17, 0.18, 0.95)
const CHOSEN := Color(0.10, 0.35, 0.34, 0.95)
const ACCENT := Color(0.16, 0.75, 0.72)
const TABS: Array[String] = ["Build", "Edit", "Furnish", "Machines", "Blueprints", "Terrain", "Power", "Generate"]
const GROUPS := {
	"Build": ["Structure", "Floors", "Roofs", "Castle", "Ruins", "Blocks", "Liquids", "Parkour"],
	"Furnish": ["Tables & seats", "Beds & storage", "Kitchen & food", "Light & fire", "Decor", "Work",
			"Weapons & armor", "Loot & books", "Plants", "Farm & street", "Temple & tomb", "Building parts"],
	"Machines": ["Signals", "Sources", "Rotation", "Clockwork", "Moving", "Traps", "Pipes", "Ready-made"],
	"Power": ["Wiring", "Supply", "Switches", "Devices"],
}
const DOCK := 192.0
const DOCK_PICTURES := 264.0  ## Furnish, whose buttons have pictures
const PIECE_HINT := "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy."
const LADDER_HINT := "Click a wall, or the floor beside one: it leans flat on it. To get up a floor, delete a 1 x 1 m hole above it. Ladders stack."
const STRUCTURE: Array[String] = [
	"floor", "floorS", "wall", "halfWall", "beam", "pole", "poleS", "roof30", "roof45",
	"stairs", "stairs1", "stairsHalf", "ladder", "ladder3",
	"gable30", "gable30Block", "gable30Wide", "gable30Half", "gable45", "gable45Block", "gable45Wide",
	"gable45Half", "ridge30", "ridge45", "hip30", "hip45", "valley30", "valley45", "eave30", "eave45",
	"doorFrame", "doorOpen", "doorOpenWide", "windowFrame",
]
const ROOFTOPS := [
	[BuildTools.Kind.PIECE, "dormer45", "Dormer", "Click a slope of 30, 45 or 60 degrees: a window with a little roof looks down it. Material sets its covering."],
	[BuildTools.Kind.PIECE, "chimney", "Chimney", "Click a roof or anything flat. Edit > Stretch makes it higher."],
]
const PARKOUR: Array[String] = ["balanceBeam", "bar", "pipe", "climbPole", "handhold", "log", "zipLine"]

## Colours of the paint tool. None may equal a material's: BuilderCatalog.look reads
## those as that material.
const PAINTS := {
	"White": "#f2efe6", "Grey": "#8a8d92", "Black": "#2b2b30", "Red": "#b8322a", "Orange": "#d9772b",
	"Yellow": "#e3b93c", "Green": "#4f8f3e", "Teal": "#2f8f8a", "Blue": "#2f62b5", "Purple": "#7446a3",
	"Pink": "#d77fa1", "Brown": "#7a4a2a",
}
const CLOCKWORK: Array[String] = ["mech_treadle", "mech_weight", "mech_bell", "mech_hourglass", "mech_water_clock", "mech_ratchet", "mech_counterweight",
		"mech_cam", "mech_rod", "mech_escapement", "mech_governor", "mech_block", "mech_sluice"]
const EXAMPLES := {
	"seed": "Seed house",
	"yard": "Parkour yard",
	"tavern": "Tavern",
	"gatehouse": "Gatehouse: levers, gates and a portcullis",
	"fortress": "Fortress: every castle piece, with a counterweight for the drawbridge",
	"towers": "Round towers: a keep, and a wall with a round corner",
	"glasshouse": "Glasshouse: slate, clay tile, copper and glass",
	"mill": "Mill: a windmill and a treadwheel grind grain",
	"traps": "Trap hall: a corridor to walk in Play",
	"works": "Machine hall: blades, a crusher and a boulder on one windmill",
	"vault": "Vault: a shock floor and turrets, with a relay to cut the power",
	"arcane": "Mana vault: a crank fills a crystal, and a glyph plate looses it on a shock floor",
	"pools": "Pools: water, lava and acid",
	"castle": "Castle: a gate and drawbridge that shut at night, and a lift up the tower",
	"cranes": "Crane yard: workers turn a crane and a mill",
	"cistern": "Cistern: a windmill pumps a well dry, and a lever floods a pit",
	"workshop": "Workshop: a mixer, a press and a saw bench on one windmill",
	"bakery": "Bakery: belts carry grain to a millstone, flour to a mixer and dough to a cask",
	"steam": "Engine house: steam runs a saw bench, its own water pump and its timber belt",
	"clocktower": "Clock tower: a treadle, a drop weight, a bell, an hourglass and a sluice open the way",
	"watermill": "Water mill: a fall, a stream, a windmill to add sails to, and gauges",
	"hideout": "Hideout: a sliding bookcase, a turning floor and a drawbridge, built from blocks",
}

var m: Main
var tab := "Build"
var group := {"Build": "Structure", "Furnish": "Tables & seats", "Machines": "Signals", "Power": "Wiring"}  ## chosen group per tab
var hint: Label
var use_button: Button  ## in Play: what E does here
var top_left: HBoxContainer
var top_right: HBoxContainer
var segment_panel: VBoxContainer
var room_panel: RoomPanel
var trade_panel: TradePanel
var part_panel: PartPanel
var hover_card: HoverCard
var rooms_button: Button
var trades_button: Button
var cutaway_button: Button
var dock: PanelContainer
var budget := BudgetMeter.new()

var _cost: Label
var _perf: Label
var _undo: Button
var _redo: Button
var _play: Button
var _segment: Label
var _status: Label
var _groups: HFlowContainer
var _tool_grid: HFlowContainer
var _find := LineEdit.new()
var _thumbs := Thumbs.new()
var _choices: Array = []  # [button, value, Callable that gives the current value]
var _tool_buttons: Array = []  # the same, for the tools of the open tab
var _swatches: Dictionary[String, Button] = {}
var _selected: HBoxContainer
var _materials: Control
var _look_title := label("Material")
var _paints: Dictionary[String, Button] = {}  # by colour
var _any_color := ColorPickerButton.new()
var _rows: Dictionary[String, Control] = {}  # options that only some tools have
var _files := FileDialog.new()
var _on_file: Callable
var _export: CenterContainer
var _export_name: LineEdit
var _export_front: OptionButton
var _export_district: OptionButton
var _export_heavy: Label
# Shared style boxes.
var _plain := _box(BUTTON)
var _marked := _box(CHOSEN, 1)


func _init(main: Main) -> void:
	m = main


func _ready() -> void:
	var theme := _theme()
	var root := _full(theme)
	_build_top(root)
	_build_dock(root)
	_build_export(root)
	use_button = button("", m.player.use, "The E key does the same")
	use_button.visible = false
	use_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	use_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	use_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	use_button.add_theme_font_size_override("font_size", 20)
	use_button.add_theme_stylebox_override("normal", _marked)
	root.add_child(use_button)
	var demo := m.machines.demo
	demo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	demo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	demo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	demo.offset_right = -10
	root.add_child(demo)
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.file_selected.connect(func(path: String) -> void: _on_file.call(path))
	add_child(_files)
	rebuild_tools()


func _full(theme: Theme) -> Control:
	var root := Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	return root


# ---------- looks ----------
static func _box(bg: Color, border := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = ACCENT
	box.set_border_width_all(border)
	box.set_corner_radius_all(6)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


func _theme() -> Theme:
	var t := Theme.new()
	for type: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, _plain)
		t.set_stylebox("hover", type, _box(Color(0.20, 0.24, 0.25, 0.95)))
		t.set_stylebox("pressed", type, _marked)
		t.set_stylebox("disabled", type, _box(Color(0.10, 0.11, 0.12, 0.7)))
		t.set_color("font_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, Color(0.5, 0.52, 0.55))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL))
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_font_size("font_size", "Label", 14)
	for type: String in ["HBoxContainer", "VBoxContainer"]:
		t.set_constant("separation", type, 6)
	t.set_constant("h_separation", "GridContainer", 6)
	t.set_constant("v_separation", "GridContainer", 6)
	return t


static func button(text: String, on_press: Callable, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE  # or Space in Play would press it
	b.pressed.connect(on_press)
	return b


static func toggle(text: String, on: bool, on_toggle: Callable, tooltip := "") -> Button:
	var b := button(text, func() -> void: pass, tooltip)
	b.toggle_mode = true
	b.button_pressed = on
	b.toggled.connect(on_toggle)
	return b


static func label(text: String, size := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


## 12345 to "12,345".
static func grouped(n: int) -> String:
	var s := str(absi(n))
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return "-" + s if n < 0 else s


# ---------- layout ----------
func _build_top(root: Control) -> void:
	top_left = HBoxContainer.new()
	top_left.position = Vector2(10, 10)
	root.add_child(top_left)
	_undo = button("Undo", m.undo, "Ctrl+Z")
	_redo = button("Redo", m.redo, "Ctrl+Y")
	_play = button("Play", m.player.toggle,
			"WASD move, Shift sprint, Space jump, E open doors, use levers, pick up or drop, Esc return to build")
	rooms_button = toggle("Rooms", false, _show_rooms, "Closed, roofed rooms: what they are and how good")
	cutaway_button = toggle("Cutaway", false, func(on: bool) -> void: m.cutaway.on = on,
			"See into the room you look at: hides its roof and the walls in front (C). Shift+PgUp/PgDn: next storey")
	var walls := toggle("Walls down", m.walls_down, m.set_walls_down, "Hide roofs and upper walls")
	var either := ButtonGroup.new()  # one or the other, or neither
	either.allow_unpress = true
	for b: Button in [walls, cutaway_button]:
		b.button_group = either
	for b: Button in [
		_undo, _redo, walls, cutaway_button,
		toggle("Textures", true, m.set_details, "Textures, frames, corner stones and footings; off = flat colours"),
		toggle("React", true, m.reactions.set_reacting, "Paths, windows and doors open walls. X on one turns it back"),
		rooms_button,
		button("New", m.open_empty),
		_examples(),
		_play,
	]:
		top_left.add_child(b)

	top_right = HBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right.position = Vector2(-10, 10)
	root.add_child(top_right)
	_cost = label("Cost 0")
	top_right.add_child(_cost)
	top_right.add_child(button("Save", _ask_file.bind(FileDialog.FILE_MODE_SAVE_FILE, "*.json ; Build-world save",
			m.save_world, "building.build-world.json")))
	top_right.add_child(button("Load", _ask_file.bind(FileDialog.FILE_MODE_OPEN_FILE, "*.json ; Building file / save",
			m.open_path)))
	top_right.add_child(button("Export building", _show_export))
	for bar: HBoxContainer in [top_left, top_right]:  # both have to fit in 1152 px
		bar.add_theme_constant_override("separation", 3)
		for part: Control in bar.get_children():
			part.add_theme_font_size_override("font_size", 14)

	_perf = label("", 12)
	_perf.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_perf.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_perf.position = Vector2(-10, 50)
	root.add_child(_perf)
	budget.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	budget.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	root.add_child(budget)
	budget.offset_right = -10
	budget.offset_left = -10 - budget.custom_minimum_size.x
	budget.offset_top = 74

	part_panel = PartPanel.new(m)
	root.add_child(part_panel)
	hover_card = HoverCard.new(m)
	root.add_child(hover_card)

	var panel := PanelContainer.new()
	panel.position = Vector2(10, 56)
	root.add_child(panel)
	segment_panel = VBoxContainer.new()
	panel.add_child(segment_panel)
	segment_panel.minimum_size_changed.connect(panel.reset_size)
	_segment = label("", 15)
	segment_panel.add_child(_segment)
	_status = label("", 12)
	segment_panel.add_child(_status)
	var row := _row(segment_panel)
	row.add_child(button("Advance segment", m.advance_segment))
	row.add_child(toggle("Auto-maintain", true, func(on: bool) -> void: m.pawn.auto_maintain = on,
			"8 s idle: pawn seeks the current segment's station"))
	row.add_child(toggle("Keep daylight", false, func(on: bool) -> void: m.day.keep_daylight = on,
			"Build in daylight at any time. The clock goes on."))
	trades_button = toggle("Trades", false, _show_trades, "What the building makes, needs and lacks in a day")
	row.add_child(trades_button)
	room_panel = RoomPanel.new(m.rooms)
	room_panel.visible = false
	segment_panel.add_child(room_panel)
	trade_panel = TradePanel.new(m)
	segment_panel.add_child(trade_panel)


func _show_rooms(on: bool) -> void:
	m.rooms.shown = on
	room_panel.visible = on
	if on:
		trades_button.button_pressed = false


## One list at a time, or they run into the dock.
func _show_trades(on: bool) -> void:
	trade_panel.visible = on
	if on:
		rooms_button.button_pressed = false


## The built-in scenes, in the order of their keys.
func _examples() -> MenuButton:
	var b := MenuButton.new()
	b.text = "Examples"
	b.flat = false
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Built-in scenes, also the first ten on keys 0 to 9"
	var names := EXAMPLES.keys()
	for i in names.size():
		b.get_popup().add_item("%s  %s" % [i if i < Main.SCENE_KEYS.size() else " ", EXAMPLES[names[i]]])
	b.get_popup().index_pressed.connect(func(i: int) -> void: m.open_scene(names[i]))
	return b


static func _row(parent: Control, separation := 6) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


func _build_dock(root: Control) -> void:
	dock = PanelContainer.new()
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	root.add_child(dock)
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 12)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	dock.add_child(margin)
	var halves := _row(margin, 18)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(left)
	var tabs := _row(left, 3)
	_always(tabs, "Select", Kind.SELECT, "select",
			"Click something, or drag a rectangle. Delete removes it, drag or arrow keys move it, Shift adds, double-click takes the whole wall or floor.")
	_always(tabs, "Delete", Kind.CARVE, "carve", "Click to delete. What nothing holds up any more falls. Ctrl+Z brings it back.")
	tabs.add_child(VSeparator.new())
	for t in TABS:
		_choice(tabs, t, t, func() -> String: return tab, func(v: String) -> void: tab = v, rebuild_tools)
	for b in tabs.get_children():
		b.add_theme_font_size_override("font_size", 14)
	_groups = HFlowContainer.new()  # wraps: Furnish has more groups than fit one row
	_groups.add_theme_constant_override("h_separation", 6)
	_groups.add_theme_constant_override("v_separation", 4)
	left.add_child(_groups)
	add_child(_thumbs)
	_find.placeholder_text = "Search all"
	_find.tooltip_text = "By name, kind, set or station, such as: barrel, tavern, wall light, cook"
	_find.custom_minimum_size.x = 150
	_find.clear_button_enabled = true
	_find.keep_editing_on_text_submit = false
	_find.text_changed.connect(func(_typed: String) -> void: rebuild_tools())
	_find.set_meta("tab", "Furnish")
	_groups.add_child(_find)
	for of: String in GROUPS:
		for g: String in GROUPS[of]:
			var b := _choice(_groups, g, g, func() -> String: return "" if _searching() else group[of],
					func(v: String) -> void:
						group[of] = v
						_find.clear(), rebuild_tools)
			b.set_meta("tab", of)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_tool_grid = HFlowContainer.new()  # wraps, so long names can't push the options off the screen
	_tool_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_tool_grid)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 300
	halves.add_child(right)
	right.add_child(_look_title)
	var swatches := HFlowContainer.new()
	swatches.add_theme_constant_override("h_separation", 5)
	swatches.add_theme_constant_override("v_separation", 5)
	right.add_child(swatches)
	_materials = swatches
	for mat in Catalog.MATERIAL_ORDER:
		var b := button("", func() -> void:
			m.tools.mat = mat
			refresh_buttons(), Catalog.materials[mat].name)
		b.custom_minimum_size = Vector2(32, 30)
		_swatches[mat] = b
		swatches.add_child(b)
	var colors := HFlowContainer.new()
	colors.add_theme_constant_override("h_separation", 5)
	colors.add_theme_constant_override("v_separation", 5)
	right.add_child(colors)
	_rows["Color"] = colors
	for name: String in PAINTS:
		var b := button("", _choose_paint.bind(PAINTS[name]), name)
		b.custom_minimum_size = Vector2(32, 26)
		_paints[PAINTS[name]] = b
		colors.add_child(b)
	_any_color.custom_minimum_size = Vector2(69, 26)
	_any_color.tooltip_text = "Any color"
	_any_color.edit_alpha = false
	_any_color.color = Color.html(m.tools.color)
	_any_color.color_changed.connect(func(c: Color) -> void: _choose_paint("#" + c.to_html(false)))
	colors.add_child(_any_color)
	_choice(colors, "No paint", "", func() -> String: return m.tools.color, func(v: String) -> void: m.tools.color = v)
	var t := m.tools
	var s := m.sites
	_options(right, "Height", {"1 m": 1, "2 m": 2, "3 m": 3, "4 m": 4}, t, "height")
	_options(right, "Thickness", {"Thin 0.15 m": true, "Block 0.5 m": false}, t, "thin")
	var skins := {}
	for i in Liquids.SKINS.size():
		skins[Liquids.SKINS[i].name] = i
	_options(right, "Liquid", skins, m.liquid_tools, "skin")
	_options(right, "Pitch", {"30°": 30, "45°": 45, "60°": 60}, s, "roof_pitch")
	_options(right, "Brush", {"1.5 m": 1.5, "3 m": 3.0, "5 m": 5.0, "8 m": 8.0}, s, "brush_size")
	_options(right, "Strength", {"Gentle": 0.25, "Medium": 0.5, "Strong": 1.0}, s, "brush_strength")
	var w := m.weather
	_options(right, "Size", {"Small": "small", "Medium": "medium", "Large": "large"}, w, "size")
	_options(right, "Speed", {"Gentle": 0.25, "Medium": 0.5, "Strong": 1.0}, w, "strength")
	var sizes := {}
	for size: String in HouseGen.SIZES:
		sizes["%d x %d m" % [HouseGen.SIZES[size].x / 2, HouseGen.SIZES[size].y / 2]] = size
	_options(right, "Footprint", sizes, m.houses, "size")
	_options(right, "Floors", {"1": 1, "2": 2}, m.houses, "floors")
	_selected = _row(right, 5)
	for b: Array in [["Delete", m.select.delete, "Delete key"], ["Copy", m.select.copy, "Takes a copy in hand"],
			["Whole building", m.select.whole_building, "Select everything it belongs to"]]:
		_selected.add_child(button(b[0], b[1], b[2]))
	hint = label("Drag between grid points to draw a wall. R rotates.", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(hint)


func _choose_paint(css: String) -> void:
	m.tools.color = css
	refresh_buttons()


## A button that stays marked while its value is the current one.
func _choice(parent: Control, text: String, value: Variant, current: Callable, choose: Callable,
		then := refresh_buttons) -> Button:
	var b := button(text, func() -> void:
		choose.call(value)
		then.call())
	_choices.append([b, value, current])
	parent.add_child(b)
	return b


## A tool that is there on every tab.
func _always(parent: Control, text: String, kind: Kind, id: String, tip: String) -> void:
	_choice(parent, text, [kind, id], func() -> Array: return [m.tools.kind, m.tools.id], func(_v: Array) -> void:
		m.tools.pick(kind, id)
		m.say(tip)).tooltip_text = tip


## Tells what is selected and offers what to do with it.
func refresh_selection() -> void:
	var some := m.select.count() > 0
	for b: Button in _selected.get_children():
		b.disabled = not some
	part_panel.refresh()


## A labelled row of choices for one property of a tool node.
func _options(parent: Control, title: String, values: Dictionary, of: Node, property: String) -> void:
	var row := _row(parent, 5)
	row.add_child(label(title))
	for text: String in values:
		_choice(row, text, values[text], of.get.bind(property), func(v: Variant) -> void: of.set(property, v))
	_rows[title] = row


# ---------- tools ----------
## [kind, id, label, hint] of the open tab and group.
func _tools() -> Array:
	var tools := []
	match [tab, group.get(tab, "")]:
		["Build", "Structure"]:
			tools = [
				[Kind.ROOM, "room", "Room", "Drag a rectangle: perimeter walls + floor."],
				[Kind.WALL, "wall", "Wall", "Drag between grid points to draw a wall."],
				[Kind.FLOOR, "floor", "Floor", "Drag a rectangle to lay one floor. Start on a floor to extend it, or on a wall top for the next storey."],
			]
			for id in STRUCTURE:
				var ladder := Catalog.pieces[id].shape == "ladder"
				tools.append([Kind.PIECE, id, Catalog.pieces[id].name, LADDER_HINT if ladder else PIECE_HINT])
		["Build", "Floors"]:
			tools = [[Kind.FLOOR, "floor", "Drag a floor", "Drag a rectangle to lay one floor. Start on a floor to extend it, or on a wall top for the next storey."]]
			for id: String in FloorDrag.BLOCKS:
				tools.append([Kind.FLOOR, id, FloorDrag.BLOCK_NAMES[id],
						"Click to lay it: flush with the ground, or on a wall top. Click the side of a floor to carry it on."])
			for id: String in ["floor", "floorS"]:
				tools.append([Kind.PIECE, id, "Thin " + Catalog.pieces[id].name.to_lower(), PIECE_HINT])
		["Build", "Roofs"]:
			tools = [
				[Kind.ROOF, "gable", "Gable roof", "Click a building, or drag over part of it. Material sets the covering, R turns the ridge. Delete removes a roof."],
				[Kind.ROOF, "hip", "Hip roof", "Click a building, or drag over part of it. Material sets the covering. Delete removes a roof."],
			]
			tools.append_array(ROOFTOPS)
		["Build", "Castle"]:
			tools = TowerTool.tools()
			tools.append([Kind.PIECE, "grate", "Grate", "Click to place, best in iron. Edit > Stretch makes it up to 10 m wide and high. Machines > Attach hangs it on a piston, which slides it."])
			tools.append([Kind.PIECE, "buttress", "Buttress", "Click a wall as high as it should hold: it rises to there from the floor. A wall can go on from its top as if that were the ground."])
			tools.append([Kind.PIECE, "spire4", "Spire", "Click a round tower: it goes on top, as wide as the tower. Material sets the covering. Edit > Stretch makes it higher."])
			for row: Array in ROOFTOPS:
				tools.append(row)
			for span in Braces.SPANS:
				tools.append([Kind.PIECE, "arch%d" % span, "Flying arch %d m" % span,
						"Click a wall where its top should meet it, or a pier for its foot (R turns it). It carries support across, and two make a full arch."])
		["Build", "Blocks"]:
			tools = _stamps("blocks", func(_id: String) -> String: return "Click to stamp blocks. R rotates.")
		["Build", "Liquids"]:
			tools = [
				[Kind.FILL, "fill", "Fill basin", "Click inside a basin: it fills up to that level. Each click on the surface adds half a metre."],
				[Kind.POUR, "pour", "Liquid block", "Click for one block, or drag a rectangle. Liquid stays where you put it."],
				[Kind.RESKIN, "reskin", "Change liquid", "Click a pool to turn all of it into the liquid chosen here."],
				[Kind.DRAIN, "drain", "Drain", "Click a pool to empty it. Delete takes one block."],
			]
		["Build", "Ruins"]:
			for id in Catalog.pieces:
				if Catalog.pieces[id].tags.has("ruin"):
					tools.append([Kind.PIECE, id, Catalog.pieces[id].name, PIECE_HINT])
		["Build", "Parkour"]:
			tools = _stamps("parkour", func(id: String) -> String:
				return "Square 0.5 m-grid module. Adjacent modules merge faces; static collision supports traversal. R rotates." \
						if id.begins_with("module") else "Parkour obstacle stamp with static traversal collision. R rotates.")
			for id in PARKOUR:
				tools.append([Kind.PIECE, id, Catalog.pieces[id].name, PIECE_HINT])
		["Edit", _]:
			tools = [
				[Kind.PAINT, "paint", "Paint", "Click any block, piece, roof, furniture or machine part to color it. Its material stays."],
				[Kind.REPLACE, "replace", "Replace", "Click to change the material, also a roof's covering. Paint stays."],
				[Kind.STRETCH, "stretch", "Stretch", StretchTool.HINT],
				[Kind.WEATHER, "decay", "Decay", "Hold and drag over walls and floors: grime, cracks and worn patches. Shift cleans."],
				[Kind.WEATHER, "overgrowth", "Overgrowth", "Hold and drag over walls and floors: moss, thickest on top. Shift cleans."],
				[Kind.WEATHER, "clean", "Clean", "Hold and drag to take decay and overgrowth off."],
			]
		["Furnish", _]:
			for id in _furnishings():
				var def := BuilderCatalog.decor[id]
				tools.append([Kind.DECOR, id, def.name, _decor_hint(def, id)])
		["Machines", _], ["Power", _]:
			tools = _machine_tools()
			for id in MachineCatalog.parts:
				var def := MachineCatalog.parts[id]
				if id in [Wires.TYPE, Wires.RUNE, "mech_walker"] or not group[tab] in _machine_groups(id, def.kind):
					continue
				tools.append([Kind.PART, id, def.name, def.hint + (" Hold H for a demo." if id == "mech_sail" else " Click a surface or another part. R turns it. Hold H for a demo."
						if def.kind == MachineCatalog.Kind.ROTATING else " Click the floor to place. R rotates."
						if def.floor_only else " Click a floor, wall or ceiling: it turns to suit it. F hangs it from the ceiling above the cursor, R turns it.")])
			if group[tab] == "Ready-made":
				for name: String in ExampleMachines.ABOUT:
					if not m.sites.blueprints.items.has(name):
						tools.append([Kind.BLUEPRINT, name, name, "Click to place it, R turns it 90°. " + ExampleMachines.ABOUT[name]])
		["Blueprints", _]:
			tools = [[Kind.COPY, "copy", "Copy", "Click a building to copy all of it, or drag a rectangle to copy one room."]]
			for name: String in m.sites.blueprints.templates():
				if not m.sites.blueprints.items.has(name):
					tools.append([Kind.BLUEPRINT, name, name,
							"Ready-made building. Click to place it, R turns it 90°. Change it like anything you built."])
			for name: String in m.sites.blueprints.names():
				tools.append([Kind.BLUEPRINT, name, name, "Click to place it. R turns it 90°."])
		["Terrain", _]:
			tools = [
				[Kind.TERRAIN, "raise", "Raise", "Hold and drag to raise the ground. Shift lowers."],
				[Kind.TERRAIN, "lower", "Lower", "Hold and drag to lower the ground. Shift raises. Buildings that lose their footing fall."],
				[Kind.TERRAIN, "flatten", "Flatten", "Drag from the height you want to level the ground to it."],
				[Kind.TERRAIN, "smooth", "Smooth", "Hold and drag to soften slopes."],
				[Kind.FOUNDATION, "foundation", "Foundation", "Drag a rectangle: blocks fill up from the ground to a level top you can build on."],
				[Kind.CELLAR, "cellar", "Cellar", "Drag a rectangle: digs a room and lines it with the material. Height sets the depth."],
			]
			for i in Terrain.LAYERS.size():
				var name: String = Terrain.LAYERS[i].name
				tools.append([Kind.TERRAIN, "paint%d" % i, name, "Drag to paint %s." % name.to_lower()])
		["Generate", _]:
			for id: String in HouseGen.THEMES:
				tools.append([Kind.HOUSE, id, HouseGen.THEMES[id].name,
						"A whole building with rooms, doors and furniture, different every time. Click to place it, R turns it 90°. Change it like anything you built."])
	return tools


## Use, Link and Adjust, with Wire where it belongs.
func _machine_tools() -> Array:
	var wire := [Kind.WIRE, "wire", "Wire", MachineCatalog.parts[Wires.TYPE].hint + " Shift takes it up."]
	var runes := [Kind.WIRE, "rune", "Rune line", MachineCatalog.parts[Wires.RUNE].hint + " Shift takes it up."]
	var tools := [
		[Kind.USE, "use", "Use", "Click a lever, button or crank to work it. Point at a rotating part, a wire or an electrical part to read its numbers."],
		[Kind.LINK, "link", "Link", "Drag from a part that sends a signal to the part it drives. Repeat to change or remove the link. Torches and lanterns can be linked too. Between two pulleys it stretches a belt, between electrical parts a cable, from a winch to a portcullis a rope, which can go over pulley blocks. Gates join a wire this way: gate to wire, or wire to gate."],
		[Kind.ADJUST, "adjust", "Adjust", "Click a gate to invert its output, or a timed part to change its time (Shift+click inverts it). Reverses a crank, worker, treadwheel, windmill or water wheel, sets the length of a crane's boom, how long an hourglass runs, how far a lift, bearing or piston goes, what a cask holds, whether a boiler or firebox starts full, and when a trap is ready again, and holds a door open until its signal."],
	]
	if group[tab] in ["Moving", "Clockwork"]:
		tools.append([Kind.ATTACH, "attach", "Attach", AttachTool.HINT])
	if tab == "Power" and group.Power == "Wiring":
		tools.push_front(runes)
		tools.push_front(wire)
	elif group[tab] in ["Signals", "Switches"]:
		tools.append(wire)
		tools.append(runes)
	return tools


## Where a part is listed: one group of Machines, and maybe one of Power.
static func _machine_groups(id: String, kind: MachineCatalog.Kind) -> Array[String]:
	const POWER := {
		"mech_dynamo": "Supply", "elec_battery": "Supply", "elec_crystal": "Supply", "mech_windmill": "Supply", "mech_hub": "Supply", "mech_sail": "Supply", "mech_water_wheel": "Supply", "mech_large_water_wheel": "Supply", "mech_treadwheel": "Supply", "mech_crank": "Supply", "mech_worker": "Supply", "mech_engine": "Supply", "steam_boiler": "Supply", "steam_firebox": "Supply",
		"elec_relay": "Switches", "logic_lever": "Switches", "logic_button": "Switches", "logic_night": "Switches", "logic_plate": "Switches", "logic_glyph": "Switches",
		"trap_shock": "Devices", "trap_turret": "Devices", "elec_insulator": "Wiring",
	}
	var groups: Array[String] = [_machine_group(id, kind)]
	if POWER.has(id):
		groups.append(POWER[id])
	return groups


static func _machine_group(id: String, kind: MachineCatalog.Kind) -> String:
	if id in CLOCKWORK:
		return "Clockwork"
	if id.begins_with("steam_"):
		return "Sources"
	if id in [FlowParts.PUMP, FlowParts.HOSE, "mech_conveyor"] or kind == MachineCatalog.Kind.FLOW:
		return "Pipes"
	if id.begins_with("elec_"):
		return ""
	if not Traps.row_of(id).is_empty() or kind in [MachineCatalog.Kind.TRIPWIRE, MachineCatalog.Kind.CHEST,
			MachineCatalog.Kind.TRAPDOOR] or id == "logic_hidden_plate":
		return "Traps"
	if kind in [MachineCatalog.Kind.DOOR, MachineCatalog.Kind.PORTCULLIS] or id in ["mech_winch", "mech_bridge", "mech_lift", "mech_crane", "mech_crate",
			"mech_bearing", "mech_piston", "mech_hanging_weight"]:
		return "Moving"
	if id == "mech_sail" or RotationParts.is_part(id) and RotationParts.is_source(RotationParts.PARTS[id].kind):
		return "Sources"
	return "Rotation" if kind == MachineCatalog.Kind.ROTATING else "Signals"


## What placing one adds to the build budget. Blocks join up, so they have no price each.
static func _points(kind: Kind, id: String) -> String:
	var n := Budget.of_piece(id) if kind == Kind.PIECE else Budget.of_decor(id) if kind in [Kind.DECOR, Kind.PART] else 0
	return "" if n == 0 else "Build budget: %d point%s" % [n, "" if n == 1 else "s"]


static func _stamps(of: String, hint_for: Callable) -> Array:
	return BuilderCatalog.stamps.keys().filter(func(id: String) -> bool: return BuilderCatalog.stamps[id].group == of
			).map(func(id: String) -> Array: return [Kind.STAMP, id, BuilderCatalog.stamps[id].name, hint_for.call(id)])


static func _decor_hint(def: BuilderCatalog.DecorDef, id := "") -> String:
	if BuilderCatalog.HOLDERS.has(id):
		return "Click a floor, wall or ceiling: it gets the post or bracket for it. F hangs it from the ceiling above the cursor, R turns it."
	if def.station != "":
		return "Station: %s. Click to place. R rotates. Pawn/NPCs use it on the segment clock." % def.station
	if def.pickupable:
		return "Small prop: click a table or shelf. In Play, E picks it up. R rotates."
	match def.rule:
		"wall": return "Click a wall. It hangs flat and faces the room."
		"ceiling": return "Click the floor below. It hangs from the ceiling or roof."
	return "Click to place furniture. R rotates."


func find(words: String) -> void:
	_find.text = words
	rebuild_tools()


func _searching() -> bool:
	return tab == "Furnish" and _find.text.strip_edges() != ""


## The chosen group, or what the search finds, best match first.
func _furnishings() -> Array:
	var all := BuilderCatalog.decor.keys()
	if not _searching():
		return all.filter(func(id: String) -> bool: return BuilderCatalog.decor[id].group == group.Furnish)
	var found := []
	for fit: int in [4, 3, 2, 1]:
		found.append_array(all.filter(func(id: String) -> bool: return BuilderCatalog.fit(id, _find.text) == fit))
	return found


## What sits on the dock moves with its height.
func _size_dock() -> void:
	var tall := DOCK_PICTURES if tab == "Furnish" else DOCK
	dock.offset_top = -tall
	use_button.offset_bottom = -tall - 20
	m.machines.demo.offset_bottom = -tall - 10
	trade_panel.set_height(TradePanel.HEIGHT - tall + DOCK)


func _add_picture(b: Button, id: String) -> void:
	b.custom_minimum_size = Vector2(96, 108)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = true
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 11)
	_thumbs.want(id, b)


func rebuild_tools() -> void:
	_size_dock()
	_thumbs.forget()
	for child in _tool_grid.get_children():
		child.queue_free()
	_tool_buttons.clear()
	_groups.visible = GROUPS.has(tab)
	for b: Control in _groups.get_children():
		b.visible = b.get_meta("tab") == tab
	if tab == "Blueprints":
		_tool_grid.add_child(button("Import...", _ask_file.bind(FileDialog.FILE_MODE_OPEN_FILE, "*.json ; Blueprint",
				m.sites.import_blueprint), "Add a blueprint file, also one downloaded from the web version"))
		_tool_grid.add_child(button("Open folder", m.sites.blueprints.show_in_file_manager,
				"The saved blueprint files, to rename or share"))
		var trash := button("Delete blueprint", m.sites.trash_blueprint, "Move the selected blueprint to the trash")
		trash.disabled = m.tools.kind != Kind.BLUEPRINT or not m.sites.blueprints.items.has(m.tools.id)
		_tool_grid.add_child(trash)
	if tab == "Generate":
		_tool_grid.add_child(button("Another one", m.houses.another, "Swap the building in hand for a new one"))
		var keep := button("Keep as blueprint", m.houses.keep, "Save the building in hand under Blueprints")
		keep.disabled = m.tools.kind != Kind.HOUSE
		_tool_grid.add_child(keep)
	for tool: Array in _tools():
		var b := button(tool[2], func() -> void:
			m.tools.pick(tool[0], tool[1])
			m.say(tool[3])
			if tab in ["Blueprints", "Generate"]:
				rebuild_tools()  # some buttons work on the chosen one
			else:
				refresh_buttons())
		b.custom_minimum_size = Vector2(104, 36)
		b.tooltip_text = PartInfo.tooltip(tool[1]) if tool[0] in [Kind.DECOR, Kind.PART] else _points(tool[0], tool[1])
		if tool[0] == Kind.DECOR:
			_add_picture(b, tool[1])
		_tool_buttons.append([b, tool[0], tool[1]])
		_tool_grid.add_child(b)
	refresh_buttons()


# ---------- refreshing ----------
func _mark(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _marked if on else _plain)


func refresh_buttons() -> void:
	m.tools.forget_ghost()
	var kind := m.tools.kind
	var brush := kind == Kind.TERRAIN
	_rows.Liquid.visible = kind in LiquidTools.TOOLS and kind != Kind.DRAIN
	_rows.Height.visible = not kind in LiquidTools.TOOLS and not kind in [Kind.ROOF, Kind.TERRAIN, Kind.COPY, Kind.BLUEPRINT, Kind.FOUNDATION, Kind.FLOOR,
			Kind.WEATHER, Kind.SELECT, Kind.CARVE, Kind.WIRE, Kind.HOUSE, Kind.PAINT]
	_rows.Footprint.visible = kind == Kind.HOUSE
	_rows.Floors.visible = kind == Kind.HOUSE
	_selected.visible = kind == Kind.SELECT
	refresh_selection()
	_rows.Color.visible = kind == Kind.PAINT
	_materials.visible = kind != Kind.PAINT
	_look_title.text = "Material" if _materials.visible else "Color"
	_rows.Thickness.visible = _rows.Height.visible and kind != Kind.CELLAR
	_rows.Pitch.visible = kind == Kind.ROOF
	_rows.Brush.visible = brush
	_rows.Strength.visible = brush
	_rows.Size.visible = kind == Kind.WEATHER
	_rows.Speed.visible = kind == Kind.WEATHER
	for c: Array in _choices:
		_mark(c[0], c[1] == c[2].call())
	for t: Array in _tool_buttons:
		_mark(t[0], t[1] == kind and t[2] == m.tools.id)
	for mat in _swatches:
		var color := Color.html(Catalog.materials[mat].color)
		_swatches[mat].add_theme_stylebox_override("normal", _box(color, 3 if mat == m.tools.mat else 0))
		_swatches[mat].add_theme_stylebox_override("hover", _box(color, 1))
	for css in _paints:
		_paints[css].add_theme_stylebox_override("normal", _box(Color.html(css), 3 if css == m.tools.color else 0))
		_paints[css].add_theme_stylebox_override("hover", _box(Color.html(css), 1))
	_play.text = "Stop" if m.player.playing else "Play"


func refresh_stats() -> void:
	var w := m.world
	_cost.text = "%s   Cost %s" % [m.file.name, grouped(BuilderOps.cost(w))]
	_perf.text = "chunks %d · tris %s · rebuild %.1f ms · cells %s walls %s pieces %d decor %d" % [
			m.blocks.chunk_count(), grouped(m.blocks.triangles), m.blocks.rebuild_ms, grouped(w.cells.size()),
			grouped(w.walls.size()), w.pieces.size(), w.decor.size()]
	budget.show_budget(m.budget)
	_undo.disabled = not w.can_undo()
	_redo.disabled = not w.can_redo()


func refresh_segment() -> void:
	_segment.text = "%s · pawn: %s%s" % [Stations.segment_label(m.segment),
			Stations.pawn_tag(m.segment, Stations.derive(m.world)), "" if m.pawn.auto_maintain else " · auto off"]
	_status.text = m.pawn.status()


## Only the segment panel stays, for captures.
func go_minimal() -> void:
	for part: Control in [top_left, top_right, _perf, budget, dock]:
		part.visible = false


# ---------- files ----------
func _ask_file(mode: FileDialog.FileMode, filter: String, on_file: Callable, name := "") -> void:
	_on_file = on_file
	_files.file_mode = mode
	_files.filters = [filter]
	if name != "":
		_files.current_file = name
	_files.popup_centered(Vector2i(800, 520))


func _build_export(root: Control) -> void:
	_export = CenterContainer.new()
	_export.set_anchors_preset(Control.PRESET_FULL_RECT)
	_export.visible = false
	root.add_child(_export)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(PANEL, 1))
	_export.add_child(panel)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 360
	panel.add_child(list)
	_export_name = LineEdit.new()
	_export_front = OptionButton.new()
	for f in BuildingExport.FRONTS:
		_export_front.add_item(f)
	_export_district = OptionButton.new()
	for d: String in ["anywhere"] + BuildingExport.DISTRICTS:
		_export_district.add_item(d)
	for part: Control in [label("Export building", 18), label("Name"), _export_name, label("Front (door side)"),
			_export_front, label("District (Iron Sparrow)"), _export_district]:
		list.add_child(part)
	_export_heavy = label("", 12)
	_export_heavy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_export_heavy.add_theme_color_override("font_color", BudgetMeter.RED)
	list.add_child(_export_heavy)
	var row := _row(list)
	for game: String in ["Delver", "Iron Sparrow"]:
		row.add_child(button("Export: " + game, _start_export.bind(game)))
	row.add_child(button("Close", _export.hide))


func _show_export() -> void:
	_export_name.text = m.file.name
	_export_front.selected = maxi(0, BuildingExport.FRONTS.find(m.file.front))
	_export_heavy.visible = m.budget.is_over()
	_export_heavy.text = "Over the build budget (%s of %s points). You can export it, but it may run slowly in the games." % [
			grouped(m.budget.total), grouped(Budget.CAP)]
	_export.show()


func _start_export(game: String) -> void:
	_ask_file(FileDialog.FILE_MODE_SAVE_FILE, "*.building.json ; Building file", func(path: String) -> void:
		m.file.name = _export_name.text
		m.file.front = BuildingExport.FRONTS[_export_front.selected]
		m.file.districts = [] if _export_district.selected <= 0 else \
				[BuildingExport.DISTRICTS[_export_district.selected - 1]]
		if m.file.vines == null:
			m.file.vines = 1
		if m.export_building(path, game):
			_export.hide(), BuildingExport.file_name(_export_name.text))
