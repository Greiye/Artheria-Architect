## Machines in exported files: a game that reads one must see what the editor shows.
extends RefCounted

const SCENES := ["gatehouse", "mill", "traps", "works", "vault", "arcane", "castle", "workshop", "bakery", "hideout"]
const BODY := 7
const NOISES := {
	"gatehouse": ["click", "lever", "gate", "door", "door_shut"], "traps": ["click", "lever", "chest", "warn", "spikes", "darts", "flame", "lid"],
	"works": ["saw:", "blade", "crush", "boulder:"], "vault": ["shock:"], "arcane": ["click"], "mill": [], "castle": [], "workshop": [], "bakery": [], "hideout": [],
}


## Every kind of noise the machines of the last _run made, those that run on with a colon and how often they started and ended.
static var _noise := {}


## What a run comes to: every signal, door, head and mover, and the harm done.
static func _run(site: MachineSite, steps: int, path: Callable) -> Array:
	var works := MachineWorks.new()
	works.set_up(site)
	var harm := {}
	works.harmed.connect(func(id: int, body: int, _kind: String, amount: float, _first: bool) -> void:
		harm[id] = harm.get(id, 0.0) + amount if body == BODY else NAN)
	_noise = {}
	works.heard.connect(func(_id: int, what: String, at: Vector3) -> void:
		_noise[what if at.is_finite() else "nowhere"] = _noise.get(what, 0) + 1)
	works.droned.connect(func(id: int, what: String, from: Node3D) -> void:
		var key := "%d:" % id
		if what != "":
			_noise[what + ":"] = true
		_noise[key] = _noise.get(key, 0) + (1 if what != "" else -1) if from != null else NAN)
	var out := []
	for i in steps:
		if i == 30:
			for row: Array in works.listing():
				if row[4]:
					works.use(row[0])
		works.step(1 / 30.0, [BODY], [path.call(i)])
	for d: Variant in works.site.decor:
		if MachineCatalog.def_of(d) == null:
			continue
		var id := PartShape.id_of(d)
		out.append([works.sim.signal_of(id), snappedf(works.sim.openness(id), 0.001), works.power.live(id)])
	for t in works.mech.traps:
		out.append([t.id, snappedf(t.pos, 0.01), t.strikes])
	for job in works.workshop.jobs:
		out.append([job.id, job.done, snappedf(job.part, 0.01)])
	for m in works.movers.movers:
		out.append([m.id, snappedf(m.pos, 0.01)])
	for id: int in harm:
		out.append([id, snappedf(harm[id], 0.01)])
	works.free()
	out.append(harm.size())
	return out


static func run(t: RefCounted) -> void:
	for name: String in SCENES:
		var file := Scenes.make(name)
		var text := BuildingExport.export_text(file)
		var site := BakedSite.read(JsonText.parse(text).get("machines"))
		t.check(site != null, "%s: exports its machines" % name)
		if site == null:
			continue
		t.check(str(Traps.hazards(site)) == str(Traps.hazards(file.world)), "%s: the same danger zones" % name)
		# Back and forth over the floor with the plates.
		var box := AABB()
		for d: Variant in site.decor:
			box = box.merge(PartShape.saved_bounds(d)) if box.has_surface() else PartShape.saved_bounds(d)
		var plates: Array = site.decor.filter(func(d: Dictionary) -> bool: return d.type in ["logic_plate", "logic_glyph", "logic_hidden_plate"])
		var floor_y: float = PartShape.pos_of(plates[0]).y if not plates.is_empty() else 0.0
		var path := func(i: int) -> Vector3:
			return Vector3(lerpf(box.position.x, box.end.x, fmod(i / 90.0, 1)), floor_y, lerpf(box.position.z, box.end.z, fmod(i / 1200.0, 1)))
		if name == "vault":
			path = func(_i: int) -> Vector3: return Vector3(50, 0, 50)
		var baked := _run(site, 1200, path)
		t.check(NOISES[name].all(func(what: String) -> bool: return _noise.has(what)), "%s: is heard: %s" % [name, ", ".join(_noise.keys())])
		t.check(_noise.keys().all(func(what: String) -> bool: return not what.ends_with(":") or _noise[what] in [true, 0, 1]), "%s: noises that run on start and end in turn" % name)
		var live := _run(file.world, 1200, path)
		t.check(baked == live, "%s: runs as in the editor" % name)
		if name in ["traps", "works"]:
			t.check(baked[-1] >= 2, "%s: hurts who walks through (%d traps)" % [name, baked[-1]])
		var again := BuildingExport.parse(text)
		t.check(BuildingExport.export_text(again) == text, "%s: loads and exports the same" % name)

	var works := MachineWorks.new()
	t.check(works.load_table(JSON.stringify(BuildingExport.to_json(Scenes.make("traps")).machines)) and not works.marks
			and works.listing().size() == works.site.decor.size() and works.listing().any(func(row: Array) -> bool: return row[4]),
			"a game can load the table as text")
	var fell := []
	works.dropped.connect(func(id: int, body: int) -> void: fell.append([id, body]))
	var at := {}
	for row: Array in works.listing():
		at.get_or_add(row[1], []).append(row)
	var over: Vector3 = at["trap_trapdoor"][0][3] + Vector3(0, 0.05, 0)
	for i in 60:
		works.step(1 / 30.0, [3, BODY], [at["logic_hidden_plate"][2][3], over])
	t.check(fell == [[at["trap_trapdoor"][0][0], BODY]], "trapdoor: says once who stood on it %s" % str(fell))
	works.free()

	var plain := BuildingExport.to_json(Scenes.make("seed"))
	t.check(not plain.has("machines"), "a building without machines has no table")
	t.check(BakedSite.read(null) == null and BakedSite.read({"version": 99, "parts": [], "links": []}) == null,
			"no table, or one from a later version, is no site")
	var odd := BakedSite.read(JsonText.parse(JSON.stringify({"version": 1, "links": [[1, 2], [1], "x", [1, 9]], "parts": [
		MachineCatalog.part_json("logic_lever", Vector3.ZERO, 0).merged({"id": 1}), 3, {"type": "logic_or", "id": 2},
		{"type": "mech_from_the_future", "id": 3}]})))
	t.check(odd != null and odd.decor.size() == 1 and odd.links.is_empty(), "damaged parts and links are left out")

	# machines/ is copied into games as it is, so it may use nothing from outside.
	var theirs := RegEx.create_from_string("(?m)^class_name (\\w+)")
	var outside := []
	for folder: String in ["res://core", "res://demo"]:
		for f in DirAccess.get_files_at(folder):
			if f.ends_with(".gd"):
				var m := theirs.search(FileAccess.get_file_as_string(folder.path_join(f)))
				if m != null:
					outside.append(m.get_string(1))
	var used := RegEx.create_from_string("(?m)^[^#\\n]*\\b(%s)\\b" % "|".join(outside))
	var bad := []
	for f in DirAccess.get_files_at("res://machines"):
		if f.ends_with(".gd") and used.search(FileAccess.get_file_as_string("res://machines".path_join(f))) != null:
			bad.append(f)
	t.check(outside.size() > 20 and bad.is_empty(), "machines/ stands on its own %s" % str(bad))
