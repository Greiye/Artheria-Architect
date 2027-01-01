## Writes the town houses as building templates: ordinary blueprint files in assets/templates/, built from
## Architect's own walls, floors, roof pieces and furniture, so each can be changed, broken and collapsed
## piece by piece after it is stamped. They take the place of the closed house models.
## Run: godot --headless --path . -s tools/gen-house-templates.gd
extends SceneTree

const STOREY := 6  ## cells: 3 m from floor to floor


func _initialize() -> void:
	var made := {
		"Town house": func(w: BuildWorld) -> void: _house(w, 2, ["plaster", "plaster"], "wood", "tile"),
		"Tall town house": func(w: BuildWorld) -> void: _house(w, 3, ["stone", "plaster", "plaster"], "wood", "slate"),
		"Blacksmith": _smithy,
		"Watch tower": _tower,
	}
	for name: String in made:
		var w := BuildWorld.new()
		made[name].call(w)
		var b := Blueprint.make(w, w.all_nodes(), name)
		var file := FileAccess.open("res://assets/templates/%s.blueprint.json" % name, FileAccess.WRITE)
		file.store_string(b.to_text())
		file.close()
		print("%s: %d blocks and walls, %d pieces, %d roofs, %d furniture, %d x %d cells" % [name, w.all_nodes().size() - w.pieces.size(),
				w.pieces.size(), b.world.roofs.size(), w.decor.size(), b.size.x, b.size.y])
	quit()


## 8 x 8 m, walls of the given material per storey, a floor per storey, windows front and back,
## a door in front (+z) and a 45 degree roof with gables left and right.
func _house(w: BuildWorld, storeys: int, walls: Array, floor: String, roof: String) -> void:
	for s in storeys:
		var y := s * STOREY
		w.place(Scenes._block_keys(Vector3i(-8, y, -8), Vector3i(8, y + 1, 8)), "stone" if s == 0 else floor)
		w.place(BuilderOps.room_keys(-8, -8, 8, 8, y + 1, STOREY, true), walls[s])
		for z: int in [-8, 8]:
			for x: int in [-6, 4]:
				if s == 0 and z == 8 and x == 4 and storeys > 2:
					continue  # the tall house has its door there
				var hole := BuilderOps.wall_run_keys(x, z, x + 2, z, y + 3, 2, true)
				w.carve(hole)
				w.place(hole, "glass")
				w.place_piece("windowFrame", "wood", Vector3(x / 2.0 + 0.5, y / 2.0 + 2, z / 2.0), 0.0 if z > 0 else PI)
	var door := 5 if storeys > 2 else 0
	w.carve(BuilderOps.wall_run_keys(door - 1, 8, door + 1, 8, 1, 4, true))
	w.place_piece("doorFrame", "wood", Vector3(door / 2.0, 1.5, 4))
	_roof(w, roof)


## A 45 degree roof over everything built so far, with gables: the smooth kind, which blueprints take along.
func _roof(w: BuildWorld, roof: String) -> void:
	var over := w.roof_over(w.all_nodes(), false, 45, roof)
	if over == null or w.place_roof(over) < 0:
		push_error("no roof of %s" % roof)


## One stone room with a wide doorway, a brick chimney at the back, the forge under it and an anvil.
func _smithy(w: BuildWorld) -> void:
	w.place(Scenes._block_keys(Vector3i(-8, 0, -8), Vector3i(8, 1, 8)), "stone")
	w.place(BuilderOps.room_keys(-8, -8, 8, 8, 1, STOREY, true), "stone")
	w.carve(BuilderOps.wall_run_keys(-3, 8, 3, 8, 1, 5, true))
	_roof(w, "slate")
	w.place(Scenes._block_keys(Vector3i(-2, 0, -10), Vector3i(0, 18, -8)), "brick")  # the chimney, outside the back wall
	w.place_decor(BuilderOps.decor_json("smithyForge", Vector3(0.75, 0.5, -3.2), 0))
	w.place_decor(BuilderOps.decor_json("smithyAnvil", Vector3(0.5, 0.5, 0.5), 0))
	w.place_decor(BuilderOps.decor_json("barrel", Vector3(-3, 0.5, 2.5), 0))


## A square stone tower, 6 x 6 m and three storeys, with a walk on top behind battlements.
func _tower(w: BuildWorld) -> void:
	for s in 3:
		var y := s * STOREY
		if s == 0:
			w.place(Scenes._block_keys(Vector3i(-6, 0, -6), Vector3i(6, 1, 6)), "stone")
		else:  # the floor sits inside the walls: stone walls don't stand on a wooden edge
			w.place(Scenes._block_keys(Vector3i(-5, y, -5), Vector3i(5, y + 1, 5)), "wood")
		w.place(Scenes._block_keys(Vector3i(-6, y + (1 if s == 0 else 0), -6), Vector3i(6, y + STOREY, 6)).filter(func(k: int) -> bool:
			var c := NodeKey.cell_of(k)
			return c.x in [-6, 5] or c.z in [-6, 5]), "stone")
		if s > 0:
			for z: int in [-6, 5]:
				w.carve(Scenes._block_keys(Vector3i(-1, y + 3, z), Vector3i(1, y + 5, z + 1)))
	w.carve(Scenes._block_keys(Vector3i(-1, 1, 5), Vector3i(1, 5, 6)))
	var top := 3 * STOREY
	w.place(Scenes._block_keys(Vector3i(-1, 1, -1), Vector3i(1, top, 1)), "stone")  # the post the floors rest on
	w.place(Scenes._block_keys(Vector3i(-5, top, -5), Vector3i(5, top + 1, 5)), "wood")  # stone does not span 6 m
	w.place(Scenes._block_keys(Vector3i(-6, top, -6), Vector3i(6, top + 1, 6)).filter(func(k: int) -> bool:
		var c := NodeKey.cell_of(k)
		return c.x in [-6, 5] or c.z in [-6, 5]), "stone")
	w.place(Scenes._block_keys(Vector3i(-6, top + 1, -6), Vector3i(6, top + 3, 6)).filter(func(k: int) -> bool:
		var c := NodeKey.cell_of(k)
		var edge := c.x in [-6, 5] or c.z in [-6, 5]
		var along := c.z if c.x in [-6, 5] else c.x
		return edge and (c.y == top + 1 or posmod(along + 6, 4) < 2)), "stone")
