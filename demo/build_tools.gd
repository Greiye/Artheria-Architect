## The tool in hand: walls, rooms, floors, stamps, pieces, furniture, paint and delete, with
## the ghost that shows what a click will do. SiteTools and Machines take the clicks
## of their own tools.
class_name BuildTools
extends Node

enum Kind {
	WALL, ROOM, FLOOR, PIECE, STAMP, DECOR, PAINT, CARVE, REPLACE,
	ROOF, COPY, BLUEPRINT, TERRAIN, FOUNDATION, CELLAR,  # SiteTools
	PART, LINK, ADJUST, USE,  # Machines
	FILL, POUR, RESKIN, DRAIN,  # LiquidTools
	WEATHER,  # WeatherTools
	SELECT,  # SelectTool
	WIRE,  # WireTool
	HOUSE,  # HouseTool makes it, SiteTools places it
	STRETCH,  # StretchTool
	ATTACH,  # AttachTool
	TOWER,  # TowerTool
}

const NUDGES := {
	KEY_LEFT: Vector3(-0.25, 0, 0), KEY_RIGHT: Vector3(0.25, 0, 0),
	KEY_UP: Vector3(0, 0, -0.25), KEY_DOWN: Vector3(0, 0, 0.25),
	KEY_PAGEUP: Vector3(0, 0.25, 0), KEY_PAGEDOWN: Vector3(0, -0.25, 0),
}


const NO_CEILING := "There is no ceiling above to hang it from. F puts it on the floor again."


## Where a piece of furniture would go.
class Spot:
	var pos: Vector3
	var yaw: float
	var ok: bool
	var face := ""  ## the surface, when it stands or hangs there on a post or bracket

	func _init(p_pos: Vector3, p_yaw: float, p_ok: bool) -> void:
		pos = p_pos
		yaw = p_yaw
		ok = p_ok


var m: Main
var kind := Kind.WALL
var id := "wall"
var mat := "plaster"
var color := "#b8322a"  ## of the paint tool; "" takes paint off
var height := 3  ## metres
var thin := true
# In 15-degree steps; stamps, roofs and blueprints use quarter turns of the yaw.
var yaw_steps := 0
var pitch_steps := 0
var roll_steps := 0
var nudge := Vector3.ZERO
var size := Vector3.ZERO  ## of a stretched piece that was copied; zero: the usual
var overhead := false  ## F: hang parts from the ceiling above the floor under the cursor
var mouse := Vector2.ZERO

var _drag_from: Variant = null  # Vector2i while a wall, room or floor is dragged
var _drag_level := 0
var _drag_height := 0.0  # metres; a floor's drag stays on this plane
var _shown: Array = []  # what the ghost was made for


func _init(main: Main) -> void:
	m = main


func pick(p_kind: Kind, p_id: String) -> void:
	kind = p_kind
	id = p_id
	nudge = Vector3.ZERO
	size = Vector3.ZERO
	overhead = false
	if kind == Kind.ROOF and mat == "plaster":  # the default material makes a poor roof
		mat = "thatch"
	if _stands_upright():
		pitch_steps = 0
		roll_steps = 0
	cancel()


func _stands_upright() -> bool:
	return kind == Kind.PIECE and (id == "climbPole" or Catalog.pieces[id].shape == "ladder")


func cancel() -> void:
	_drag_from = null
	m.sites.cancel()
	m.machines.cancel()
	m.liquid_tools.cancel()
	m.weather.cancel()
	m.select.clear()
	m.wire_tool.cancel()
	m.stretching.cancel()
	m.attaching.cancel()
	forget_ghost()


## Half-way through a drag or a link?
func _busy() -> bool:
	return _drag_from != null or m.sites.busy() or m.machines.busy() or m.liquid_tools.busy() or m.wire_tool.busy()


## The Delete key: the selection, or else what is under the cursor.
func _delete() -> void:
	if m.select.count() > 0:
		m.select.delete()
		return
	var hit := hit_at(mouse, false, true)
	if hit == null or hit.ground:
		m.say("Point at something to delete it, or select it first.")
		return
	remove(hit)
	m.changed()


