## Tools for the plot and whole buildings: terrain brushes, foundations, cellars,
## smooth roofs and blueprints. BuildTools hands clicks and ghosts here first; the
## functions answer true when the tool in hand is one of these.
class_name SiteTools
extends Node

const Kind := BuildTools.Kind
const RECT_TOOLS := [Kind.ROOF, Kind.COPY, Kind.FOUNDATION, Kind.CELLAR]

var m: Main
var roof_pitch := 45
var brush_size := 3.0
var brush_strength := 0.5
var blueprints := BlueprintFolder.new()

var _sculpting := false
var _flatten_to := 0.0
var _rect_from: Variant = null  # Vector2i while a rectangle is dragged
var _rect_hit: Picker.Hit
var _released := 0  # frames since the button came up outside the view
var _structure: Dictionary[int, bool] = {}  # last building pointed at, until an edit
var _turned: Blueprint.Turned
var _turned_mesh: ArrayMesh
var _turned_for: Array = []


func _init(main: Main) -> void:
	m = main


## After any edit.
func forget_structure() -> void:
	_structure = {}


func busy() -> bool:
	return _rect_from != null


func cancel() -> void:
	_rect_from = null
	m.ground.hide_brush()


## Lowest cell level a tool may use at a point: the ground's.
func ground_level(p: Vector3) -> int:
	return floori(m.world.terrain.height_at(p.x, p.z) / Catalog.CELL + 1e-6)


func base_level(p: Vector3) -> int:
	return maxi(ground_level(p), roundi(p.y / Catalog.CELL))


# ---------- clicks ----------
func click(hit: Picker.Hit, pressed: bool) -> bool:
	var tool := m.tools.kind
	if tool == Kind.TERRAIN:
		if not pressed:
			_end_sculpt()
		elif hit != null:
			_sculpting = true
			_flatten_to = m.world.terrain.height_at(hit.point.x, hit.point.z)
			_sculpt(1 / 60.0)  # a click alone does something
		return true
	if tool in [Kind.BLUEPRINT, Kind.HOUSE]:
		if pressed and hit != null:
			_stamp(hit)
		return true
	if not tool in RECT_TOOLS:
		return false
	if hit == null:
		return true
	var at := BuildTools.grid_point(hit.point)
	if pressed:
		_rect_from = at
		_rect_hit = hit
	elif _rect_from != null:
		var from: Vector2i = _rect_from
		_rect_from = null
		_finish(from, at)
	return true


func _finish(a: Vector2i, b: Vector2i) -> void:
	var tool := m.tools.kind
	var click_only := a == b
	if tool == Kind.ROOF:
		var roof := _roof_at(_rect_hit) if click_only else _roof_in(a, b)
		if roof == null:
			m.say("Click a building, or drag over walls, to put a roof on.")
			return
		var replaced := m.world.place_roof(roof)
		m.changed()
		m.say("%s roof %d° on.%s" % ["Hip" if roof.hip else "Gable", roof_pitch,
				" It replaced %d roof pieces. Undo brings them back." % replaced if replaced > 0 else ""])
	elif tool == Kind.COPY:
		var keys := _structure_at(_rect_hit) if click_only else m.world.nodes_in_rect(a.x, a.y, b.x, b.y)
		var copy := Blueprint.make(m.world, keys.keys(), blueprints.free_name(m.file.name))
		if copy == null:
			m.say("Nothing to copy there. Click a building or drag over a room.")
		else:
			_keep(copy, "Copied")
	elif tool == Kind.FOUNDATION:
		if a.x == b.x or a.y == b.y:
			m.say("Drag a rectangle for the foundation.")
		else:
			m.tools.place(m.world.foundation_keys(a.x, a.y, b.x, b.y))
	else:
		var problem := m.world.dig_cellar(a.x, a.y, b.x, b.y, m.tools.height * 2, m.tools.mat)
		if problem == "":
			m.changed()
			problem = "Cellar dug, %d m deep. Delete a 1 x 1 m hole in the floor above and add stairs to get down." % m.tools.height
		m.say(problem)


func _keep(b: Blueprint, how: String) -> void:
	var problem := blueprints.keep(b)
	if problem == "":
		_turned_for = []
		m.tools.pick(Kind.BLUEPRINT, b.name)
		m.ui.rebuild_tools()
		problem = "%s \"%s\". Click to place it, R turns it." % [how, b.name]
	m.say(problem)


## Copy these nodes and what belongs to them, and take the copy in hand.
func copy_nodes(keys: Array) -> void:
	var copy := Blueprint.make(m.world, keys, blueprints.free_name(m.file.name))
	if copy != null:
		m.ui.tab = "Blueprints"
		_keep(copy, "Copied")


