## A bar for how much of the build budget is used (see Budget). It only warns: nothing
## stops you from building or exporting past the cap. Point at it to see what the points
## went to.
class_name BudgetMeter
extends PanelContainer

const AMBER := Color(0.95, 0.68, 0.22)
const RED := Color(0.93, 0.33, 0.28)

var text := Label.new()

var _bar := ProgressBar.new()
var _fill := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size.x = 260
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 4)
	add_child(rows)
	text.add_theme_font_size_override("font_size", 12)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_bar.max_value = Budget.CAP
	var back := StyleBoxFlat.new()
	back.bg_color = BuilderUi.BUTTON
	for box: StyleBoxFlat in [back, _fill]:
		box.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("background", back)
	_bar.add_theme_stylebox_override("fill", _fill)
	for c: Control in [text, _bar]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the tooltip is on the whole meter
		rows.add_child(c)


func show_budget(budget: Budget) -> void:
	var color := RED if budget.is_over() else AMBER if budget.is_near() else BuilderUi.ACCENT
	_bar.value = budget.total
	_fill.bg_color = color
	text.text = "Build budget %s / %s%s" % [BuilderUi.grouped(budget.total), BuilderUi.grouped(Budget.CAP),
			" · may run slowly in the games" if budget.is_over() else ""]
	text.add_theme_color_override("font_color", color if budget.is_near() else Color.WHITE)
	var names := budget.parts.keys().filter(func(n: String) -> bool: return budget.parts[n] > 0)
	names.sort_custom(func(a: String, b: String) -> bool: return budget.parts[a] > budget.parts[b])
	var lines: Array[String] = ["How heavy this building is for the games."]
	for n: String in names:
		lines.append("%s: %s" % [n, BuilderUi.grouped(budget.parts[n])])
	lines.append("Plain walls are nearly free. Furniture, machine parts and extra colours add up.")
	tooltip_text = "\n".join(lines)