func remove(hit: Picker.Hit) -> bool:
	if hit.decor_id > 0:
		return m.world.remove_decor(hit.decor_id)
	if hit.roof >= 0:
		return m.world.remove_roof(hit.roof)
	if hit.liquid != Picker.NOTHING:
		m.world.pour_liquid([hit.liquid], Liquids.NONE)
	elif hit.key != Picker.NOTHING:
		m.world.carve([hit.key])
	else:
		return false
	return true


func forget_ghost() -> void:
	_shown = []
	m.ghost.clear()


func quarter_turns() -> int:
	return posmod(yaw_steps / 6, 4)


func yaw() -> float:
	return yaw_steps * BuildWorld.STEP_RAD


## Most tools go through wire to what it lies on, and Wire itself through all parts.
func hit_at(screen: Vector2, ground_only := false, wires := false) -> Picker.Hit:
	return m.picker.cast(m.camera.project_ray_origin(screen), m.camera.project_ray_normal(screen),
			m.cut(), ground_only, LiquidTools.hits_liquid(kind),
			Picker.See.BUILT if kind == Kind.WIRE and not wires
			else Picker.See.ALL if wires or kind in [Kind.SELECT, Kind.CARVE, Kind.LINK, Kind.USE, Kind.ADJUST]
			else Picker.See.NO_WIRE)


