## Building files: "iron-sparrow-building" v1 around a build-world v3 save, the one
## file both Artheria: Delver and Iron Sparrow read. Delver takes markers, props and
## fittings from it; Iron Sparrow also name, front, districts, weight and vines.
## Fields this version doesn't know (power, fittings, decorDefs, ...) are kept, so a
## loaded file exports whole.
class_name BuildingExport

const FORMAT := "iron-sparrow-building"
const VERSION := 1
const DISTRICTS: Array[String] = ["downtown", "market", "industrial", "residential", "ruined"]
const FRONTS: Array[String] = ["-z", "+z", "-x", "+x"]
const SIDE_FRONT := {"n": "-z", "s": "+z", "w": "-x", "e": "+x"}
const FIELDS: Array[String] = ["format", "version", "name", "front", "weight", "vines", "districts", "world", "rooms",
	"hazards", "machines"]


class BuildingFile:
	## Why the file could not be read; "" when it could.
	var error := ""
	var name := "building"
	var front := "-z"
	var weight := 1.0
	## A number or null.
	var vines: Variant = null
	var districts: Array = []
	var world := BuildWorld.new()
	var extra_fields := {}


static func _failed(why: String) -> BuildingFile:
	var file := BuildingFile.new()
	file.error = why
	return file


## Read a building file or a bare save. Check error on the result.
static func parse(text: String) -> BuildingFile:
	var root: Variant = JsonText.parse(text)
	if not root is Dictionary:
		return _failed("Not a building file")
	var file := BuildingFile.new()
	var save: Variant = root
	if JsonText.text(root.get("format")) == FORMAT:
		file.name = JsonText.text(root.get("name"), "building")
		file.front = JsonText.text(root.get("front"), "-z")
		file.weight = JsonText.num(root.get("weight"), 1)
		file.vines = root.vines if JsonText.is_num(root.get("vines")) else null
		file.districts = JsonText.list(root.get("districts"))
		save = root.get("world")
		if not save is Dictionary:
			return _failed("Building file has no world")
		for key: String in root:
			if not key in FIELDS:
				file.extra_fields[key] = root[key]
	if JsonText.text(save.get("format")) != "build-world":
		return _failed("Not a building file or a build-world save")
	if JsonText.num(save.get("version")) > 3:
		return _failed("build-world version %d is newer than this reader (3)" % save.version)
	file.error = file.world.load_save(save)
	# Smooth roofs may sit only in the wrapper; from here on the world owns them.
	if file.extra_fields.get("roofs") is Array:
		if file.world.roofs.is_empty():
			file.world.roofs = file.extra_fields.roofs
		file.extra_fields.erase("roofs")
	file.world.drop_baked_roofs()
	return file


## Door side from the entrance marker, or "".
static func guess_front(world: BuildWorld) -> String:
	for m: Variant in world.markers:
		if m is Dictionary and JsonText.text(m.get("kind")) == "entrance" and SIDE_FRONT.has(m.get("side")):
			return SIDE_FRONT[m.side]
	return ""


## Why this can't be exported, or "" when it can.
static func problem(file: BuildingFile) -> String:
	if file.world.mats.is_empty():
		return "Nothing to export: no blocks, walls or pieces"
	if file.name.strip_edges() == "":
		return "Give the building a name"
	if file.front != "" and not file.front in FRONTS:
		return "Front must be one of %s" % " ".join(FRONTS)
	if not (file.weight > 0 and file.weight <= 100):
		return "Weight must be above 0 and at most 100"
	if file.vines != null and not (file.vines >= 0 and file.vines <= 2):
		return "Vines must be from 0 to 2"
	for d: Variant in file.districts:
		if not d in DISTRICTS:
			return "Unknown district \"%s\"" % d
	return ""


## The file for both games; Delver ignores districts, weight and vines. Ask problem
## first.
static func to_json(file: BuildingFile) -> Dictionary:
	var world := file.world
	var o := {"format": FORMAT, "version": VERSION, "name": file.name.strip_edges()}
	if not file.districts.is_empty():
		var once := {}
		for d: Variant in file.districts:
			once[d] = true
		o["districts"] = once.keys()
	var front := file.front if file.front != "" else guess_front(world)
	o["front"] = front if front != "" else "-z"
	o["weight"] = file.weight
	if file.vines != null:
		o["vines"] = file.vines
	var save := world.serialize()
	save.erase("terrain")  # the games stand buildings on their own ground
	save.erase("reactions")  # without the path they would close again; the doorways stay
	_bake_roofs(world, save.cells)
	o["world"] = save
	if not world.roofs.is_empty():
		o["roofs"] = world.roofs.duplicate(true)
	var hazards := world.liquids.hazards()
	if not hazards.is_empty():
		o["hazards"] = hazards  # what hurts, and where
	var rooms := Rooms.new(world)
	rooms.find()
	if not rooms.list.is_empty():
		var settings := RoomSettings.new(world)
		settings.resolve(rooms.list)
		var hidden := HiddenRooms.new()
		hidden.update(rooms.list, settings, world.decor, world.structures)
		o["rooms"] = rooms.to_json()
		hidden.add_to_export(o.rooms, rooms.list, settings)
	var machines := MachineTable.bake(world)
	if not machines.is_empty():
		o["machines"] = machines
	o.merge(file.extra_fields, true)
	return o


## Neither game draws smooth roofs yet, so an export also carries each one as a shell
## of thatch blocks painted in the roof colour. Those cells have the shape "roof":
## both readers ignore it, parse drops them again, and a reader that learns smooth
## roofs can skip them.
static func _bake_roofs(world: BuildWorld, rows: Array) -> void:
	var thatch := Catalog.MATERIAL_ORDER.find("thatch")
	var used := {}
	for roof in world.roof_defs():
		for c in roof.shell_cells():
			var k := NodeKey.cell(c.x, c.y, c.z)
			if not world.cells.has(k) and not used.has(k):
				used[k] = true
				rows.append([c.x, c.y, c.z, thatch, roof.paint if roof.paint != "" else roof.color, BuildWorld.BAKED_ROOF_SHAPE])


static func export_text(file: BuildingFile) -> String:
	return JsonText.stringify(to_json(file))


## "Burgh tenement" to "burgh-tenement.building.json".
static func file_name(name: String) -> String:
	var not_word := RegEx.create_from_string("[^a-z0-9]+")
	var slug := not_word.sub(name.to_lower(), "-", true).lstrip("-").rstrip("-")
	return (slug if slug != "" else "building") + ".building.json"
