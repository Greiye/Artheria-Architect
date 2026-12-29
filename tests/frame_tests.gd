class_name FrameTests
extends RefCounted
## Windows and doors that cut their own hole, merge, and turn into doors.


static func run(t: TestRun) -> void:
	for block: bool in [false, true]:
		for axis in 2:
			for back: bool in [false, true]:
				_hangs(t, block, axis, back)
	_merges(t)
	_turns(t)
	_leaves_alone(t)
	_keeps(t)
	_aims(t)
	_hangs_or_not(t)
	_cost(t)


## Puts a piece in the wall of ReactionTests' house: the front one along x, or the one
## along z at its low side. `along` is in metres, `y` the middle.
static func _hang(w: BuildWorld, def: String, along: float, y: float, axis := 0, back := false, mat := "wood") -> int:
	var block := not w.cells.is_empty() and w.walls.is_empty()
	var across := (0.0 if axis == 0 else -3.0) + (0.25 if block else 0.0)
	var at := Vector3(along, y, across) if axis == 0 else Vector3(across, y, along)
	return w.place_piece(def, mat, at, axis * PI / 2 + (PI if back else 0.0))


static func _hangs(t: TestRun, block: bool, axis: int, back: bool) -> void:
	var name := "frame (%s, along %s%s): " % ["block" if block else "thin", "xz"[axis], ", turned" if back else ""]
	var w := ReactionTests._house(block)
	for k: int in w.mats:
		w.paint([k], "#aa3311")
	var start := ReactionTests._text(w)
	var solid := ReactionTests._solid(w)
	var n := w.mats.size()
	var along := 0.0 if axis == 0 else 3.0
	var id := _hang(w, "windowFrame", along, 2, axis, back)
	t.check(id > 0 and w.mats.size() == n + 1 - 4 and w.reactions.size() == 1, name + "a window cuts its own hole")
	var with := ReactionTests._text(w)
	w.undo()
	t.check(ReactionTests._text(w) == start, name + "one undo takes back window and hole")
	w.redo()
	t.check(ReactionTests._text(w) == with, name + "redo brings both back")
	var copy := BuildWorld.new()
	t.check(copy.load_save(JsonText.parse(JsonText.stringify(w.serialize()))) == "" and ReactionTests._text(copy) == with,
			name + "the save keeps it")
	copy.carve([NodeKey.piece(id)])
	t.check(ReactionTests._solid(copy) == solid and copy.reactions.is_empty(),
			name + "taking the window out after a reload closes the wall, paint included")
	w.toggle_plain(w.reactions[0])
	t.check(ReactionTests._solid(w) == solid and w.reactions[0].plain, name + "make plain gives the whole wall back")
	w.toggle_plain(w.reactions[0])
	t.check(w.mats.size() == n + 1 - 4 and not w.reactions[0].plain, name + "and once more hangs the window again")

	w = ReactionTests._house(block)
	n = w.mats.size()
	_hang(w, "doorFrame", along, 1.5, axis, back)
	t.check(w.mats.size() == n + 1 - 8 and w.reactions.size() == 1, name + "a door cuts its own hole")


## Windows with a side drawn open, by piece id.
static func _joined(w: BuildWorld) -> int:
	return w.joined.size()


static func _vertices(w: BuildWorld) -> int:
	return w.chunks.keys().reduce(func(n: int, c: int) -> int: return n + MeshBuilder.build_chunk(w, c).vertices.size(), 0)


