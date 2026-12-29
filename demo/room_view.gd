## Shows the building's rooms: a tint on each floor with the name and stars above it.
## Rooms are worked out on a worker thread after edits stop, so building never waits.
class_name RoomView
extends Node3D

## A new result is in `rooms`.
signal changed

const DELAY := 0.3  ## seconds without an edit before looking again
const LIFT := 0.03  ## tint above the floor
const LISTED := 8  ## rooms named in the panel
const PLAIN := Color(0.75, 0.75, 0.75)
const COLORS := {
	"cottage": Color("e0a458"), "bedroom": Color("7f8fd9"), "kitchen": Color("e07a5f"),
	"smithy": Color("b5523b"), "infirmary": Color("6fc2b4"), "taproom": Color("d9a21b"),
	"dining": Color("c98bb9"), "workshop": Color("a58a5c"), "library": Color("5a9e6f"),
	"storeroom": Color("9a9c95"),
}

var rooms: Rooms = null  ## the last finished result, null before the first
var shown := false:
	set(on):
		shown = on
		visible = on
		_draw_rooms()

var hide_above := INF:  ## walls-down height: storeys above it are not drawn
	set(y):
		hide_above = y
		_draw_rooms()

var _world: BuildWorld = null
var _wait := -1.0  # seconds left, below 0 = nothing to do
var _busy: Rooms = null
var _task := -1
var _tint := MeshInstance3D.new()
var _labels: Array[Label3D] = []


func _init() -> void:
	visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	_tint.material_override = mat
	_tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tint)


## The building changed, or another one was loaded.
func refresh(world: BuildWorld, delay := DELAY) -> void:
	_world = world
	_wait = delay


func _process(delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish()
	if _wait < 0:
		return
	_wait -= delta
	if _wait < 0:
		_busy = Rooms.new(_world)
		_task = WorkerThreadPool.add_task(_busy.find)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	rooms = _busy
	_busy = null
	_draw_rooms()
	changed.emit()


static func stars_text(stars: int) -> String:
	return "★".repeat(stars)


## Lines for the panel, best rooms first, with what would make each one better.
func summary() -> String:
	if rooms == null:
		return ""
	var lines: Array[String] = []
	for r in rooms.list.slice(0, LISTED):
		var line := "%s %s  %.0f m²" % [r.name, stars_text(r.stars), r.area]
		if r.bonus > 0:
			line += "  +%d%%" % roundi(r.bonus * 100)
		if r.advice != "":
			line += "  (%s)" % r.advice
		lines.append(line)
	if rooms.list.size() > LISTED:
		lines.append("and %d more" % (rooms.list.size() - LISTED))
	for h in rooms.unhoused.slice(0, 3):
		lines.append("%s is not in a room: %s" % h)
	return "\n".join(lines) if not lines.is_empty() else "No rooms yet: close the walls and add a roof"


func _draw_rooms() -> void:
	for l in _labels:
		l.queue_free()
	_labels.clear()
	_tint.mesh = null
	if not shown or rooms == null:
		return
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for r in rooms.list:
		if r.floor_y >= hide_above:
			continue
		var color: Color = COLORS.get(r.type.get("id", ""), PLAIN)
		color.a = 0.45
		# Runs of cells along z become one quad.
		var i := 0
		while i < r.cells.size():
			var a := r.cells[i]
			var length := 1
			while i + length < r.cells.size() and r.cells[i + length] == a + Vector2i(0, length):
				length += 1
			i += length
			var y := r.floor_y + LIFT
			var p := Vector3(a.x * Catalog.CELL, y, a.y * Catalog.CELL)
			var x := Vector3(Catalog.CELL, 0, 0)
			var z := Vector3(0, 0, length * Catalog.CELL)
			verts.append_array([p, p + x, p + x + z, p, p + x + z, p + z])
			for v in 6:
				colors.append(color)
		_label(r)
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_tint.mesh = mesh


func _label(r: Rooms.Room) -> void:
	var l := Label3D.new()
	l.text = "%s\n%s" % [r.name, stars_text(r.stars)] if r.stars > 0 else r.name
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 26
	l.outline_size = 8
	l.render_priority = 2  # over the tint
	l.outline_render_priority = 1
	l.position = r.middle() + Vector3.UP * 1.2
	add_child(l)
	_labels.append(l)
