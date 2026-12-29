## Openings the building made by itself: what stood there before, and the spots the
## player turned back to plain. This decides; BuildWorld changes the blocks, inside the
## undo step of the edit that called for it.
class_name Reactions


## Never changed once made: undo shares them, so an edit puts a new one in the list.
class Reaction:
	var site: DoorwayFinder.Site
	## The player wants this spot left alone; nothing opens here until they say so.
	var plain := false
	## Key to block or wall as it was, paint included.
	var before: Dictionary[int, RefCounted] = {}
	var doors: Array[int] = []  ## piece ids
	# Only for a window or door the player hung:
	var def := ""  ## what they hung
	var mat := ""
	var turned := false  ## it stood at floor level and became a door
	var apart := false  ## stays the window it was hung as: not joined, not a door

	func with(change: Dictionary) -> Reaction:
		var r := Reaction.new()
		for field: StringName in [&"site", &"plain", &"before", &"doors", &"def", &"mat", &"turned", &"apart"]:
			r.set(field, change.get(field, get(field)))
		return r

	func is_frame() -> bool:
		return site.kind == DoorwayFinder.Kind.FRAME

	func as_plain() -> Reaction:
		var r := Reaction.new()
		r.site = site
		r.plain = true
		return r


class Plan:
	var close: Array[Reaction] = []  ## put the wall back
	var forget: Array[Reaction] = []  ## the wall around it is gone
	var open: Array[DoorwayFinder.Site] = []
	var refused: Array[DoorwayFinder.Site] = []

	func is_empty() -> bool:
		return close.is_empty() and forget.is_empty() and open.is_empty()


## What should change after an edit that touched an area (grid points, end exclusive).
static func plan(list: Array, view: DoorwayFinder.View, area: Rect2i) -> Plan:
	var out := Plan.new()
	var near: Array[Reaction] = []
	for r: Reaction in list:
		if r.is_frame():
			continue
		if not area.grow(3).intersects(footprint(r.site)):
			continue
		if not DoorwayFinder.framed(view, r.site):
			out.forget.append(r)
			continue
		near.append(r)
		for k in r.before:
			view.ghost[k] = true
	var wanted := DoorwayFinder.find(view, area)
	for r in near:
		if r.plain:
			wanted = wanted.filter(func(s: DoorwayFinder.Site) -> bool: return not s.meets(r.site))
			continue
		var stays := DoorwayFinder.path_at(view, r.site)
		for s: DoorwayFinder.Site in wanted.duplicate():
			if not s.meets(r.site):
				continue
			# Repainting beside a doorway doesn't move it. A path that now goes through
			# the building does turn its door into an arch.
			if stays and s.refused == "" and s.kind != r.site.kind:
				stays = false
			else:
				wanted.erase(s)
		if not stays:
			out.close.append(r)
	for s in wanted:
		(out.open if s.refused == "" else out.refused).append(s)
	view.ghost.clear()
	return out


## The reaction at a point in the world, or null.
static func at(list: Array, point: Vector3) -> Reaction:
	for r: Reaction in list:
		if r.site.box().grow(0.3).has_point(point):
			return r
	return null


## Grid points covered on the ground.
static func footprint(s: DoorwayFinder.Site) -> Rect2i:
	var lo := mini(s.line, s.line + s.dir * s.thick)
	var r := Rect2i(s.start, lo, s.width + 1, s.thick + 1)
	return r if s.axis == 0 else Rect2i(r.position.y, r.position.x, r.size.y, r.size.x)


# ---------- saving ----------
# One entry: {kind, at: [axis, line, dir, thick, start, width, base, rows]}, then either
# plain: true, or doors (piece ids) and before: rows as in the save's cells and walls,
# with the material by name. A "frame" also has piece and mat, and turned or apart.
const KINDS: Array[String] = ["door", "arch", "gap", "frame"]
const AT: Array[StringName] = [&"axis", &"line", &"dir", &"thick", &"start", &"width", &"base", &"rows"]


static func to_json(list: Array) -> Array:
	return list.map(func(r: Reaction) -> Dictionary:
		var o := {"kind": KINDS[r.site.kind], "at": AT.map(func(f: StringName) -> int: return r.site.get(f))}
		if r.is_frame():
			o["piece"] = r.def
			o["mat"] = r.mat
			if r.turned:
				o["turned"] = true
			if r.apart:
				o["apart"] = true
		if r.plain:
			o["plain"] = true
			return o
		o["doors"] = r.doors.duplicate()
		var rows := []
		for k in r.before:
			var n := r.before[k]
			if n is SupportGraph.WallNode:
				var w := NodeKey.wall_of(k)
				rows.append([w.x, w.y, w.z, w.w, n.mat, n.paint0 if n.paint0 else 0, n.paint1 if n.paint1 else 0])
			else:
				var c := NodeKey.cell_of(k)
				rows.append([c.x, c.y, c.z, n.mat, n.paint if n.paint else 0, n.shape if n.shape else 0])
		o["before"] = rows
		return o)


## Entries this version can't read are dropped: their openings stay as ordinary blocks.
static func from_json(data: Variant) -> Array:
	var list := []
	for o: Variant in JsonText.list(data):
		var r := _read(o)
		if r != null:
			list.append(r)
	return list


static func _read(o: Variant) -> Reaction:
	if not o is Dictionary or not o.get("kind") is String or not o.kind in KINDS \
			or not o.get("at") is Array or o.at.size() != AT.size() \
			or not o.at.all(JsonText.is_num):
		return null
	var r := Reaction.new()
	r.site = DoorwayFinder.Site.new()
	r.site.kind = KINDS.find(o.kind) as DoorwayFinder.Kind
	for i in AT.size():
		r.site.set(AT[i], int(o.at[i]))
	if r.is_frame():
		if not o.get("piece") is String or not Catalog.pieces.has(o.piece) or not o.get("mat") is String \
				or not Catalog.materials.has(o.mat):
			return null
		r.def = o.piece
		r.mat = o.mat
		r.turned = o.get("turned") is bool and o.turned
		r.apart = o.get("apart") is bool and o.apart
	r.plain = o.get("plain") is bool and o.plain
	if r.plain:
		return r
	for id: Variant in JsonText.list(o.get("doors")):
		if JsonText.is_num(id):
			r.doors.append(int(id))
	var thin := r.site.thick == 0
	for e: Variant in JsonText.list(o.get("before")):
		if not e is Array or e.size() != (7 if thin else 6) or not e.slice(0, 4 if thin else 3).all(JsonText.is_num):
			return null
		var mat: Variant = e[4 if thin else 3]
		if not mat is String or not Catalog.materials.has(mat):
			return null
		if thin:
			r.before[NodeKey.wall(e[0], e[1], e[2], e[3])] = SupportGraph.WallNode.new(mat, _text(e[5]), _text(e[6]))
		else:
			r.before[NodeKey.cell(e[0], e[1], e[2])] = SupportGraph.CellNode.new(mat, _text(e[4]), _text(e[5]))
	# A window in a hole cut by hand took nothing out.
	return null if (r.doors.is_empty() if r.is_frame() else r.before.is_empty()) else r


static func _text(v: Variant) -> Variant:
	return v if v is String and v != "" else null
