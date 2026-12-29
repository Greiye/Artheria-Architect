class_name DoorwayFinder
extends RefCounted
## Finds where a painted path meets a wall and what opening belongs there.
##
## Pure lookup: it reads blocks, walls and the path layer near a changed area and
## changes nothing. Grid points are the corners of the 0.5 m cells, which is also where
## the ground stores its layers. For a wall along x, "along" is x and "across" is z; for
## a wall along z it is the other way round. A lane is one cell of a wall's length.

const CELL := Catalog.CELL
const DOOR_ROWS := 4 ## 2 m
const MAX_RUN := 14 ## A path touching more wall than this runs beside it, not into it.
const MAX_THICK := 2
const MAX_REACH := 40

## A FRAME is a window or door the player hung; FrameFitter finds those.
enum Kind { DOOR, ARCH, GAP, FRAME }


## What the finder reads. `ghost` holds keys to treat as standing, so an opening that is
## already cut can be judged as if its wall were still whole.
class View:
	extends RefCounted
	var cells: Dictionary
	var walls: Dictionary
	var ghost: Dictionary = {}
	var is_path: Callable ## (gx: int, gz: int) -> bool, by grid point
	var ground: Callable ## (x: float, z: float) -> float, in metres
	var blocked: Callable ## (box: AABB) -> bool: furniture, machines or pieces in the way
	var covered: Callable ## (x: float, y: float, z: float) -> bool: a roof overhead; optional

	func solid(key: int) -> bool:
		return ghost.has(key) or (cells.has(key) if key >= 0 else walls.has(key))


class Site:
	extends RefCounted
	var kind: Kind
	var axis: int ## 0 = wall along x, 1 = wall along z
	var line: int ## Grid line of the face the path comes from
	var dir: int ## Which way the path goes in, +1 or -1 across
	var thick: int ## Cells deep; 0 = a thin edge wall
	var start: int ## First lane
	var width: int ## Lanes
	var base: int ## First open row
	var rows: int
	var keys: PackedInt64Array ## Blocks or edge walls the opening takes out
	var refused := "" ## Why nothing is cut, in words for the player; empty = fine

	func box() -> AABB:
		var lo := mini(line, line + dir * thick) * CELL
		var deep := maxf(thick * CELL, 0.15)
		if thick == 0:
			lo -= deep / 2
		var at := Vector3(start * CELL, base * CELL, lo)
		var size := Vector3(width * CELL, rows * CELL, deep)
		if axis == 1:
			at = Vector3(at.z, at.y, at.x)
			size = Vector3(size.z, size.y, size.x)
		return AABB(at, size)

	## Same wall, touching or overlapping lanes and rows.
	func meets(o: Site) -> bool:
		if axis != o.axis:
			return false
		var a0 := mini(line, line + dir * thick)
		var b0 := mini(o.line, o.line + o.dir * o.thick)
		return a0 <= b0 + o.thick and b0 <= a0 + thick \
			and start <= o.start + o.width and o.start <= start + width \
			and base < o.base + o.rows and o.base < base + rows


static func _cell(axis: int, along: int, y: int, across: int) -> int:
	return NodeKey.cell(along, y, across) if axis == 0 else NodeKey.cell(across, y, along)


static func _wall(axis: int, along: int, y: int, line: int) -> int:
	return NodeKey.wall(along, y, line, 0) if axis == 0 else NodeKey.wall(line, y, along, 1)


## Openings called for by the path inside `area` (grid points, end exclusive).
static func find(view: View, area: Rect2i) -> Array[Site]:
	var out: Array[Site] = []
	var seen := {}
	for gz in range(area.position.y, area.end.y):
		for gx in range(area.position.x, area.end.x):
			if not view.is_path.call(gx, gz):
				continue
			for axis in 2:
				var along := gx if axis == 0 else gz
				var across := gz if axis == 0 else gx
				for dir: int in [-1, 1]:
					var line := across + dir
					if not _wall_near(view, axis, along, line, dir):
						continue
					var run := _run(view, axis, along, across)
					var id := Vector4i(axis, dir, line, run.x)
					if seen.has(id):
						continue
					seen[id] = true
					var site := _site(view, axis, dir, line, run)
					if site != null and not out.any(func(o: Site) -> bool: return o.meets(site)):
						out.append(site)
	return out


