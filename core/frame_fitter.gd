## Windows and doors the player hangs in a wall: the hole each one needs, whether a
## low window should be a door, and which windows are drawn as one.
##
## Pure lookup, like DoorwayFinder: BuildWorld does the cutting. Lanes, lines and rows
## are as described there.
class_name FrameFitter

const CELL := Catalog.CELL
const WIDEST := 3  ## windows of 1 m joined side by side
const TALLEST := 2
const NEAR := 0.01  ## in cells
const IN_THE_WAY := "Something is in the way of the opening"

# Sides of a window in its own space, as bits.
const LEFT := 1
const RIGHT := 2
const DOWN := 4
const UP := 8


static func _size(def_id: String) -> Vector2i:
	var size := Catalog.pieces[def_id].size
	return Vector2i(roundi(size.x / CELL), roundi(size.y / CELL))


## The frame that fills an opening, its +z side facing the way `dir` goes.
static func piece(def_id: String, mat: String, site: DoorwayFinder.Site) -> SupportGraph.PieceNode:
	return SupportGraph.PieceNode.new(def_id, mat, site.box().get_center(),
			(0.0 if site.dir > 0 else PI) if site.axis == 0 else site.dir * PI / 2)


## The opening for a frame where it hangs now, or null when it doesn't sit in a wall and
## on the grid.
static func site_of(view: DoorwayFinder.View, p: SupportGraph.PieceNode) -> DoorwayFinder.Site:
	if p.pitch_steps != 0 or p.roll_steps != 0:
		return null
	var quarter := p.yaw / (PI / 2)
	if absf(quarter - roundf(quarter)) > NEAR:
		return null
	var turn := posmod(roundi(quarter), 4)
	var s := _blank(p.def_id, turn % 2, 1 if turn < 2 else -1)
	var at := (p.pos if s.axis == 0 else Vector3(p.pos.z, p.pos.y, p.pos.x)) / CELL
	var start := at.x - s.width / 2.0
	var base := at.y - s.rows / 2.0
	s.start = roundi(start)
	s.base = roundi(base)
	if absf(start - s.start) > NEAR or absf(base - s.base) > NEAR or not _find_wall(view, s, at.z):
		return null
	_judge(view, s)
	return s


static func _blank(def_id: String, axis: int, dir: int) -> DoorwayFinder.Site:
	var s := DoorwayFinder.Site.new()
	s.kind = DoorwayFinder.Kind.FRAME
	s.axis = axis
	s.dir = dir
	var size := _size(def_id)
	s.width = size.x
	s.rows = size.y
	return s


## Sets line and thickness of the wall whose middle is at `across` (in cells). Looks in
## the opening first, then beside it: the hole may have been cut by hand.
static func _find_wall(view: DoorwayFinder.View, s: DoorwayFinder.Site, across: float) -> bool:
	var line := roundi(across)
	for lane: int in range(s.start, s.start + s.width) + [s.start - 1, s.start + s.width]:
		for y in range(s.base, s.base + s.rows):
			if absf(across - line) < NEAR and view.solid(DoorwayFinder._wall(s.axis, lane, y, line)):
				s.line = line
				s.thick = 0
				return true
			var span := _span(view, s.axis, lane, y, floori(across - NEAR))
			if span.y > 0 and absf(span.x + span.y / 2.0 - across) < NEAR:
				_set_span(s, span)
				return true
	return false


## The blocks through the wall at one cell: first one and how many, 0 if there is none
## or it is no wall but something thicker.
static func _span(view: DoorwayFinder.View, axis: int, lane: int, y: int, cell: int) -> Vector2i:
	if not view.solid(DoorwayFinder._cell(axis, lane, y, cell)):
		return Vector2i.ZERO
	var lo := cell
	var hi := cell
	while hi - lo < DoorwayFinder.MAX_THICK and view.solid(DoorwayFinder._cell(axis, lane, y, lo - 1)):
		lo -= 1
	while hi - lo < DoorwayFinder.MAX_THICK and view.solid(DoorwayFinder._cell(axis, lane, y, hi + 1)):
		hi += 1
	var thick := hi - lo + 1
	return Vector2i(lo, thick) if thick <= DoorwayFinder.MAX_THICK else Vector2i.ZERO


