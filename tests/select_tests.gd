## Deleting and moving many things in one edit.
extends RefCounted


static func _text(w: BuildWorld) -> String:
	return TestRun.canon(w.serialize())


static func run(t: TestRun) -> void:
	_deletes(t)
	_moves(t)
	_windows(t)
	_faces(t)


static func _hut() -> BuildWorld:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(0, 0, 8, 8, 1, 6, true), "stone")
	w.place_decor(MachineCatalog.part_json("logic_lever", Vector3(1, 1, 0.075), 0, true))
	w.place_decor(MachineCatalog.part_json("mech_door", Vector3(2, 0.5, 2), 0))
	w.cycle_link(1, 2)
	w.place_roof(w.roof_over(w.all_nodes(), false, 45, "thatch"))
	return w


static func _deletes(t: TestRun) -> void:
	var w := _hut()
	var before := _text(w)
	w.remove_things(w.all_nodes(), [1, 2], w.roofs.duplicate())
	t.check(w.mats.is_empty() and w.decor.is_empty() and w.links.is_empty() and w.roofs.is_empty(), "delete: a whole hut at once")
	w.undo()
	t.check(_text(w) == before, "delete: one undo step brings all of it back")
	w.remove_things([], [1])
	t.check(w.decor.size() == 1 and w.links.is_empty(), "delete: a part's links go with it")


static func _moves(t: TestRun) -> void:
	var w := _hut()
	var before := _text(w)
	var problem := w.move_things(w.all_nodes(), [1, 2], w.roofs.duplicate(), Vector3i(3, 0, -2))
	t.check(problem == "", "move: a whole hut over its own place (%s)" % problem)
	t.check(w.walls.has(NodeKey.wall(3, 1, -2, 0)) and not w.walls.has(NodeKey.wall(0, 1, 0, 1)), "move: the walls")
	t.check(DecorShape.pos_of(w.decor_by_id(2)).is_equal_approx(Vector3(3.5, 0.5, 1)) and w.links.size() == 1, "move: parts keep their links")
	t.check(is_equal_approx(w.roof_defs()[0].x0, 1.5), "move: the roof")
	w.undo()
	t.check(_text(w) == before, "move: one undo step")

	t.check(w.move_things([], [1], [], Vector3i(0, 0, 3)) == "It has nothing to hold on to there.", "move: a lever needs its wall")
	t.check(_text(w) == before, "move: a refused move changes nothing")
	t.check(w.move_things([], [1], [], Vector3i(2, 1, 0)) == "", "move: along the wall it is fine")
	w.undo()
	t.check(w.move_things([NodeKey.wall(0, 1, 0, 0)], [], [], Vector3i(1, 0, 0)) == "Something is in the way.", "move: not into another wall")
	t.check(w.move_things([NodeKey.wall(0, 1, 0, 0)], [], [], Vector3i(0, 30, 0)) == "Part of the building would fall."
			and _text(w) == before, "move: not up in the air")
	w.place_decor(MachineCatalog.part_json("logic_not", Vector3(2, 1, 0.075), 0, true))
	t.check(w.move_things([], [1], [], Vector3i(2, 0, 0)) == "Something is in the way.", "move: not onto another part")


static func _windows(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(BuilderOps.wall_run_keys(0, 0, 16, 0, 0, 6, true), "wood")
	var whole := w.walls.size()
	w.hang_frame("windowFrame", "wood", w.aim_frame("windowFrame", NodeKey.wall(4, 3, 0, 0), Vector3(2.25, 1.75, 0.075), Vector3.BACK))
	t.check(w.walls.size() < whole and w.pieces.size() == 1, "window: hung")
	var id: int = w.pieces.keys()[0]
	var before := _text(w)
	t.check(w.move_things([NodeKey.piece(id)], [], [], Vector3i(0, 0, 0)) == "" , "window: a move by nothing")
	w.undo()
	t.check(_text(w) == before, "window: undone")
	w.remove_things([NodeKey.piece(id)], [])
	t.check(w.walls.size() == whole, "window: deleting it closes the wall")
	w.undo()
	t.check(w.move_things(w.all_nodes(), [], [], Vector3i(0, 0, 4)) == "" and w.walls.size() < whole, "window: moves along with its wall")


static func _faces(t: TestRun) -> void:
	var w := BuildWorld.new()
	w.place(BuilderOps.room_keys(0, 0, 8, 6, 1, 6, true), "stone")
	t.check(w.face_at(NodeKey.wall(3, 3, 0, 0), Vector3.BACK).size() == 48, "whole wall: one side of a room")
	t.check(w.face_at(NodeKey.cell(3, 0, 3), Vector3.UP).size() == 48, "whole floor")
	w.place(TestRun.block(20, 0, 0, 24, 4, 1), "stone")
	t.check(w.face_at(NodeKey.cell(21, 1, 0), Vector3.BACK).size() == 16, "whole wall: of blocks")