## Does a path still lead up to this opening, from either side?
static func path_at(view: View, site: Site) -> bool:
	var back := site.line + site.dir * site.thick
	for along in range(site.start, site.start + site.width + 1):
		if _path(view, site.axis, along, site.line - site.dir):
			return true
		if site.kind != Kind.DOOR and _path(view, site.axis, along, back + site.dir):
			return true
	return false


static func _path(view: View, axis: int, along: int, across: int) -> bool:
	return view.is_path.call(along, across) if axis == 0 else view.is_path.call(across, along)


static func _ground(view: View, axis: int, along: int, across: int) -> float:
	return view.ground.call(along * CELL, across * CELL) if axis == 0 \
		else view.ground.call(across * CELL, along * CELL)


static func _ground_row(h: float) -> int:
	return ceili(h / CELL - 0.2)


## The across index of the cell just past grid line `line`, going `dir`.
static func _past(line: int, dir: int) -> int:
	return line if dir > 0 else line - 1


static func _wall_near(view: View, axis: int, along: int, line: int, dir: int) -> bool:
	var y := _ground_row(_ground(view, axis, along, line - dir)) + 1
	return view.solid(_wall(axis, along, y, line)) or view.solid(_wall(axis, along - 1, y, line)) \
		or view.solid(_cell(axis, along, y, _past(line, dir))) \
		or view.solid(_cell(axis, along - 1, y, _past(line, dir)))


## First and last path point of the row through (along, across). Stops once it is too
## long to matter, so a wide square costs no more than a lane.
static func _run(view: View, axis: int, along: int, across: int) -> Vector2i:
	var lo := along
	var hi := along
	while along - lo <= MAX_RUN and _path(view, axis, lo - 1, across):
		lo -= 1
	while hi - along <= MAX_RUN and _path(view, axis, hi + 1, across):
		hi += 1
	return Vector2i(lo, hi)


static func _points(run: Vector2i) -> int:
	return run.y - run.x + 1


## Does the path really come up to the wall, instead of brushing past it? Follows it
## outward row by row; it must be longer than it is wide, or join a wider road.
static func _leads_in(view: View, axis: int, dir: int, line: int, run: Vector2i) -> bool:
	var widest := _points(run)
	if widest > MAX_RUN:
		return false
	var row := run
	for depth in range(1, MAX_REACH):
		var mid := (row.x + row.y) / 2
		var across := line - dir * (depth + 1)
		if not _path(view, axis, mid, across):
			return depth > widest
		row = _run(view, axis, mid, across)
		if _points(row) > MAX_RUN:
			return depth >= 2
		widest = maxi(widest, _points(row))
	return true


## Path points in a straight line behind the wall.
static func _depth_behind(view: View, axis: int, dir: int, back: int, mid: int, most: int) -> int:
	var n := 0
	while n < most and _path(view, axis, mid, back + dir * (n + 1)):
		n += 1
	return n


static func _site(view: View, axis: int, dir: int, line: int, run: Vector2i) -> Site:
	var n := _points(run)
	if n < 2 or not _leads_in(view, axis, dir, line, run):
		return null
	var best: Site = null
	# A path 2 m wide or more gets the wide opening, if the wall has room for it.
	for width: int in ([4, 2] if n >= 5 else [2]):
		var first := floori((run.x + run.y - width) / 2.0 + 0.5)
		for shift: int in [0, -1, 1, -2, 2]:
			if first + shift < run.x - 1 or first + shift + width > run.y + 1:
				continue
			var site := _fit(view, axis, dir, line, first + shift, width, n)
			if site != null and site.refused.is_empty():
				return site
			if best == null:
				best = site
	return best


