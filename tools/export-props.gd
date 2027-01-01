## Writes what Artheria: Delver needs to know of every furnishing: model, footprint, real size, what is solid,
## and the post or bracket it gets on another surface. Delver's tools/building_props.py runs this:
## godot --headless --path . -s tools/export-props.gd -- out.json
extends SceneTree


func _initialize() -> void:
	var out := {}
	for id: String in BuilderCatalog.decor:
		var def := BuilderCatalog.decor[id]
		if def.model == "":
			continue
		var row := {"model": def.model, "foot": [def.fp_w, def.fp_d], "height": def.h, "box": _row(DecorShape.extent(def))}
		if def.scale != 1.0:
			row["scale"] = def.scale
		if def.flat or def.rule == "surface":
			row["solids"] = []
		elif not def.solids.is_empty():
			row["solids"] = def.solids.map(_row)
		var holders := {}
		for face: String in BuilderCatalog.HOLDERS.get(id, {}):
			var h: Dictionary = BuilderCatalog.HOLDERS[id][face]
			holders[face] = {"color": h.color, "boxes": h.boxes.map(_row)}
		if not holders.is_empty():
			row["holders"] = holders
		out[id] = row
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(out))
	print(out.size(), " furnishings")
	quit()


## [x, y, z, width, height, depth], in metres
func _row(box: AABB) -> Array:
	return [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z].map(
			func(v: float) -> float: return snappedf(v, 0.001))