static func _merges(t: TestRun) -> void:
	for back: bool in [false, true]:
		for axis in 2:
			var w := ReactionTests._house()
			var mid := 0.0 if axis == 0 else 3.0
			var a := _hang(w, "windowFrame", mid - 0.5, 2, axis, back)
			t.check(_joined(w) == 0, "frame: a window alone has all its sides")
			w.dirty_chunks.clear()
			var b := _hang(w, "windowFrame", mid + 0.5, 2, axis, back)
			t.check(w.joined.has(a) and w.joined.has(b) and w.joined[a] != w.joined[b]
					and w.dirty_chunks.has(BuildWorld.chunk_at(w.pieces[a].pos)),
					"frame: edge to edge they become one window")
			# The open side of each must face the other.
			for id: int in [a, b]:
				var p := w.pieces[id]
				var out := p.at.basis.x if w.joined[id] & FrameFitter.RIGHT else -p.at.basis.x
				var other := w.pieces[b if id == a else a]
				t.check(out.dot(other.pos - p.pos) > 0.9, "frame: the shared side is the open one")
			w.undo()
			t.check(_joined(w) == 0, "frame: undo parts them")
			w.redo()
			w.toggle_plain(w.reactions[0])
			t.check(_joined(w) == 0 and w.pieces.size() == 2, "frame: X gives the separate windows back")
			w.toggle_plain(w.reactions[1])
			t.check(_joined(w) == 2, "frame: X again joins them")
			w.carve([NodeKey.piece(b)])
			t.check(_joined(w) == 0 and w.pieces.size() == 1, "frame: taking one out leaves the other whole")

	var w := ReactionTests._house(false, "wood")
	var ids := []
	for i in 4:
		ids.append(_hang(w, "windowFrame", -1.5 + i, 2.5))
	t.check(_joined(w) == 3 and not w.joined.has(ids[3]), "frame: at most 3 m wide")
	w = ReactionTests._house()
	var n := 0
	for x: int in [-1, 0, 1]:
		n = w.walls.size()
		_hang(w, "windowFrame", x, 2)
	t.check(w.walls.size() == n and w.react_notes.size() == 1 and _joined(w) == 2,
			"frame: stone can't carry 3 m, so the third window cuts nothing and says why")
	w = ReactionTests._house()
	for y: float in [1.5, 2.5]:
		for x: float in [-0.5, 0.5]:
			_hang(w, "windowFrame", x, y)
	t.check(_joined(w) == 4, "frame: two by two makes one window 2 m tall")
	var whole := _vertices(w)
	w.toggle_plain(w.reactions[0])
	t.check(_vertices(w) == whole, "frame: joining costs no triangles")
	w = ReactionTests._house()
	_hang(w, "windowFrame", -0.5, 2)
	_hang(w, "windowFrame", 0.5, 2.5)
	t.check(_joined(w) == 0, "frame: windows at different heights stay apart")
	_hang(w, "windowFrame", 1.5, 2.5, 0, false, "stone")
	t.check(_joined(w) == 0, "frame: and so do frames of another material")
	w.replace_material([NodeKey.piece(3)], "wood")
	t.check(_joined(w) == 2, "frame: until they match")


static func _turns(t: TestRun) -> void:
	for block: bool in [false, true]:
		var w := ReactionTests._house(block)
		var solid := ReactionTests._solid(w)
		var n := w.mats.size()
		var id := _hang(w, "windowFrame", 0, 1)
		t.check(w.pieces[id].def_id == "doorOpen" and w.mats.size() == n + 1 - 8, "frame: a window at floor level becomes a door")
		var nav := NavGrid.of(w)
		var inside := nav.nearest(Vector3(0, 0.5, 3), 1)
		t.check(inside >= 0 and not nav.path_to(inside, nav.ways_from(nav.nearest(Vector3(0, 0, -3)))).is_empty(),
				"frame: people can walk in through it")
		w.toggle_plain(w.reactions[0])
		t.check(w.pieces[id].def_id == "windowFrame" and w.pieces[id].pos.y == 1 and w.mats.size() == n + 1 - 4,
				"frame: X makes it the window it was")
		var kept := ReactionTests._text(w)
		var copy := BuildWorld.new()
		copy.load_save(JsonText.parse(JsonText.stringify(w.serialize())))
		t.check(ReactionTests._text(copy) == kept, "frame: which the save remembers")
		w.toggle_plain(w.reactions[0])
		t.check(w.pieces[id].def_id == "doorOpen", "frame: X again makes it a door")
		w.carve([NodeKey.piece(id)])
		t.check(ReactionTests._solid(w) == solid, "frame: taking that door out closes the wall")
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 0, 6, true), "stone")  # as the Room tool builds it
	t.check(w.pieces[_hang(w, "windowFrame", 0, 0.5)].def_id == "doorOpen", "frame: also in a room level with the ground")
	w = BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 1, 12, true), "stone")
	w.place(_slab(6), "wood")
	t.check(w.pieces[_hang(w, "windowFrame", 0, 4)].def_id == "windowFrame", "frame: upstairs a low window stays a window")
	w = BuildWorld.new()
	w.place(BuilderOps.room_keys(-6, 0, 6, 12, 1, 4, true), "stone")
	t.check(w.pieces[_hang(w, "windowFrame", 0, 1)].def_id == "windowFrame", "frame: under a low wall too")