static func _set_span(s: DoorwayFinder.Site, span: Vector2i) -> void:
	s.thick = span.y
	s.line = span.x if s.dir > 0 else span.x + span.y


## Cells just outside either face of the wall.
static func _faces(s: DoorwayFinder.Site) -> Array[int]:
	var lo := mini(s.line, s.line + s.dir * s.thick)
	return [lo - 1, lo + s.thick]


## Lists what the opening takes out, or says what is in the way.
static func _judge(view: DoorwayFinder.View, s: DoorwayFinder.Site) -> void:
	s.refused = ""
	s.keys.clear()
	for lane in range(s.start, s.start + s.width):
		for y in range(s.base, s.base + s.rows):
			for k in DoorwayFinder._keys(s, lane, y):
				if view.solid(k):
					s.keys.append(k)
			for face in _faces(s):  # a floor or another wall meets this one here
				if view.solid(DoorwayFinder._cell(s.axis, lane, y, face)) or (lane > s.start
						and view.solid(DoorwayFinder._wall(1 - s.axis, face, y, lane))):
					s.refused = IN_THE_WAY
	# Frames edge to edge touch, and things may stand on the floor right below.
	var box := s.box()
	var slim := Vector3(-0.05, -0.05, 0.05) if s.axis == 0 else Vector3(0.05, -0.05, -0.05)
	if view.blocked.is_valid() and view.blocked.call(AABB(box.position - slim, box.size + 2 * slim)):
		s.refused = IN_THE_WAY


## The door a window at floor level becomes, or null. Both sides need a floor to walk
## on, so an upstairs window stays one, and the wall has to go on above.
static func door_for(view: DoorwayFinder.View, p: SupportGraph.PieceNode, window: DoorwayFinder.Site) -> DoorwayFinder.Site:
	if p.def_id != "windowFrame":
		return null
	for face in _faces(window):
		if not _walkable(view, window, face):
			return null
	var s := _blank("doorOpen", window.axis, window.dir)
	s.start = window.start
	s.base = window.base
	s.line = window.line
	s.thick = window.thick
	for lane in range(s.start, s.start + s.width):
		for y in range(s.base + window.rows, s.base + s.rows + 1):
			if not DoorwayFinder._stands(view, s, lane, y):
				return null
	_judge(view, s)
	return s if s.refused == "" else null


## Can people stand in front of this face, at most one step below the opening?
static func _walkable(view: DoorwayFinder.View, s: DoorwayFinder.Site, face: int) -> bool:
	var row := _floor_row(view, s.axis, s.start + s.width / 2, s.base, face)
	return row == s.base or row == s.base - 1


## The lowest free row above the floor or ground under a cell, looking down from `y`.
static func _floor_row(view: DoorwayFinder.View, axis: int, lane: int, y: int, across: int) -> int:
	var ground := DoorwayFinder._ground_row(DoorwayFinder._ground(view, axis, lane, across))
	for row in range(y, maxi(ground, y - 8), -1):
		if view.solid(DoorwayFinder._cell(axis, lane, row - 1, across)):
			return row
	return ground if ground >= y - 8 else y - 8


## The window a turned door was hung as.
static func window_site(made: Reactions.Reaction) -> DoorwayFinder.Site:
	var s := _blank(made.def, made.site.axis, made.site.dir)
	s.start = made.site.start
	s.base = made.site.base
	s.line = made.site.line
	s.thick = made.site.thick
	return s


# ---------- pointing at a wall ----------
## Where a frame goes when the player points at the side of a wall: middle on the cursor,
## on the grid, doors down to the floor, clear of the frames already there. Null when it
## isn't a wall.
static func aim(view: DoorwayFinder.View, def_id: String, key: int, point: Vector3, normal: Vector3, turned: bool,
		list: Array) -> DoorwayFinder.Site:
	if NodeKey.is_piece(key) or absf(normal.y) > 0.5:
		return null
	var axis := 0 if absf(normal.z) > 0.5 else 1
	var s := _blank(def_id, axis, -1 if (normal.z if axis == 0 else normal.x) > 0 else 1)
	var at := point / CELL
	if axis == 1:
		at = Vector3(at.z, at.y, at.x)
	if NodeKey.is_wall(key):
		var w := NodeKey.wall_of(key)
		if w.w != axis:
			return null  # its end
		s.line = w.z if axis == 0 else w.x
	else:
		var c := NodeKey.cell_of(key)
		var span := _span(view, axis, c.x if axis == 0 else c.z, c.y, c.z if axis == 0 else c.x)
		if span.y == 0:
			return null
		_set_span(s, span)
	s.start = roundi(at.x - s.width / 2.0)
	s.base = roundi(at.y - s.rows / 2.0)
	var under := -1000000
	for face in _faces(s):
		under = maxi(under, _floor_row(view, axis, floori(at.x), floori(at.y), face))
	s.base = under if s.rows >= DoorwayFinder.DOOR_ROWS else maxi(s.base, under)
	for made: Reactions.Reaction in list:
		if made.is_frame() and not made.plain and overlap(made.site, s):
			_step_aside(s, made.site)
	if turned:
		s.line += s.dir * s.thick
		s.dir = -s.dir
	_judge(view, s)
	return s


