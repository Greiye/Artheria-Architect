## What the building makes, needs and lacks in a day (see Trades). Worked out again after
## each edit while it is open.
class_name TradePanel
extends VBoxContainer

const LACKS := Color(0.95, 0.68, 0.22)
const SPARE := Color(0.45, 0.85, 0.55)
const QUIET := Color(0.72, 0.75, 0.77)
const HEIGHT := 330.0  ## more than this scrolls: the dock is below. See set_height

var day: Trades.Day

var _m: Main
var _height := HEIGHT
var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var stock := {}  ## goods on hand, carried from day to day: see Trades.advance
var _ran := -1.0  ## share of the last day that ran, -1 before any


func _init(main: Main) -> void:
	_m = main
	custom_minimum_size.x = 340
	visible = false
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	add_child(_scroll)
	_rows.minimum_size_changed.connect(_fit)
	visibility_changed.connect(refresh)


func set_height(most: float) -> void:
	_height = most
	_fit()


func _fit() -> void:
	_scroll.custom_minimum_size.y = minf(_height, _rows.get_combined_minimum_size().y)


func refresh() -> void:
	if not visible:
		return
	day = Trades.day_of(_m.world, _m.machines.turning.has_source)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if day.works.is_empty() and day.beds == 0:
		_say("Nobody works or sleeps here yet. Furnish > Stations has a forge and a bread oven, Machines > Rotation a millstone and a saw bench.", QUIET)
		_no_recipes()
		return
	for w in day.works:
		_say(w.name + (" x %d" % w.count if w.count > 1 else "")
				+ ("" if w.idle == 0 else ": no power" if w.idle == w.count else ": %d without power" % w.idle),
				LACKS if w.idle > 0 else Color.WHITE)
	_say("Beds for %d, work for %d" % [day.beds, day.hands], QUIET)
	if not day.goods.is_empty():
		_table()
		_stock_row()
	if not day.works.is_empty() and day.stores == 0:
		_say("Nowhere to keep materials: add a shelf, chest or barrel.", LACKS)
	if day.counters == 0 and day.works.any(func(w: Trades.Work) -> bool: return w.idle < w.count):
		_say("No counter to sell from: add a market stall.", LACKS)
	_no_recipes()


func _stock_row() -> void:
	var row := HBoxContainer.new()
	_rows.add_child(row)
	row.add_child(_button("Run a day", func() -> void:
		day = Trades.day_of(_m.world, _m.machines.turning.has_source)
		_ran = Trades.advance(day, stock)
		refresh()))
	row.add_child(_button("Reset stock", func() -> void:
		stock = {}
		_ran = -1.0
		refresh()))
	var held := stock.keys().filter(func(g: String) -> bool: return stock[g] > 0.001)
	_say("Stock: " + ("nothing yet, so nothing runs" if held.is_empty() else ", ".join(held.map(func(g: String) -> String:
		return "%s %s" % [Trades.data().goods[g].name, Trades.amount(stock[g])]))), QUIET)
	if _ran >= 0.0:
		_say("Last day ran for %d%% of the day." % roundi(_ran * 100.0), Color.WHITE if _ran > 0.0 else LACKS)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _no_recipes() -> void:
	if not day.no_recipe.is_empty():
		_say("No recipe yet: %s" % ", ".join(day.no_recipe), QUIET)


func _table() -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 1)
	_rows.add_child(grid)
	for head: String in ["A day", "Makes", "Uses", "Left", "Made by"]:
		_cell(grid, head, QUIET)
	for line in day.goods:
		var color := LACKS if line.net < -0.001 else SPARE if line.net > 0.001 else Color.WHITE
		_cell(grid, line.name, Color.WHITE)
		_cell(grid, Trades.amount(line.made), Color.WHITE)
		_cell(grid, Trades.amount(line.used), Color.WHITE)
		_cell(grid, Trades.amount(line.net), color)
		_cell(grid, _remedy(line) if line.net < -0.001 else "", LACKS)


func _cell(grid: GridContainer, text: String, color: Color) -> void:
	var l := BuilderUi.label(text, 12)
	l.add_theme_color_override("font_color", color)
	if grid.get_child_count() % grid.columns in [1, 2, 3]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(l)


func _say(text: String, color: Color) -> void:
	var l := BuilderUi.label(text, 12)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	_rows.add_child(l)


## Which stations would make what is missing.
static func _remedy(line: Trades.Line) -> String:
	var tag := Trades.maker_of(line.good)
	var count := Trades.makers_for(line.good, -line.net)
	return "%d x %s%s" % [count, Trades.data().stations[tag].name.to_lower(), "" if Trades.can_build(tag) else " (bring it in)"]