## A floor inside the house, at one row.
static func _slab(row: int) -> Array[int]:
	var keys: Array[int] = []
	for x in range(-6, 6):
		for z in range(0, 12):
			keys.append(NodeKey.cell(x, row, z))
	return keys


static func _leaves_alone(t: TestRun) -> void:
	var w := ReactionTests._house()
	var n := w.walls.size()
	w.react = false
	_hang(w, "windowFrame", 0, 2)
	t.check(w.walls.size() == n and w.reactions.is_empty(), "frame: switched off, a window only hangs there")
	w = ReactionTests._house()
	w.place_piece("windowFrame", "wood", Vector3(0, 2, 0), PI / 12)
	w.place_piece("windowFrame", "wood", Vector3(2, 2.1, 0))
	w.place_piece("windowFrame", "wood", Vector3(-2, 0.5, -2))
	t.check(w.walls.size() == n and w.reactions.is_empty(), "frame: askew, off the grid or away from a wall, nothing is cut")
	w = ReactionTests._house()
	w.place_decor(BuilderOps.decor_json("torch", Vector3(0, 2, -0.08), PI))
	_hang(w, "windowFrame", 0, 2)
	t.check(w.walls.size() == n and w.react_notes.size() == 1, "frame: a torch in the way is left alone, with a reason")
	w = ReactionTests._house()
	w.place(_slab(4), "wood")
	n = w.walls.size()
	_hang(w, "windowFrame", 0, 2.5)
	t.check(w.walls.size() == n and w.react_notes.size() == 1, "frame: no hole where a floor meets the wall")
	w = ReactionTests._house()
	_hang(w, "windowFrame", 0, 2)
	n = w.walls.size()
	_hang(w, "windowFrame", 0.5, 2)
	t.check(w.walls.size() == n and w.react_notes.size() == 1, "frame: nor on top of another window")

	w = ReactionTests._house()
	w.carve(BuilderOps.wall_run_keys(-1, 0, 1, 0, 3, 2, true))
	var holed := ReactionTests._solid(w)
	var id := _hang(w, "windowFrame", 0, 2)
	t.check(w.reactions.size() == 1, "frame: a hole cut by hand takes a window as before")
	w.carve([NodeKey.piece(id)])
	t.check(ReactionTests._solid(w) == holed, "frame: and stays when the window goes")


static func _keeps(t: TestRun) -> void:
	var w := ReactionTests._house()
	_hang(w, "windowFrame", 0, 2)
	var hole: Array = w.reactions[0].before.keys()
	w.place(hole, "wood")
	t.check(w.reactions.is_empty() and w.has(hole[0]), "frame: a hole filled by hand is the player's")
	w = ReactionTests._house()
	_hang(w, "windowFrame", 0, 2)
	w.carve(w.mats.keys())
	t.check(w.mats.is_empty() and w.reactions.is_empty(), "frame: a torn down house leaves nothing behind")
	w = ReactionTests._house()
	_hang(w, "windowFrame", 2, 2)
	ReactionTests._stroke(w, -5, -0.5)
	t.check(w.reactions.size() == 2 and w.pieces.size() == 2, "frame: a path opens its doorway beside a window")
	w = ReactionTests._house()
	_hang(w, "windowFrame", 0, 2)
	ReactionTests._stroke(w, -5, -0.5)
	t.check(w.reactions.size() == 1 and w.pieces.size() == 1, "frame: but not through one")
	for bad: Variant in [[{"kind": "frame", "at": [0, 0, 1, 0, -1, 2, 1, 2]}],
			[{"kind": "frame", "at": [0, 0, 1, 0, -1, 2, 1, 2], "piece": "cheese", "mat": "wood"}],
			[{"kind": "frame", "at": [0, 0, 1, 0, -1, 2, 1, 2], "piece": "windowFrame", "mat": 4}]]:
		t.check(Reactions.from_json(bad).is_empty(), "frame: a damaged entry is dropped")


