## How the user left the panels, and the tools they pinned or used last. Kept in a small
## file of its own, not in the building. A tool is named by its kind and id, as text, so
## the file outlives changes to BuildTools.Kind.
class_name UiPrefs

const RECENT := 12

var pawn_open := false
var dock_open := true
var numbers := false  ## the line with chunks, triangles and rebuild time
var pinned: Array[String] = []
var recent: Array[String] = []  ## the last one first

var _path: String


## No path: nothing is read or kept, for captures.
func _init(path := "user://ui.cfg") -> void:
	_path = path
	var file := ConfigFile.new()
	if path == "" or file.load(path) != OK:
		return
	for name: String in ["pawn_open", "dock_open", "numbers"]:
		var kept: Variant = file.get_value("panels", name, get(name))
		if kept is bool:
			set(name, kept)
	for name: String in ["pinned", "recent"]:
		var kept: Variant = file.get_value("tools", name, [])
		if kept is Array:
			get(name).assign(kept.filter(func(key: Variant) -> bool: return key is String))


func save() -> void:
	if _path == "":
		return
	var file := ConfigFile.new()
	for name: String in ["pawn_open", "dock_open", "numbers"]:
		file.set_value("panels", name, get(name))
	for name: String in ["pinned", "recent"]:
		file.set_value("tools", name, Array(get(name)))
	if file.save(_path) != OK:
		push_warning("Could not keep the panel settings in %s" % _path)


static func key(kind: BuildTools.Kind, id: String) -> String:
	return "%s:%s" % [BuildTools.Kind.find_key(kind), id]


func used(tool: String) -> void:
	recent.erase(tool)
	recent.push_front(tool)
	if recent.size() > RECENT:
		recent.resize(RECENT)
	save()


## Pin it, or take the pin off. True when it is pinned now.
func toggle_pin(tool: String) -> bool:
	var on := not pinned.has(tool)
	if on:
		pinned.append(tool)
	else:
		pinned.erase(tool)
	save()
	return on