# ---------- input ----------
func take(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		mouse = e.position
		show_ghost()
		m.reactions.point(mouse)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		mouse = e.position
		_click(e.pressed, e.double_click)
	elif e is InputEventKey and e.pressed:
		_key(e)


func _key(e: InputEventKey) -> void:
	var step := -1 if e.shift_pressed else 1
	if m.select.key(e):
		return
	match e.keycode:
		KEY_R: yaw_steps = posmod(yaw_steps + step * (1 if kind == Kind.PIECE else 6), 24)
		KEY_T: pitch_steps = posmod(pitch_steps + 1, 24)
		KEY_G: pitch_steps = posmod(pitch_steps - 1, 24)
		KEY_V: roll_steps = posmod(roll_steps + step, 24)
		KEY_F when kind in [Kind.PART, Kind.DECOR]:
			overhead = not overhead
			m.say("Hangs from the ceiling above the cursor. F puts it back on the floor." if overhead
					else "Goes on the floor, wall or ceiling under the cursor.")
		KEY_F: pitch_steps = posmod(pitch_steps + 12, 24)
		KEY_X:
			m.reactions.toggle_plain(mouse)
			return
		KEY_ESCAPE:
			if _busy() or kind == Kind.SELECT:
				cancel()
			else:
				pick(Kind.SELECT, "select")
				m.ui.refresh_buttons()
				m.say("Click something to select it, or drag a rectangle.")
		KEY_DELETE, KEY_BACKSPACE: _delete()
		_ when NUDGES.has(e.keycode): nudge += NUDGES[e.keycode]
		_: return
	_shown = []
	show_ghost()


## Take over the piece under the cursor: its kind, material and rotation.
func copy_piece(screen: Vector2) -> bool:
	var hit := hit_at(screen)
	if hit == null or not NodeKey.is_piece(hit.key):
		return false
	var p := m.world.pieces[NodeKey.piece_id(hit.key)]
	pick(Kind.PIECE, p.def_id)
	mat = p.mat
	size = p.size
	yaw_steps = posmod(roundi(p.yaw / BuildWorld.STEP_RAD), 24)
	pitch_steps = posmod(p.pitch_steps, 24)
	roll_steps = posmod(p.roll_steps, 24)
	m.say("Copied %s. R yaw15 T/G pitch V roll F flip, arrows nudge." % Catalog.pieces[id].name)
	m.ui.refresh_buttons()
	show_ghost()
	return true


func _click(pressed: bool, twice := false) -> void:
	var hit := hit_at(mouse)
	if m.sites.click(hit, pressed) or m.machines.click(hit, pressed) or m.weather.click(hit, pressed) \
			or m.stretching.click(hit, pressed) or m.liquid_tools.click(hit, pressed) or m.attaching.click(hit, pressed) \
			or m.towers.click(hit, pressed) or m.select.click(hit, pressed, twice) or m.wire_tool.click(hit, pressed):
		pass
	elif kind == Kind.FLOOR and _drag_from != null and not pressed:
		_finish_floor()
	elif hit == null:
		return
	elif kind == Kind.FLOOR and FloorDrag.BLOCKS.has(id):
		if pressed:
			_lay(_floor_block(hit))
	elif kind == Kind.FLOOR:
		if pressed:
			_drag_from = grid_point(hit.point)
			_drag_level = _floor_level(hit)
			_drag_height = hit.point.y
	elif kind == Kind.WALL or kind == Kind.ROOM:
		if pressed:
			_drag_from = grid_point(hit.point)
			_drag_level = m.sites.base_level(hit.point)
		elif _drag_from != null:
			var keys := _keys(hit)
			_drag_from = null
			place(keys)
	elif pressed:
		_use(hit)
	else:
		return
	_shown = []
	show_ghost()


func place(keys: Array[int]) -> void:
	if not keys.is_empty():
		m.world.place(keys, mat)
		m.changed()
		m.say_why_not()


# ---------- floors ----------
func _floor_level(hit: Picker.Hit) -> int:
	var cell: Variant = NodeKey.cell_of(hit.key) if hit.key != Picker.NOTHING and NodeKey.is_cell(hit.key) else null
	return FloorDrag.level_at(m.world.cells, cell, hit.ground, hit.point, m.sites.ground_level(hit.point))


## The floor from where the drag began to the cursor. The cursor is followed on the level
## of the drag, not on what is behind it: over a room without a ceiling that is its floor.
func _dragged_floor() -> FloorDrag.Plan:
	var from := m.camera.project_ray_origin(mouse)
	var at: Variant = Plane(Vector3.UP, _drag_height).intersects_ray(from, m.camera.project_ray_normal(mouse))
	var to: Vector2i = _drag_from if at == null else grid_point(at)
	return FloorDrag.plan(m.world, _drag_from, to, _drag_level, Catalog.materials[mat])


func _finish_floor() -> void:
	var plan := _dragged_floor()
	_drag_from = null
	_lay(plan)


func _lay(plan: FloorDrag.Plan) -> void:
	m.say(_floor_hint(plan))
	if plan.ok():
		place(plan.keys)


## Clicked on the side of a floor, a block carries that floor on.
func _floor_block(hit: Picker.Hit) -> FloorDrag.Plan:
	var side := absf(hit.normal.y) < 0.5
	var point := hit.point + hit.normal * 0.1 if side else hit.point
	return FloorDrag.block(m.world, point, FloorDrag.BLOCKS[id],
			floori(point.y / Catalog.CELL) if side else _floor_level(hit), Catalog.materials[mat])


func _floor_hint(plan: FloorDrag.Plan) -> String:
	if plan.size.x == 0 or plan.size.y == 0:
		return "Drag a rectangle to lay a floor. Start on a floor to extend it."
	if plan.keys.is_empty():
		return "There is a floor here already."
	if plan.falling > 0:
		return "%s doesn't reach that far from what holds it up: %d blocks would fall. Add walls or posts under it, drag a smaller floor, or use wood or iron." \
				% [Catalog.materials[mat].name, plan.falling]
	return "Floor %s x %s m, %s." % [plan.size.x * Catalog.CELL, plan.size.y * Catalog.CELL, Catalog.materials[mat].name]


func _show_dragged_floor() -> void:
	var plan := _dragged_floor()
	var now := [kind, mat, plan.from, plan.size, _drag_from]
	if now == _shown:
		return
	_shown = now
	m.say(_floor_hint(plan))
	if plan.size.x == 0 or plan.size.y == 0:
		m.ghost.clear()
	else:
		m.ghost.show_box(plan.box().grow(0.01), plan.ok())


func _use(hit: Picker.Hit) -> void:
	var node := hit.key != Picker.NOTHING
	if hit.riding and kind in [Kind.PAINT, Kind.REPLACE, Kind.CARVE]:
		m.say("These blocks move. Shift+click them with Machines > Moving > Attach to let go first.")
		return
	match kind:
		Kind.STAMP:
			place(_keys(hit))
			return
		Kind.PIECE:
			var site := _frame_site(hit)
			if site != null:
				m.world.hang_frame(id, mat, site)
				m.changed()
				m.say_why_not()
				return
			var p := _piece(hit)
			var problem := Rooftops.problem(p, m.world.roof_defs())
			if problem != "":
				m.say(problem)
				return
			m.world.place_piece(p.def_id, p.mat, p.pos, p.yaw, p.pitch_steps, p.roll_steps, p.size)
			nudge = Vector3.ZERO
			m.changed()
			m.say_why_not()
			return
		Kind.DECOR:
			var spot := decor_spot(hit)
			if not spot.ok:
				m.say(NO_CEILING if overhead and _any_surface() else {"wall": "Point at the side of a wall.", "ceiling": "Needs a ceiling or roof above."}.get(
						BuilderCatalog.decor[id].rule, "Point at a floor."))
				return
			m.world.place_decor(BuilderOps.decor_json(id, spot.pos, spot.yaw, spot.face))
		Kind.PAINT:
			if not paint_at(hit, color):
				return
		Kind.REPLACE when hit.roof >= 0:
			m.world.paint_roof(hit.roof, RoofDef.color_for(mat))
		Kind.REPLACE when node:
			m.world.replace_material([hit.key], mat)
		Kind.CARVE when remove(hit):
			pass
		_:
			return
	m.changed()


## Give whatever was hit a colour of its own; its material and texture stay. "" takes the
## paint off. False when there is nothing to paint.
func paint_at(hit: Picker.Hit, css: String) -> bool:
	var paint: Variant = css if css != "" else null
	if hit.decor_id > 0:
		var type := DecorShape.type_of(m.world.decor_by_id(hit.decor_id))
		if type in ["logic_hidden_plate", "trap_trapdoor"]:
			m.say("This part hides in the floor. Paint the floor instead.")
			return false
		return m.world.set_decor_field(hit.decor_id, "paint", paint)
	if hit.roof >= 0:
		return m.world.paint_roof(hit.roof, paint, "paint")
	if hit.key == Picker.NOTHING:
		return false
	m.world.paint([hit.key], paint)
	return true


# ---------- targets ----------
static func grid_point(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / Catalog.CELL), roundi(p.z / Catalog.CELL))