static func _aims(t: TestRun) -> void:
	for block: bool in [false, true]:
		var w := ReactionTests._house(block)
		var n := w.mats.size()
		var key := NodeKey.cell(0, 3, 0) if block else NodeKey.wall(0, 3, 0, 0)
		var face := Vector3(0.1, 1.9, 0.0 if block else -0.06)
		var site := w.aim_frame("windowFrame", key, face, Vector3.FORWARD)
		t.check(site != null and site.start == -1 and site.base == 3 and site.dir == 1, "frame: aimed at a wall it snaps in, on the grid")
		var p := FrameFitter.piece("windowFrame", "wood", site)
		w.place_piece(p.def_id, p.mat, p.pos, p.yaw)
		t.check(w.mats.size() == n + 1 - 4, "frame: and cuts where the ghost was")
		site = w.aim_frame("windowFrame", NodeKey.cell(1, 3, 0) if block else NodeKey.wall(1, 3, 0, 0), Vector3(0.7, 1.9, face.z), Vector3.FORWARD)
		t.check(site.start == 1 and site.refused == "", "frame: aimed half over a window it moves beside it")
		w = ReactionTests._house(block)
		site = w.aim_frame("doorFrame", key, face, Vector3.FORWARD)
		t.check(site.base == 1 and site.rows == 4, "frame: a door goes down to the floor")
		site = w.aim_frame("windowFrame", NodeKey.cell(0, 1, 0) if block else NodeKey.wall(0, 1, 0, 0), Vector3(0.1, 0.55, face.z), Vector3.FORWARD)
		t.check(site.base == 1, "frame: a window stops at the floor")
		site = w.aim_frame("windowFrame", key, Vector3(0.1, 1.9, 0.5 if block else 0.06), Vector3.BACK)
		t.check(site.dir == -1, "frame: from inside it faces the other way")
	var w := ReactionTests._house()
	t.check(w.aim_frame("windowFrame", NodeKey.cell(0, 0, 3), Vector3(0, 0.5, 1.7), Vector3.UP) == null, "frame: a floor is no place to hang it")


static func _hangs_or_not(t: TestRun) -> void:
	var w := ReactionTests._house(true)
	var key := NodeKey.cell(0, 3, 0)
	var site := w.aim_frame("windowFrame", key, Vector3(0.1, 1.9, 0), Vector3.FORWARD)
	t.check(w.hang_frame("windowFrame", "wood", site) and w.reactions.size() == 1, "frame: hung where it was aimed")
	w.undo()
	t.check(w.reactions.is_empty() and w.pieces.is_empty(), "frame: which is one undo step")
	w.place_decor(BuilderOps.decor_json("torch", Vector3(0, 2, 0), PI))
	var start := ReactionTests._text(w)
	site = w.aim_frame("windowFrame", key, Vector3(0.1, 1.9, 0), Vector3.FORWARD)
	t.check(site.refused != "" and not w.hang_frame("windowFrame", "wood", site) and ReactionTests._text(w) == start
			and w.react_notes.size() == 1, "frame: nothing is left inside the wall when it can't be cut")
	w.undo()
	t.check(w.decor.is_empty(), "frame: and nothing to undo")


static func _cost(_t: TestRun) -> void:
	var w := BuildingExport.parse(TestRun.fixture("tavern")).world
	for k: int in w.walls:
		var at := NodeKey.wall_of(k)
		if at.w != 0:
			continue
		var site := w.aim_frame("windowFrame", k, Vector3(at.x + 0.5, at.y + 0.5, at.z) * 0.5, Vector3.BACK)
		if site == null or site.refused != "":
			continue
		var p := FrameFitter.piece("windowFrame", "wood", site)
		print("  PERF frame: a window in the tavern %.1f ms, " % TestRun.time(w.place_piece.bind(p.def_id, p.mat, p.pos, p.yaw)))
		w.undo()
		w.react = false
		print("  PERF frame: %.1f ms without a hole" % TestRun.time(w.place_piece.bind(p.def_id, p.mat, p.pos, p.yaw)))
		return
