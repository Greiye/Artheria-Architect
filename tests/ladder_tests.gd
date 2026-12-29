## Ladder and stair-step shapes, and where a body can hold on.
class_name LadderTests


static func run(t: TestRun) -> void:
	var pitch := -PI / 4
	var steps := Ladders.stair_steps(Vector3(2, 0.2, sqrt(8.0)), pitch)
	t.check(steps.size() == 8, "stairs: 2 m of rise is eight steps")
	var ok := true
	for i in steps.size():
		var v := steps[i][2] # top front corner; undo the pitch
		var y := cos(pitch) * v.y - sin(pitch) * v.z - 0.1 * sqrt(2.0)
		var z := sin(pitch) * v.y + cos(pitch) * v.z
		ok = ok and absf(y - (z + 0.125)) < 1e-4
	t.check(ok, "stairs: the walking line runs through the middle of every step")

	var size := Vector3(0.5, 2, 0.1)
	var runs := Ladders.join([[Vector3(0, 3, 0), 0.0, size], [Vector3(0, 1, 0), 0.0, size],
		[Vector3(3, 1, 0), 0.0, size]])
	t.check(runs.size() == 2 and runs[0].hi - runs[0].lo == 4.0, "ladders: two stacked make one 4 m ladder")
	t.check(Ladders.held(runs, Vector3(0.1, 2, 0.4)) == runs[0] and Ladders.held(runs, Vector3(0.1, 2, -0.4)) == runs[0],
		"ladders: held from either side")
	t.check(Ladders.held(runs, Vector3(0.1, 2, 0.8)) == null and Ladders.held(runs, Vector3(0, 4.5, 0.4)) == null,
		"ladders: not from afar, nor above the top")
	var inside := true
	for b in Ladders.ladder_boxes(size):
		inside = inside and AABB(-size / 2, size).grow(1e-4).encloses(b)
	t.check(inside, "ladders: rails and rungs stay inside the piece's box")
