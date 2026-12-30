## Writes a built-in scene as a building file for the games:
## godot --headless --path . -s tools/export_scene.gd -- temple /path/to/folder
extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var made := Scenes.make(args[0])
	var path := args[1].path_join(BuildingExport.file_name(made.name))
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(BuildingExport.export_text(made))
	print("%s: %d pieces, %d cells" % [path, made.world.pieces.size(), made.world.cells.size()])
	quit()