func _keys(hit: Picker.Hit) -> Array[int]:
	if kind == Kind.STAMP:
		var stamp := BuilderCatalog.stamps[id]
		var p := hit.point + hit.normal * 0.26
		var at := Vector3i((p / Catalog.CELL).floor())
		at.y = maxi(m.sites.ground_level(p), at.y)
		var turned := quarter_turns() % 2 == 1
		at.x -= (stamp.size.z if turned else stamp.size.x) / 2
		at.z -= (stamp.size.x if turned else stamp.size.z) / 2
		return BuilderOps.stamp_keys(stamp, at, quarter_turns())
	var to := grid_point(hit.point)
	var from: Vector2i = to if _drag_from == null else _drag_from
	var level := m.sites.base_level(hit.point) if _drag_from == null else _drag_level
	var make := BuilderOps.wall_run_keys if kind == Kind.WALL else BuilderOps.room_keys
	return make.call(from.x, from.y, to.x, to.y, level, height * 2, thin)


func _probe(pos: Vector3) -> BuildWorld.PieceNode:
	var upright := _stands_upright()
	return BuildWorld.PieceNode.new(id, mat, pos, yaw(), 0 if upright else pitch_steps, 0 if upright else roll_steps, size)


## Where a window or door in hand would go in the wall under the cursor, or null. Half
## a turn makes a door open the other way; tilted or nudged, it is placed freely.
func _frame_site(hit: Picker.Hit) -> DoorwayFinder.Site:
	if not m.world.react or hit.key == Picker.NOTHING or nudge != Vector3.ZERO or pitch_steps != 0 or roll_steps != 0 \
			or not "opening" in Catalog.pieces[id].tags:
		return null
	return m.world.aim_frame(id, hit.key, hit.point, hit.normal, yaw_steps in range(6, 18))


## The piece in hand, resting on the hit surface however it is tilted.
func _piece(hit: Picker.Hit) -> BuildWorld.PieceNode:
	if Catalog.pieces[id].shape == "ladder":
		var ladder := _ladder(hit)
		if ladder != null:
			return ladder
	if Rooftops.is_one(id) and pitch_steps == 0 and roll_steps == 0:
		var rooftop := _rooftop(hit)
		if rooftop != null:
			return rooftop
	var brace := Braces.kind_of(Catalog.pieces[id])
	if brace != Braces.NONE and pitch_steps == 0 and roll_steps == 0:
		var braced := _buttress(hit) if brace == Braces.BUTTRESS else _arch(hit)
		if braced != null:
			return braced
	var pos := hit.point.snapped(Vector3(0.5, 0, 0.5))
	pos.y -= _probe(Vector3(pos.x, 0, pos.z)).box.position.y
	return _probe(_snap_to_corners(pos) + nudge)