## Same wall and sharing at least one lane and row.
static func overlap(a: DoorwayFinder.Site, b: DoorwayFinder.Site) -> bool:
	return a.meets(b) and _faces(a) == _faces(b) and a.start < b.start + b.width and b.start < a.start + a.width


## Half over a neighbour, move beside or above it.
static func _step_aside(s: DoorwayFinder.Site, other: DoorwayFinder.Site) -> void:
	for by: int in [1, -1]:
		s.start += by
		if not overlap(s, other):
			return
		s.start -= by
	if s.rows >= DoorwayFinder.DOOR_ROWS:
		return
	for by: int in [1, -1]:
		s.base += by
		if not overlap(s, other):
			return
		s.base -= by


# ---------- joining windows ----------
## Windows that make one, as lists of reactions: edge to edge in one wall, a full
## rectangle, at most 3 m by 2 m. `apart`: look at the ones kept apart instead.
static func groups(list: Array, apart := false) -> Array[Array]:
	var by_place: Dictionary[Vector4i, Reactions.Reaction] = {}
	for made: Reactions.Reaction in list:
		if made.is_frame() and made.def == "windowFrame" and not made.plain and not made.turned and made.apart == apart:
			by_place[_place(made.site)] = made
	var found: Array[Array] = []
	if by_place.size() < 2:
		return found
	var places := by_place.keys()
	places.sort()
	var taken := {}
	var fits := func(at: Vector4i, first: Reactions.Reaction) -> bool:
		return by_place.has(at) and not taken.has(at) and by_place[at].mat == first.mat \
				and by_place[at].site.thick == first.site.thick
	for at: Vector4i in places:
		if taken.has(at):
			continue
		var first := by_place[at]
		var size := first.site.width
		var wide := 1
		while wide < WIDEST and fits.call(at + Vector4i(0, 0, 0, wide * size), first):
			wide += 1
		var tall := 1
		while tall < TALLEST and range(wide).all(func(i: int) -> bool:
				return fits.call(at + Vector4i(0, 0, tall * size, i * size), first)):
			tall += 1
		if wide * tall == 1:
			continue
		var group := []
		for j in tall:
			for i in wide:
				var one := at + Vector4i(0, 0, j * size, i * size)
				taken[one] = true
				group.append(by_place[one])
		found.append(group)
	return found


## Wall, then row and lane, so sorting goes along each row from the bottom.
static func _place(s: DoorwayFinder.Site) -> Vector4i:
	return Vector4i(s.axis, _faces(s)[0], s.base, s.start)


## Piece id to the sides it shares with the rest of its group.
static func open_sides(list: Array, pieces: Dictionary) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	if list.is_empty():
		return out
	for group in groups(list):
		for made: Reactions.Reaction in group:
			var id := made.doors[0]
			if not pieces.has(id):
				continue
			var right: Vector3 = pieces[id].at.basis.x
			var along := right.x if made.site.axis == 0 else right.z
			var sides := 0
			for other: Reactions.Reaction in group:
				var step := Vector2i(other.site.start - made.site.start, other.site.base - made.site.base) / made.site.width
				if step.y == 0 and absi(step.x) == 1:
					sides |= RIGHT if step.x * along > 0 else LEFT
				elif step.x == 0 and absi(step.y) == 1:
					sides |= UP if step.y > 0 else DOWN
			if sides != 0:
				out[id] = sides
	return out
