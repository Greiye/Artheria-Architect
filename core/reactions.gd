class_name Reactions
extends RefCounted
## Remembers which openings the building made by itself, what stood there before, and
## which spots the player turned back to plain.
##
## It decides, BuildWorld does: plan() lists what to close and open after an edit, and the
## caller changes the blocks inside the same undo step.


class Reaction:
	extends RefCounted
	var site: DoorwayFinder.Site
	var plain := false ## The player wants the wall here; nothing opens until they say so.
	var before: Dictionary = {} ## key -> block or wall as it was, paint included


class Plan:
	extends RefCounted
	var close: Array[Reaction] = [] ## Put `before` back and forget the reaction
	var open: Array[DoorwayFinder.Site] = []
	var refused: Array[DoorwayFinder.Site] = []

	func is_empty() -> bool:
		return close.is_empty() and open.is_empty()


var list: Array[Reaction] = []


## What should change after an edit that touched `area` (grid points, end exclusive).
func plan(view: DoorwayFinder.View, area: Rect2i) -> Plan:
	var out := Plan.new()
	var near: Array[Reaction] = []
	for r in list:
		if area.grow(3).intersects(footprint(r.site)):
			near.append(r)
			if not r.plain:
				for k: int in r.before:
					view.ghost[k] = true
	var wanted := DoorwayFinder.find(view, area)
	for r in near:
		if r.plain:
			wanted = wanted.filter(func(s: DoorwayFinder.Site) -> bool: return not s.meets(r.site))
			continue
		var stays := DoorwayFinder.path_at(view, r.site)
		for s: DoorwayFinder.Site in wanted.duplicate():
			if s.meets(r.site):
				# Repainting beside a doorway doesn't move it; a path that now goes
				# through the building does turn its door into an arch.
				if stays and s.refused.is_empty() and s.kind != r.site.kind:
					stays = false
				else:
					wanted.erase(s)
		if not stays:
			out.close.append(r)
	for s: DoorwayFinder.Site in wanted:
		(out.open if s.refused.is_empty() else out.refused).append(s)
	view.ghost.clear()
	return out


## The reaction that owns this point in the world, or null.
func at(point: Vector3) -> Reaction:
	for r in list:
		if r.site.box().grow(0.3).has_point(point):
			return r
	return null


## The player changed these blocks by hand: an opening they touch is theirs now, and the
## path leaves that spot alone.
func hand_edited(keys: Array) -> Array[Reaction]:
	var out: Array[Reaction] = []
	for r in list:
		if not r.plain and keys.any(func(k: int) -> bool: return r.before.has(k)):
			r.plain = true
			r.before = {}
			out.append(r)
	return out


## Grid points covered on the ground.
static func footprint(s: DoorwayFinder.Site) -> Rect2i:
	var lo := mini(s.line, s.line + s.dir * s.thick)
	var r := Rect2i(s.start, lo, s.width + 1, s.thick + 1)
	return r if s.axis == 0 else Rect2i(r.position.y, r.position.x, r.size.y, r.size.x)