## A ladder flat against the wall that was clicked, or that is close to the clicked
## floor, with its foot on the floor. Null away from walls.
func _ladder(hit: Picker.Hit) -> BuildWorld.PieceNode:
	const BESIDE := 0.5
	var wall := hit
	if hit.normal.y > 0.5:
		wall = null
		var least := BESIDE
		for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var from := hit.point + Vector3.UP
			var side := m.picker.cast(from, d, m.cut())
			if side != null and _is_block(side.key) and side.point.distance_to(from) < least:
				least = side.point.distance_to(from)
				wall = side
	if wall == null or not _is_block(wall.key) or wall.normal.y != 0:
		return null
	var n := wall.normal
	var tall := _probe(Vector3.ZERO).size
	var pos := wall.point.snapped(Vector3(0.5, 0, 0.5))
	var axis := n.abs().max_axis_index()
	pos[axis] = wall.point[axis] + n[axis] * tall.z / 2
	var foot := m.picker.cast(Vector3(pos.x, hit.point.y + 0.01, pos.z) + n * 0.2, Vector3.DOWN, m.cut())
	if foot == null:
		return null
	pos.y = foot.point.y + tall.y / 2
	return BuildWorld.PieceNode.new(id, mat, pos + nudge, atan2(n.x, n.z), 0, 0, size)


## A dormer looking down the slope that was clicked, a chimney on it, or a spire on the
## round tower that was. Null anywhere else.
func _rooftop(hit: Picker.Hit) -> BuildWorld.PieceNode:
	if Catalog.pieces[id].shape == "spire":
		var on: BuildWorld.PieceNode = m.world.pieces.get(NodeKey.piece_id(hit.key)) if hit.key != Picker.NOTHING and NodeKey.is_piece(hit.key) else null
		if on == null or not RoundTower.is_panel(on.def_id):
			return null
		return Rooftops.spire(m.world, on, mat).moved(nudge)
	var normal := m.world.roofs_by_index()[hit.roof].normal_at(hit.point) if hit.roof >= 0 else hit.normal
	if Rooftops.pitch_of(normal) == 0:
		return null
	var step := 0.25
	var foot := Rooftops.along(hit.point, normal, snappedf(hit.point.x, step), snappedf(hit.point.z, step))
	if Catalog.pieces[id].shape == "dormer":
		return Rooftops.dormer(mat, foot, normal).moved(nudge)
	# Deep enough to leave no gap on the low side.
	var tall := _probe(Vector3.ZERO).size
	var sunk := tall.x / 2 * tan(acos(normal.y)) + 0.1
	return _probe(foot + Vector3(0, tall.y / 2 - sunk, 0) + nudge)


## A buttress with its back to the wall that was clicked, from the floor up to the click.
## Null away from walls.
func _buttress(hit: Picker.Hit) -> BuildWorld.PieceNode:
	if not _is_block(hit.key) or hit.normal.y != 0:
		return null
	var n := hit.normal
	var tall := _probe(Vector3.ZERO).size
	var pos := hit.point.snapped(Vector3(0.5, 0, 0.5))
	var axis := n.abs().max_axis_index()
	pos[axis] = hit.point[axis] + n[axis] * tall.z / 2
	var foot := m.picker.cast(Vector3(pos.x, hit.point.y + 0.01, pos.z), Vector3.DOWN, m.cut())
	if foot == null:
		return null
	tall.y = clampf(snappedf(hit.point.y - foot.point.y, 0.5), 1, Stretch.MAX)
	pos.y = foot.point.y + tall.y / 2
	return BuildWorld.PieceNode.new(id, mat, pos + nudge, atan2(n.x, n.z), 0, 0, tall)


