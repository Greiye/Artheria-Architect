## Compound stonework, and the temple built from it.
extends RefCounted


static func run(t: TestRun) -> void:
	var ids := Catalog.pieces.keys().filter(func(id: String) -> bool: return Catalog.pieces[id].tags.has("ruin"))
	t.check(ids.size() == 11, "ruins: eleven pieces")
	for id: String in ids:
		var def := Catalog.pieces[id]
		var room := AABB(-def.size / 2, def.size).grow(0.12)
		var drawn := AABB(def.parts[0][0], Vector3.ZERO)
		for part: Array in def.parts:
			var at := Transform3D(Basis(Vector3.BACK, RuinPieces.turn_of(part)), part[0])
			drawn = drawn.merge(at * AABB(-part[1] / 2, part[1]))
		t.check(room.encloses(drawn), "ruins: %s is drawn inside its own box (%s)" % [id, drawn])
		t.check(absf(drawn.position.y + def.size.y / 2) < 0.12, "ruins: %s stands on its foot" % id)

	var ramp: PieceShape.Part = PieceShape.parts("ruinSteps")[0]
	var low := PieceShape.column(Transform3D.IDENTITY, ramp, 0, -1.25).y
	var high := PieceShape.column(Transform3D.IDENTITY, ramp, 0, 1.25).y
	t.check(absf(low + 0.45) < 0.02 and absf(high - 0.55) < 0.02, "ruins: steps are solid as a ramp (%.2f, %.2f)" % [low, high])
	var way := PieceShape.column(Transform3D.IDENTITY, PieceShape.parts("ruinDoor")[1], 0, 0)
	t.check(way == PieceShape.MISS, "ruins: the door leaves the way through open")

	var w := BuildWorld.new()
	w.place_piece("ruinSteps", "stone", Vector3(0, 0.6, 0))
	w.place_piece("ruinPaving", "stone", Vector3(0, 0.35, 2.5))
	var nav := NavGrid.of(w, [Vector3(0, 0, -3), Vector3(0, 1.2, 2.5)])
	var ways := nav.ways_from(nav.nearest(Vector3(0, 0, -3), 0.4))
	t.check(ways.reaches(nav.nearest(Vector3(0, 1.2, 2.5), 0.4)), "ruins: guards walk up the steps")

	var temple := Scenes.make("temple")
	t.check(temple.world.pieces.size() == 160 and temple.world.cells.size() == 3508,
		"ruins: every stone of the temple holds (%d, %d)" % [temple.world.pieces.size(), temple.world.cells.size()])
	var text := BuildingExport.export_text(temple)
	var row: Array = JsonText.parse(text).world.pieces[0]
	t.check(row[9].parts.size() == Catalog.pieces[row[1]].parts.size() and row[9].solids.size() == 1,
		"ruins: a saved piece says how it is drawn and where it is solid")
	t.check(BuildingExport.export_text(BuildingExport.parse(text)) == text, "ruins: the temple comes back from its file unchanged")