func import_blueprint(path: String) -> void:
	var b := Blueprint.parse(FileAccess.get_file_as_string(path))
	if b.error != "":
		m.say("Import failed: %s" % b.error)
		return
	b.name = blueprints.free_name(b.name)
	_keep(b, "Imported")


func trash_blueprint() -> void:
	var name := m.tools.id
	if m.tools.kind != Kind.BLUEPRINT or not blueprints.items.has(name):
		return
	if not blueprints.trash(name):
		m.say("Could not move \"%s\" to the trash." % name)
		return
	m.tools.pick(Kind.COPY, "copy")
	m.ui.rebuild_tools()
	m.say("Moved \"%s\" to the trash." % name)


func _stamp(hit: Picker.Hit) -> void:
	var at: Variant = _landing(hit)
	if at == null:
		return
	var problem := m.world.stamp_problem(_turned, at)
	if problem != "":
		m.say(problem)
		return
	var fell := m.world.stamp(_turned, at)
	m.changed()
	var name := m.tools.id
	if m.tools.kind == Kind.HOUSE:
		name = m.houses.blueprint().name
		m.houses.another()
	m.say(("Placed \"%s\". %s" % [name, ExampleMachines.ABOUT.get(name, "")]).strip_edges() if fell.is_empty() else
			"Placed \"%s\", but %d parts had no support and fell." % [name, fell.size()])


# ---------- brushes ----------
func _sculpt(seconds: float) -> void:
	const Op := Terrain.BrushOp
	var hit := m.tools.hit_at(m.tools.mouse, true)
	if hit == null:
		return
	var id := m.tools.id
	var shift := Input.is_key_pressed(KEY_SHIFT)
	var op: Terrain.BrushOp = {"raise": Op.LOWER if shift else Op.RAISE, "lower": Op.RAISE if shift else Op.LOWER,
			"flatten": Op.FLATTEN, "smooth": Op.SMOOTH}.get(id, Op.PAINT)
	# Metres a second for raise and lower, share of the way for the others.
	var strength := brush_strength * seconds * (3 if op in [Op.RAISE, Op.LOWER] else 8)
	if m.world.brush_terrain(op, hit.point.x, hit.point.z, brush_size, strength, _flatten_to,
			int(id.trim_prefix("paint")) if op == Op.PAINT else 0):
		m.ground.sync(m.world.terrain)
	m.ground.show_brush(hit.point.x, hit.point.z, brush_size)


func _end_sculpt() -> void:
	if not _sculpting:
		return
	_sculpting = false
	var fell := m.world.end_terrain_stroke().size()
	m.changed()
	m.say_why_not()
	if fell > 0:
		m.say("%d parts lost their footing and fell. Undo brings them back." % fell)


## Held-button work, and releases that happened over the UI.
func _process(delta: float) -> void:
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _sculpting:
		if held and not m.player.playing:
			_sculpt(minf(delta, 0.05))
		else:
			_end_sculpt()
	_released = 0 if held or _rect_from == null else _released + 1
	if _released > 2:
		m.tools.cancel()


# ---------- targets ----------
## Keys of the building under the cursor.
func _structure_at(hit: Picker.Hit) -> Dictionary[int, bool]:
	var key := hit.key
	if key == Picker.NOTHING and hit.roof >= 0:  # a roof belongs to the walls it stands on
		var r := m.world.roofs_by_index()[hit.roof]
		var a := BuildTools.grid_point(Vector3(r.x0, 0, r.z0))
		var b := BuildTools.grid_point(Vector3(r.x1, 0, r.z1))
		for k in m.world.nodes_in_rect(a.x, a.y, b.x, b.y):
			if not NodeKey.is_piece(k) and absf(m.world.box_of(k).end.y - r.y) < 0.01:
				key = k
				break
	if key == Picker.NOTHING:
		return {}
	if not _structure.has(key):
		_structure = m.world.structure_at(key)
	return _structure


func _roof_at(hit: Picker.Hit) -> RoofDef:
	return _roof_over(_structure_at(hit))


func _roof_in(a: Vector2i, b: Vector2i) -> RoofDef:
	if absi(a.x - b.x) < 2 or absi(a.y - b.y) < 2:
		return null
	return _roof_over(m.world.nodes_in_rect(a.x, a.y, b.x, b.y),
			Rect2(Vector2(a) * Catalog.CELL, Vector2(b - a) * Catalog.CELL).abs())


