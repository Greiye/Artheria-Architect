## Blueprints on disk, by name. The file name is the name, so renaming a file renames
## the blueprint.
class_name BlueprintFolder

const ENDING := ".blueprint.json"
const TEMPLATES := "res://assets/templates"  ## ready-made buildings, read when first used

var path: String
var items: Dictionary[String, Blueprint] = {}
var _templates: Dictionary[String, Blueprint] = {}  # null until used


func _init(p_path := "user://blueprints") -> void:
	path = p_path
	for file in DirAccess.get_files_at(TEMPLATES):
		if file.ends_with(ENDING):
			_templates[file.trim_suffix(ENDING)] = null
	DirAccess.make_dir_recursive_absolute(path)
	for file in DirAccess.get_files_at(path):
		if not file.ends_with(ENDING):
			continue
		var b := Blueprint.parse(FileAccess.get_file_as_string(path.path_join(file)))
		if b.error != "":
			push_warning("Skipped %s: %s" % [file, b.error])
			continue
		b.name = file.trim_suffix(ENDING)
		items[b.name] = b


func names() -> Array:
	var all := items.keys()
	all.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return all


func templates() -> Array:
	return _templates.keys()


## A saved blueprint, a template or an example machine, or null.
func find(name: String) -> Blueprint:
	if items.has(name):
		return items[name]
	if not _templates.has(name):
		return ExampleMachines.find(name)
	if _templates[name] == null:
		_templates[name] = Blueprint.parse(FileAccess.get_file_as_string(TEMPLATES.path_join(name + ENDING)))
	return _templates[name]


func path_of(name: String) -> String:
	return path.path_join(name + ENDING)


## A name for a file that isn't taken yet, on any file system.
func free_name(wanted: String) -> String:
	var name := RegEx.create_from_string("[<>:\"/\\\\|?*\\x00-\\x1f]").sub(wanted, "", true)
	name = name.left(40).strip_edges().rstrip(". ")
	if name == "":
		name = "Blueprint"
	var taken := (items.keys() + _templates.keys() + ExampleMachines.ABOUT.keys()).map(func(n: String) -> String: return n.to_lower())
	if not name.to_lower() in taken:
		return name
	var n := 2
	while "%s %d" % [name.to_lower(), n] in taken:
		n += 1
	return "%s %d" % [name, n]


## Save it and keep it in the list. Returns "" or what went wrong.
func keep(b: Blueprint) -> String:
	var file := FileAccess.open(path_of(b.name), FileAccess.WRITE)
	if file == null or not file.store_string(b.to_text()):
		return "Could not save the blueprint: %s" % error_string(FileAccess.get_open_error())
	items[b.name] = b
	return ""


func trash(name: String) -> bool:
	if OS.move_to_trash(ProjectSettings.globalize_path(path_of(name))) != OK:
		return false
	items.erase(name)
	return true


func show_in_file_manager() -> void:
	OS.shell_open(ProjectSettings.globalize_path(path))