## A flying arch that ends at the point of the wall that was clicked, or with its foot on
## the pier or floor that was.
func _arch(hit: Picker.Hit) -> BuildWorld.PieceNode:
	const C := Catalog.CELL
	var half := Catalog.pieces[id].size / 2
	var n := hit.normal
	var pos := ((hit.point + n * 0.01) / C).floor() * C + Vector3(C, 0, C) / 2
	if n.y > 0.5:
		var way := Vector3.RIGHT.rotated(Vector3.UP, yaw())
		pos += way * (half.x - Braces.FOOT / 2)
		pos.y = hit.point.y + half.y
		return BuildWorld.PieceNode.new(id, mat, pos + nudge, yaw())
	if not _is_block(hit.key) or n.y != 0:
		return null
	var axis := n.abs().max_axis_index()
	pos[axis] = hit.point[axis] + n[axis] * half.x
	pos.y = snappedf(hit.point.y, C) - half.y
	return BuildWorld.PieceNode.new(id, mat, pos + nudge, atan2(n.z, -n.x))


static func _is_block(key: int) -> bool:
	return key != Picker.NOTHING and not NodeKey.is_piece(key)


## Join corners with a placed piece when they are within 0.25 m.
func _snap_to_corners(pos: Vector3) -> Vector3:
	const NEAR := 0.25
	var probe := _probe(pos)
	var reach := probe.box.grow(NEAR)
	var mine := probe.corners()
	var by := Vector3.ZERO
	var least := NEAR
	for p: BuildWorld.PieceNode in m.world.pieces.values():
		if not reach.intersects(p.box):
			continue
		for c: Vector3 in p.corners():
			for g: Vector3 in mine:
				var gap := c.distance_to(g)
				if gap < least:
					least = gap
					by = c - g
	return pos + by


## Floor pieces go on the half-metre grid, wall pieces flat on the wall's face looking
## into the room, ceiling pieces under whatever is overhead.
func decor_spot(hit: Picker.Hit) -> Spot:
	var rule := BuilderCatalog.decor[id].rule
	if _any_surface() and not (rule == "wall" and NodeKey.is_wall(hit.key)):  # that one also takes a click on its top edge
		return _surface_spot(hit, rule)
	if rule == "wall" and hit.key != Picker.NOTHING:
		return _wall_spot(hit)
	var pos := hit.point.snapped(Vector3(0.5, 0, 0.5))
	if hit.ground:  # on a slope, the ground under the snapped spot is not where the click hit
		pos.y = m.world.terrain.height_at(pos.x, pos.z)
	var on_top := hit.normal.y > 0.5 and hit.roof < 0  # nothing stands on a slope of thatch
	match rule:
		"wall":
			on_top = false
		"ceiling" when hit.normal.y < -0.5:  # clicked from below
			on_top = true
		"ceiling":
			var ceiling := BuilderOps.ceiling_above(m.world, pos) if on_top else INF
			on_top = ceiling < INF
			if on_top:
				pos.y = ceiling
		"surface":  # anywhere on a table top, not only on the grid
			pos = hit.point
		_:
			on_top = on_top and hit.decor_id == 0
	return Spot.new(pos, yaw(), on_top)


func _any_surface() -> bool:
	return BuilderCatalog.HOLDERS.has(id)


## Torches, lanterns and banners take the post or bracket that suits the surface.
func _surface_spot(hit: Picker.Hit, rule: String) -> Spot:
	var face := "wall" if absf(hit.normal.y) < 0.5 else "floor" if hit.normal.y > 0 else "ceiling"
	var ok := hit.decor_id == 0 and hit.roof < 0
	var spot: Spot
	if face == "wall":
		if hit.key == Picker.NOTHING:
			return Spot.new(hit.point, yaw(), false)
		spot = _wall_spot(hit)
	else:
		spot = Spot.new(hit.point.snapped(Vector3(0.5, 0, 0.5)), yaw(), ok)
		if hit.ground:
			spot.pos.y = m.world.terrain.height_at(spot.pos.x, spot.pos.z)
		if face == "floor" and overhead:
			face = "ceiling"
			var above := BuilderOps.ceiling_above(m.world, spot.pos)
			spot.ok = ok and above < INF
			if above < INF:
				spot.pos.y = above
	if face != rule:
		spot.face = face
		spot.pos += Basis(Vector3.UP, spot.yaw) * (DecorShape.holder(id, face).at as Vector3)
	return spot


