## What an exported building asks of the games, in points against a cap. Unlike
## BuilderOps.cost this is about speed: 1 point is one box to draw and bump into.
##
## Blocks and walls that touch and look the same reach the games as one box, so a big
## plain wall costs as little as a small one, and every colour is a mesh of its own.
## Liquids, weathering and terrain are free: no game draws them from the file.
##
## The weights come from timing Godot: a mesh with its own material takes about ten
## times as long as a box inside a bigger mesh, one that shares its material about three.
class_name Budget
extends RefCounted

const CAP := 1000
const NEAR := 0.8  ## share of the cap from which the meter warns

const COLOUR := 10  ## a mesh with its own material
const MESH := 3  ## a mesh that shares its material
const TRIANGLES := 100  ## of a model, per point
const UNKNOWN := 5  ## decor of other versions

## Meshes per machine part, as MachineWorks builds them. The others are close to
## MESHES, or to one when they turn: those are drawn together.
const MESHES := 4
const MESHES_OF := {
	"mech_door": 7, "mech_portcullis": 12, "logic_chest": 6, "elec_battery": 6, "trap_shock": 8, "trap_turret": 6,
	"mech_clutch": 3, "mech_gearshift": 3, "mech_blade": 4, "mech_crusher": 4, "mech_ram": 6, "mech_boulder": 3,
	"mech_bridge": 13, "mech_lift": 7, "mech_worker": 4, "mech_walker": 3, "mech_crane": 7, "mech_crate": 1, "flow_pipe": 1,
	"mech_sawmill": 3, "mech_press": 4, "mech_mixer": 5, "mech_speed_gauge": 3, "mech_load_gauge": 3, "steam_boiler": 3, "steam_firebox": 2, "mech_engine": 3, "mech_bearing": 3, "mech_piston": 3, "mech_hanging_weight": 5,
	"mech_treadle": 2, "mech_weight": 4, "mech_bell": 2, "mech_hourglass": 6, "mech_water_clock": 3, "mech_ratchet": 3, "mech_counterweight": 2,
	"mech_cam": 4, "mech_rod": 4, "mech_escapement": 4, "mech_governor": 3, "mech_sluice": 4,
}

## What the points went to, by name, for the UI.
var parts: Dictionary[String, int] = {}
var total := 0

var _world: BuildWorld
var _roof_version := -1
var _roof_boxes := 0
var _roof_tints := {}
var _boxes: Dictionary[int, int] = {}  # per chunk
var _tints: Dictionary[int, Dictionary] = {}  # per chunk
var _paints: Dictionary[String, int] = {}  # css: its tint, above the materials


## Count again what changed. Call before the renderer clears world.dirty_chunks.
func sync(world: BuildWorld) -> void:
	var stale: Array = world.dirty_chunks.keys()
	if world != _world:
		_world = world
		_boxes.clear()
		_tints.clear()
		_paints.clear()
		_roof_version = -1
		stale = world.chunks.keys()
	for chunk: int in stale:
		_count_chunk(chunk)
	if world.roof_version != _roof_version:
		_roof_version = world.roof_version
		_count_roofs()

	var blocks := 0
	for chunk in _boxes:
		blocks += _boxes[chunk]
	var tints := _roof_tints.duplicate()
	for chunk in _tints:
		tints.merge(_tints[chunk])
	var pieces := 0
	for p: BuildWorld.PieceNode in world.pieces.values():
		pieces += of_piece(p.def_id)
	var furniture := 0
	var machines := 0
	for d: Variant in world.decor:
		var type := PartShape.type_of(d)
		if MachineCatalog.parts.has(type):
			machines += of_decor(type)
		else:
			furniture += of_decor(type)
	for s: Structure in world.structures:  # the games get these as boxes that move together
		machines += MESH * s.solid(world.thin).boxes.size()
	parts = {"Blocks and walls": blocks, "Colours": tints.size() * COLOUR, "Pieces": pieces, "Smooth roofs": _roof_boxes,
			"Furniture": furniture, "Machines": machines}
	total = 0
	for name in parts:
		total += parts[name]


func is_over() -> bool:
	return total > CAP


func is_near() -> bool:
	return total >= CAP * NEAR


static func of_piece(def_id: String) -> int:
	# These are built from several boxes.
	return 3 if Catalog.pieces[def_id].shape in ["door", "doorOpen", "window", "ladder", "grate", "buttress", "chimney", "dormer"] \
			or Catalog.pieces[def_id].kind == "stairs" else 1


## Furniture or a machine part.
static func of_decor(type: String) -> int:
	var part: MachineCatalog.MachineDef = MachineCatalog.parts.get(type)
	if type in [Wires.TYPE, Wires.RUNE]:
		return 1  # all wires are drawn together
	if part != null:
		return MESH * MESHES_OF.get(type, 1 if part.kind == MachineCatalog.Kind.ROTATING else MESHES)
	var def: BuilderCatalog.DecorDef = BuilderCatalog.decor.get(type)
	if def == null or not PropModels.ALL.has(def.model):
		return UNKNOWN
	return MESH + ceili(PropModels.ALL[def.model][2] / float(TRIANGLES))


func _tint(paint: Variant, mat: int) -> int:
	if not paint is String:
		return mat
	if not _paints.has(paint):
		_paints[paint] = Catalog.MATERIAL_ORDER.size() + _paints.size()
	return _paints[paint]


func _count_chunk(chunk: int) -> void:
	_boxes.erase(chunk)
	_tints.erase(chunk)
	if not _world.chunks.has(chunk):
		return
	var tints := {}
	var layers := PackedInt64Array()
	var runs := PackedInt64Array()
	for k: int in _world.chunks[chunk]:
		var tint := _world.mats[k]
		if k < 0:
			tint = _tint(_world.walls[k].paint0, tint)
			var b := (-k - 1) >> 1
			var x := b >> 20
			var z := b >> 9 & 2047
			# Odd keys run along x: u = x, v = y, on line z.
			runs.append((tint << 13 | (z if k & 1 else 4096 | x)) << 24 | (b & 511) << 12 | (x if k & 1 else z))
		elif k < NodeKey.PIECE:
			tint = _tint(_world.cells[k].paint, tint)
			layers.append(_square(tint, k))
		tints[tint] = true
	_boxes[chunk] = GridMerge.rects(runs).size() / 3 + _stacked(layers)
	_tints[chunk] = tints


## Exports carry smooth roofs as shells of blocks.
func _count_roofs() -> void:
	_roof_boxes = 0
	_roof_tints.clear()
	for roof in _world.roof_defs():
		var tint := _tint(roof.color, 0)
		var layers := PackedInt64Array()
		for c in roof.shell_cells():
			layers.append(_square(tint, NodeKey.cell(c.x, c.y, c.z)))
		_roof_boxes += _stacked(layers)
		_roof_tints[tint] = true


static func _square(tint: int, cell: int) -> int:
	return tint << 36 | (cell & 511) << 24 | (cell >> 9 & 2047) << 12 | cell >> 20


## Boxes that these cells join into: rectangles per level, then equal ones on top of
## each other.
static func _stacked(layers: PackedInt64Array) -> int:
	var r := GridMerge.rects(layers)
	var sizes: Dictionary[int, int] = {}
	var boxes := 0
	for i in range(0, r.size(), 3):
		var size := r[i + 1] << 12 | r[i + 2]
		if sizes.get(r[i] - GridMerge.GROUP, -1) != size:
			boxes += 1
		sizes[r[i]] = size
	return boxes