func _roof_over(keys: Dictionary[int, bool], rect := Rect2()) -> RoofDef:
	var r := m.world.roof_over(keys.keys(), m.tools.id == "hip", roof_pitch, m.tools.mat)
	if r != null:
		if rect.has_area():
			r.set_rect(rect)
		if not r.hip and m.tools.quarter_turns() % 2 == 1:
			r.ridge = "z" if r.along_x else "x"
	return r


## Shift in cells that sets the chosen blueprint down at the cursor, or null.
func _landing(hit: Picker.Hit) -> Variant:
	const C := Catalog.CELL
	var blueprint := m.houses.blueprint() if m.tools.kind == Kind.HOUSE else blueprints.find(m.tools.id)
	if blueprint == null:
		return null
	var want := [m.tools.quarter_turns(), blueprint]
	if want != _turned_for:
		_turned_for = want
		_turned = blueprint.turn(want[0])
		_turned_mesh = ArrayMesh.new()
		var parts := [RoofDef.mesh(_turned.world.roof_defs())]
		for chunk in _turned.world.chunks:
			parts.append(MeshBuilder.build_chunk(_turned.world, chunk))
		for part: MeshData in parts:
			if not part.is_empty():
				part.to_mesh(_turned_mesh)
		PropRenderer.append_models(_turned.world, _turned_mesh)
	var f := _turned.footprint
	var x := floori(hit.point.x / C) - floori((f.position.x + f.end.x) / 2.0)
	var z := floori(hit.point.z / C) - floori((f.position.y + f.end.y) / 2.0)
	var high := m.world.terrain.range_over_cells(f.position.x + x, f.position.y + z, f.end.x + x, f.end.y + z).y
	var level := ceili(high / C - 0.1)
	# On top of something built: a block or a floor piece, not the side of a wall.
	if hit.key != Picker.NOTHING and not NodeKey.is_wall(hit.key):
		var top := m.world.box_of(hit.key).end.y
		if top - hit.point.y < 0.08:
			level = maxi(level, roundi(top / C))
	return Vector3i(x, level - _turned.ground, z)


# ---------- ghost ----------
func ghost_state() -> Array:
	return [roof_pitch, brush_size, _rect_from, m.houses.size, m.houses.floors, m.houses.number]


func show_ghost(hit: Picker.Hit) -> bool:
	var tool := m.tools.kind
	if tool == Kind.TERRAIN:
		m.ghost.clear()
		m.ground.show_brush(hit.point.x, hit.point.z, brush_size)
		return true
	m.ground.hide_brush()
	if tool in [Kind.BLUEPRINT, Kind.HOUSE]:
		var at: Variant = _landing(hit)
		if at == null:
			m.ghost.clear()
		else:
			m.ghost.show_mesh(_turned_mesh, Vector3(at) * Catalog.CELL, m.world.stamp_problem(_turned, at) == "")
		return true
	if not tool in RECT_TOOLS:
		return false
	var to := BuildTools.grid_point(hit.point)
	var from: Vector2i = to if _rect_from == null else _rect_from
	var drag := from != to
	if tool == Kind.ROOF:
		var roof := _roof_in(from, to) if drag else _roof_at(hit)
		if roof != null:
			m.ghost.show_mesh(RoofDef.mesh([roof]).to_mesh(), Vector3.ZERO, true)
			return true
	if not drag:
		var keys: Array = _structure_at(hit).keys() if tool == Kind.COPY else []
		if keys.is_empty():
			m.ghost.clear()
		else:
			m.ghost.show_box(m.bounds_of(keys), true)
		return true

	var rect := Rect2i(from, to - from).abs()
	var heights := m.world.terrain.range_over_cells(rect.position.x, rect.position.y, rect.end.x, rect.end.y)
	var ok := true
	var top := heights.y + 0.1
	match tool:
		Kind.FOUNDATION:
			ok = rect.has_area()
			top = (floorf(heights.y / Catalog.CELL + 1e-6) + 1) * Catalog.CELL
		Kind.CELLAR:
			ok = mini(rect.size.x, rect.size.y) >= BuildWorld.MIN_CELLAR
		Kind.COPY:
			top = heights.y + 3
		Kind.ROOF:
			ok = false  # a rectangle with no walls in it
	var at := Vector2(rect.position) * Catalog.CELL
	var size := Vector2(rect.size) * Catalog.CELL
	m.ghost.show_box(AABB(Vector3(at.x, heights.x, at.y), Vector3(size.x, top - heights.x, size.y)), ok)
	return true


## What an export can't carry over, or "".
func export_note() -> String:
	if m.world.terrain.is_level() or m.world.mats.is_empty():
		return ""
	var low := m.bounds_of(m.world.all_nodes()).position.y
	return "" if low > -0.6 else \
			" Note: it goes %.1f m below ground, and the games stand a building on its lowest point." % -low