func _wall_spot(hit: Picker.Hit) -> Spot:
	var n := hit.normal
	if NodeKey.is_wall(hit.key) and n.y != 0:  # its top edge: use the side nearest the camera
		var across := m.camera.position - hit.point
		n = Vector3(0, 0, signf(across.z)) if NodeKey.wall_of(hit.key).w == 0 else Vector3(signf(across.x), 0, 0)
	var box := m.world.box_of(hit.key)
	var pos := hit.point.snapped(Vector3(0.25, 0.25, 0.25))
	if n.x != 0:
		pos.x = box.end.x if n.x > 0 else box.position.x
	else:
		pos.z = box.end.z if n.z > 0 else box.position.z
	return Spot.new(pos, atan2(n.x, n.z), n.y == 0)


# ---------- ghost ----------
func show_ghost() -> void:
	if m.player.playing:
		return
	if kind == Kind.FLOOR and _drag_from != null:
		_show_dragged_floor()
		return
	if m.stretching.dragging():
		m.stretching.show_drag()
		return
	var hit := hit_at(mouse)
	if hit == null:
		forget_ghost()
		return
	var now := [kind, id, mat, height, thin, yaw_steps, pitch_steps, roll_steps, nudge, overhead, hit.point.snappedf(0.1), hit.normal,
			hit.key, hit.decor_id, _drag_from, m.sites.ghost_state(), m.weather.size, hit.liquid, m.liquid_tools.skin]
	if now == _shown and not m.select.dragging() and kind != Kind.WIRE:
		return
	_shown = now
	if m.sites.show_ghost(hit) or m.machines.show_ghost(hit) or m.weather.show_ghost(hit) \
			or m.stretching.show_ghost(hit) or m.liquid_tools.show_ghost(hit) or m.attaching.show_ghost(hit) \
			or m.towers.show_ghost(hit) or m.select.show_ghost(hit) or m.wire_tool.show_ghost(hit):
		return
	match kind:
		Kind.WALL, Kind.ROOM, Kind.STAMP:
			var keys := _keys(hit)
			var boxes: Array[AABB] = []
			boxes.assign(keys.map(m.world.box_of))
			m.ghost.show_boxes(boxes, BuilderOps.placement_valid(m.world, keys))
		Kind.FLOOR when FloorDrag.BLOCKS.has(id):
			var plan := _floor_block(hit)
			m.say(_floor_hint(plan))
			m.ghost.show_box(plan.box().grow(0.01), plan.ok())
		Kind.FLOOR:  # one block, to show the level a drag would start on
			var at := Vector3i((hit.point / Catalog.CELL).floor())
			at.y = _floor_level(hit)
			m.ghost.show_box(AABB(Vector3(at) * Catalog.CELL, Vector3.ONE * Catalog.CELL).grow(0.01), true)
		Kind.PIECE:
			var p := _piece(hit)
			var site := _frame_site(hit)
			if site != null:
				m.ghost.show_box(site.box().grow(0.02), site.refused == "")
				return
			var ground := m.world.terrain
			var deep := 0.01 if ground.is_level() else 0.5
			m.ghost.show_piece(p, Rooftops.problem(p, m.world.roof_defs()) == "" and p.corners().all(func(c: Vector3) -> bool:
				return c.y >= ground.height_at(c.x, c.z) - deep))
		Kind.DECOR:
			var spot := decor_spot(hit)
			m.ghost.show_decor(id, spot.pos, spot.yaw, spot.ok, spot.face)
		Kind.PAINT when hit.decor_id > 0:
			m.ghost.show_box(m.picker.box_of_decor(hit.decor_id).grow(0.01), true)
		Kind.CARVE when hit.liquid != Picker.NOTHING:
			m.ghost.show_box(m.world.liquids.box_of(hit.liquid).grow(0.005), false)
		Kind.CARVE when hit.decor_id > 0:
			m.ghost.show_box(m.picker.box_of_decor(hit.decor_id).grow(0.02), false)
		_ when hit.key != Picker.NOTHING:  # paint, replace, delete
			m.ghost.show_box(m.world.box_of(hit.key).grow(0.005), kind != Kind.CARVE)
		_:
			m.ghost.clear()