static func _fit(view: View, axis: int, dir: int, line: int, start: int, width: int, n: int) -> Site:
	var mid := start + width / 2
	var front := _past(line, dir) - dir
	var row := _ground_row(_ground(view, axis, mid, line - dir))
	if view.solid(_cell(axis, mid, row, front)):
		return null # the path is buried under a floor here
	var s := Site.new()
	s.axis = axis
	s.dir = dir
	s.line = line
	s.start = start
	s.width = width
	s.base = row
	s.rows = DOOR_ROWS
	if not view.solid(_wall(axis, start, row + 1, line)):
		while s.thick <= MAX_THICK and view.solid(_cell(axis, start, row + 1, _past(line, dir) + dir * s.thick)):
			s.thick += 1
		if s.thick == 0:
			return null
	if s.thick > MAX_THICK:
		s.refused = "The wall is too thick for the path to open"
		return s
	var back := line + dir * s.thick
	var behind := _past(back, dir)
	var floored := view.solid(_cell(axis, mid, row, behind))
	if floored:
		if view.solid(_cell(axis, mid, row + 1, behind)):
			s.refused = "The floor inside is more than one step above the path"
			return s
		s.base = row + 1
	else:
		floored = view.solid(_cell(axis, mid, row - 1, behind))  # level with the ground

	# A doorway next to a doorway, or past the end of the wall, is no doorway.
	for lane: int in range(start - 1, start + width + 1):
		if not _stands(view, s, lane, s.base) or not _stands(view, s, lane, s.base + 1):
			return null
	var tops := 0
	var lowest := DOOR_ROWS + 1
	for lane in range(start, start + width):
		var h := 0
		while h <= DOOR_ROWS and _stands(view, s, lane, s.base + h):
			h += 1
		tops = maxi(tops, h)
		lowest = mini(lowest, h)
	var through := _depth_behind(view, axis, dir, back, mid, n + 1) > n
	if not through and not (floored or _roofed(view, axis, mid, s.base, behind)):
		return null # a path that just stops at a garden wall
	if lowest > DOOR_ROWS:
		s.kind = Kind.ARCH if through else Kind.DOOR
	elif through and tops <= DOOR_ROWS:
		s.kind = Kind.GAP
		s.rows = tops
	else:
		s.refused = "The wall is too low for a doorway"
		return s

	for lane in range(start, start + width):
		for y in range(s.base, s.base + s.rows):
			for k in _keys(s, lane, y):
				if view.solid(k):
					s.keys.append(k)
	if view.blocked.is_valid() and view.blocked.call(_way_through(s)):
		s.refused = "Something is in the way of the doorway"
	return s


## The room a person needs: the opening, what hangs on either face, and a step inside.
## It starts above the floor, so rugs and floor boards don't count.
static func _way_through(s: Site) -> AABB:
	var box := s.box().grow(0.05)
	box.position.y += 0.15
	box.size.y -= 0.2
	var step := Vector3(0, 0, 0.5 * s.dir) if s.axis == 0 else Vector3(0.5 * s.dir, 0, 0)
	return box.merge(AABB(box.position + step, box.size))


## Is there still wall on either side? Without it there is nothing to open or close.
static func framed(view: View, s: Site) -> bool:
	return _stands(view, s, s.start - 1, s.base) or _stands(view, s, s.start + s.width, s.base)


static func _keys(s: Site, lane: int, y: int) -> PackedInt64Array:
	if s.thick == 0:
		return [_wall(s.axis, lane, y, s.line)]
	var out: PackedInt64Array = []
	for i in s.thick:
		out.append(_cell(s.axis, lane, y, _past(s.line, s.dir) + s.dir * i))
	return out


static func _stands(view: View, s: Site, lane: int, y: int) -> bool:
	for k in _keys(s, lane, y):
		if not view.solid(k):
			return false
	return true


static func _roofed(view: View, axis: int, along: int, base: int, across: int) -> bool:
	for y in range(base + DOOR_ROWS, base + DOOR_ROWS + 12):
		if view.solid(_cell(axis, along, y, across)):
			return true
	if not view.covered.is_valid():
		return false
	var at := Vector3(along + 0.5, base + DOOR_ROWS, across + 0.5) * CELL
	if axis == 1:
		at = Vector3(at.z, at.y, at.x)
	return view.covered.call(at.x, at.y, at.z)
