## Paint: a colour of its own for every part, apart from the material.
extends RefCounted

const RED := "#b8322a"
const Tile := Surfaces.Tile


static func run(t: TestRun) -> void:
	_looks(t)
	_world(t)
	_parts(t)
	_props(t)


static func _looks(t: TestRun) -> void:
	var wood := BuilderCatalog.tile_for_material("wood")
	var look := BuilderCatalog.look("wood", RED)
	t.check(look[0] == Color.html(RED) and look[1].x == wood and look[1].y < 0, "paint: red wood is still wood")
	t.check(BuilderCatalog.look("wood", null)[1] == Vector2(wood, BuilderCatalog.TILE_LUM[wood]), "paint: unpainted looks as before")
	t.check(BuilderCatalog.look("wood", Catalog.materials["brick"].color) == BuilderCatalog.look("brick", null),
			"paint: walls painted before in a material's colour still look like it")
	var clash := []
	for name: String in BuilderUi.PAINTS:
		if BuilderCatalog.look("wood", BuilderUi.PAINTS[name])[1].x != wood:
			clash.append(name)
	t.check(clash.is_empty(), "paint: no colour of the tool is a material's %s" % [clash])


static func _world(t: TestRun) -> void:
	var w := BuildWorld.new()
	var cell := NodeKey.cell(0, 0, 0)
	w.place([cell, NodeKey.cell(1, 0, 0)], "stone")
	w.place_piece("beam", "wood", Vector3(4, 0.125, 0), 0.3)
	var beam := NodeKey.piece(w.pieces.keys()[0])
	w.place_decor(BuilderOps.decor_json("table", Vector3(-4, 0, 0), 0))
	w.place_roof(RoofDef.from_json({"id": 1, "x0": 0, "z0": 0, "x1": 4, "z1": 4, "y": 3, "pitch": 45, "color": RoofDef.color_for("thatch")}))
	var clean := JsonText.stringify(w.serialize())
	t.check(not "paint" in JsonText.stringify(w.serialize().pieces), "paint: unpainted pieces save as before")
	w.paint([beam, cell], RED)
	w.set_decor_field(w.decor[0].id, "paint", RED)
	w.paint_roof(0, RED, "paint")
	t.check(w.pieces[NodeKey.piece_id(beam)].paint == RED and w.pieces[NodeKey.piece_id(beam)].mat == "wood", "paint: a piece")
	t.check(w.roof_defs()[0].paint == RED and w.roof_defs()[0].color == RoofDef.color_for("thatch"), "paint: a roof keeps its covering")

	var again := BuildWorld.new()
	var save := w.serialize()
	t.check(again.load_save(JSON.parse_string(JsonText.stringify(save))) == ""
			and JsonText.stringify(again.serialize()) == JsonText.stringify(save), "paint: a save keeps it")
	t.check(again.pieces.values()[0].paint == RED and again.decor[0].paint == RED and again.roof_defs()[0].paint == RED,
			"paint: on everything")

	w.replace_material([beam, cell], "brick")
	var p: BuildWorld.PieceNode = w.pieces[NodeKey.piece_id(beam)]
	t.check(p.mat == "brick" and p.paint == RED and w.cells[cell].paint == RED, "paint: outlasts a new material")
	t.check(p.moved(Vector3.ONE).paint == RED, "paint: moves along")
	var bp := Blueprint.parse(Blueprint.make(w, [beam], "Beam").to_text())
	t.check(bp.turn(1).world.pieces.values()[0].paint == RED, "paint: a turned blueprint keeps it")
	for i in 4:
		w.undo()
	t.check(JsonText.stringify(w.serialize()) == clean, "paint: undone")


## The colours of a mesh by tile.
static func _colors(mesh: Mesh) -> Dictionary:
	var out := {}
	for c: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		out[roundi(c.a * 255) / 2] = Color(c, 1)
	return out


static func _parts(t: TestRun) -> void:
	var red := Color.html(RED)
	var cog := RotationView.mesh_of("cog")
	var painted := _colors(Surfaces.repaint(cog, red, Surfaces.unpainted([cog])))
	t.check(painted.keys() == _colors(cog).keys(), "paint: a cog keeps its tiles")
	t.check(painted[Tile.WOOD].r > painted[Tile.WOOD].b * 2 and painted.get(Tile.METAL) == _colors(cog).get(Tile.METAL),
			"paint: its wood turns red, its metal doesn't")
	t.check(Surfaces.repaint(cog, red, []) == Surfaces.repaint(cog, red, []), "paint: equal parts share a mesh")
	var iron := Surfaces.block(Vector3.ONE, MachineWorks.STEEL, Tile.METAL)
	t.check(Surfaces.unpainted([iron]).find(Tile.METAL) < 0 and _colors(Surfaces.repaint(iron, red, []))[Tile.METAL].r > 0.4, "paint: a part all of metal takes it")
	t.check(Surfaces.paint_of({"paint": "nonsense"}).a == 0 and Surfaces.paint_of({"paint": 3}).a == 0, "paint: a broken colour is none")

	# Every part that is built from blocks shows its paint.
	var bare := []
	for type: String in MachineCatalog.parts:
		var looks := []
		for css: Variant in [null, RED]:
			var d := MachineCatalog.part_json(type, Vector3.ZERO, 0)
			d.id = 1
			if css != null:
				d.paint = css
			looks.append(_look_of(d))
		if looks[0] == looks[1]:
			bare.append(type)
	bare.sort()
	t.check(bare == ["logic_hidden_plate"], "paint: every machine part shows it %s" % [bare])


## All colours a part is drawn in.
static func _look_of(d: Dictionary) -> Array:
	var root := Node3D.new()
	var site := MachineSite.new()
	site.decor = [d]
	var works := MachineWorks.new()
	root.add_child(works)
	works.set_up(site)
	var colors := {}
	for color: Color in works.wire_view._idle.values():  # wires take it as instance colours
		colors[color.to_html()] = true
	for lamp: Node in works._lamps.values():
		lamp.free()
	for node: Node in root.find_children("*", "", true, false):
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null
		if mesh != null and mesh.get_surface_count() > 0:
			var list: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for c: Color in list if list != null else PackedColorArray():
				colors[c.to_html()] = true
	root.free()
	return colors.keys()


static func _props(t: TestRun) -> void:
	var bare := []
	for id in BuilderCatalog.decor:
		if BuilderCatalog.decor[id].model == "":
			continue
		var plain := PropRenderer.parts_of(id)
		var red := PropRenderer.parts_of(id + RED)
		var changed := plain.size() != red.size()
		for i in plain.size():
			changed = changed or red[i].material != plain[i].material or _colors(red[i].mesh) != _colors(plain[i].mesh)
		if not changed:
			bare.append(id)
	t.check(bare.is_empty(), "paint: every model shows it %s" % [bare])
