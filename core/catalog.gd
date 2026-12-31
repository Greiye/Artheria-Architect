## Materials and pieces, from the web version's catalog. No scene types in core/.
class_name Catalog

const CELL := 0.5  ## metres per cell
const DEFAULT_THIN := 0.15  ## edge-wall thickness, metres
const T := 0.2  ## piece board thickness
const SHARED_MATERIALS := 8  ## the first of MATERIAL_ORDER, which the web version and the games have too
const GLASS_COLOR := "#bfe3e8"

## Saves write "mats" in this order.
const MATERIAL_ORDER: Array[String] = [
	"wood", "core", "stone", "brick", "plaster", "thatch", "marble", "iron",
	"slate", "tile", "copper", "glass"]


class MaterialDef:
	var name: String
	var max_support: float
	var min_support: float
	## Share of max_support lost per cell going up, and going sideways.
	var v_loss: float
	var h_loss: float
	var hp: int
	var price: int
	var color: String
	var look: String


class PieceDef:
	var name: String
	var kind: String
	var cost: float
	var size: Vector3
	var pitch := 0.0
	var passable := false
	var tags: Array = []
	var grip_radius := 0.0
	var shape := "box"
	## Shape "compound": the boxes it is drawn from and the ones it is solid with, as
	## [centre, size, turn] in its own space. Turn is an angle about x (solids) or z
	## (parts). A fourth value true marks a part in shadow: the depth of a doorway or
	## window. Saves carry both lists, so a reader needs no table of its own.
	var parts: Array = []
	var solids: Array = []


static var materials: Dictionary[String, MaterialDef] = _materials()
static var pieces: Dictionary[String, PieceDef] = _pieces()


static func _mat(name: String, max_support: float, min_support: float, v_loss: float, h_loss: float,
		hp: int, price: int, color: String, look: String) -> MaterialDef:
	var m := MaterialDef.new()
	m.name = name
	m.max_support = max_support
	m.min_support = min_support
	m.v_loss = v_loss
	m.h_loss = h_loss
	m.hp = hp
	m.price = price
	m.color = color
	m.look = look
	return m


static func _materials() -> Dictionary[String, MaterialDef]:
	return {
		"wood": _mat("Wood", 100, 10, 0.03125, 0.05, 100, 4, "#a87a46", "planks"),
		"core": _mat("Core wood", 140, 10, 0.025, 0.04, 180, 7, "#6f4a2c", "planks"),
		"stone": _mat("Stone", 1000, 100, 0.03125, 0.25, 300, 6, "#9a9c95", "blocks"),
		"brick": _mat("Clay brick", 600, 60, 0.03, 0.2, 220, 5, "#a85a3f", "brick"),
		"plaster": _mat("Plaster", 300, 30, 0.04, 0.2, 120, 3, "#e4dccb", "plain"),
		"thatch": _mat("Thatch", 60, 6, 0.05, 0.07, 60, 2, "#c9a75a", "straw"),
		"marble": _mat("Marble", 1200, 120, 0.03, 0.3, 400, 12, "#e8eaec", "marble"),
		"iron": _mat("Iron", 1500, 20, 0.0175, 0.0175, 500, 15, "#5d636b", "metal"),
		# Roofing stone and fired clay: between stone and brick. Copper reaches 8 m out from a stone wall, glass
		# stands 8 m tall and carries next to nothing sideways.
		"slate": _mat("Slate", 800, 80, 0.03125, 0.2, 260, 7, "#4f5b66", "slate"),
		"tile": _mat("Clay tile", 500, 50, 0.03, 0.2, 180, 5, "#b9603f", "tile"),
		"copper": _mat("Copper", 1300, 40, 0.02, 0.04, 450, 18, "#a9683a", "copper"),
		"glass": _mat("Glass", 200, 40, 0.05, 0.25, 20, 10, GLASS_COLOR, "glass"),
	}


static func _p(name: String, kind: String, cost: float, sx: float, sy: float, sz: float,
		more := {}) -> PieceDef:
	var p := PieceDef.new()
	p.name = name
	p.kind = kind
	p.cost = cost
	p.size = Vector3(sx, sy, sz)
	for key: String in more:
		p.set(key, more[key])
	return p


static func _slope(name: String, kind: String, run: float, rise: float, cost: float) -> PieceDef:
	return _p(name, kind, cost, 2, T, sqrt(run * run + rise * rise), {pitch = -atan2(rise, run)})


## Triangular prism: x = span across the roof, y = rise, z = thickness. Yaw 90
## puts the span across a ridge along x.
static func _gable(name: String, span: float, degrees: float, thick: float) -> PieceDef:
	return _p(name, "gable", 2, span, span / 2 * tan(deg_to_rad(degrees)), thick,
			{tags = ["gable"], shape = "gable"})


## Piece ids that were renamed load as their successor.
static func resolve_piece_id(def_id: String) -> String:
	return "roof30" if def_id == "roof26" else def_id


static func _pieces() -> Dictionary[String, PieceDef]:
	var t30 := tan(PI / 6)
	var all: Dictionary[String, PieceDef] = {
		"floor": _p("Floor 2x2", "floor", 2, 2, T, 2),
		"floorS": _p("Floor 1x1", "floor", 1, 1, T, 1),
		"wall": _p("Wall 2x2", "wall", 2, 2, 2, T),
		"halfWall": _p("Half wall", "wall", 1, 2, 1, T),
		"beam": _p("Beam 2m", "beam", 1, 2, T, T),
		"pole": _p("Pole 2m", "pole", 1, T, 2, T),
		"poleS": _p("Pole 1m", "pole", 1, T, 1, T),
		# 2 m run at exactly 30 degrees, on the 15-degree grid.
		"roof30": _p("Roof 30", "roof", 2, 2, T, 2 / cos(PI / 6), {pitch = -PI / 6}),
		"roof45": _slope("Roof 45", "roof", 2, 2, 2),
		# Rises of 2, 1 and 0.5 m, to add up to any floor height.
		"stairs": _slope("Stairs", "stairs", 2, 2, 2),
		"stairs1": _slope("Stairs 1m", "stairs", 1, 1, 1),
		"stairsHalf": _slope("Stairs 0.5m", "stairs", 0.5, 0.5, 0.5),
		"ladder": _p("Ladder 2m", "ladder", 1, 0.5, 2, 0.1, {shape = "ladder", tags = ["climbable"]}),
		"ladder3": _p("Ladder 3m", "ladder", 1.5, 0.5, 3, 0.1, {shape = "ladder", tags = ["climbable"]}),
		"balanceBeam": _p("Balance beam 4m", "beam", 2, 4, T, T),
		"bar": _p("Swing bar 2m", "beam", 1, 2, 0.08, 0.08),
		"pipe": _p("Pipe 4m", "beam", 2, 4, 0.12, 0.12, {tags = ["climbable"]}),
		"climbPole": _p("Climbing pole 3m", "pole", 1, 0.08, 3, 0.08,
				{tags = ["climbable"], grip_radius = 0.04}),
		"grate": _p("Grate 2x2", "wall", 2, 2, 2, 0.1, {shape = "grate"}),
		"handhold": _p("Handhold 2m", "ledge", 1, 2, 0.2, 0.3),
		"log": _p("Log 2m", "log", 3, 2, 0.8, 0.8),
		"roundTower": _p("Round tower 4m", "tower", 60, 4, 3, 4),
		"gable30": _gable("Gable 30", 4, 30, 0.15),
		"gable30Block": _gable("Gable 30 block", 4, 30, 0.5),
		"gable30Wide": _gable("Gable 30 wide", 8, 30, 0.15),
		"gable30Half": _gable("Gable 30 half", 2, 30, 0.15),
		"gable45": _gable("Gable 45", 4, 45, 0.15),
		"gable45Block": _gable("Gable 45 block", 4, 45, 0.5),
		"gable45Wide": _gable("Gable 45 wide", 8, 45, 0.15),
		"gable45Half": _gable("Gable 45 half", 2, 45, 0.15),
		# Roof kit. Ridge: triangular cap along x. Hip: corner cap, apex over the
		# inner corner. Valley: V channel. Eave: pitched trim strip.
		"ridge30": _p("Ridge 30", "roof", 1, 2, t30, 2, {shape = "ridge", tags = ["roofkit"]}),
		"ridge45": _p("Ridge 45", "roof", 1, 2, 1, 2, {shape = "ridge", tags = ["roofkit"]}),
		"hip30": _p("Hip 30", "roof", 2, 2, 2 * t30, 2, {shape = "hip", tags = ["roofkit"]}),
		"hip45": _p("Hip 45", "roof", 2, 2, 2, 2, {shape = "hip", tags = ["roofkit"]}),
		"valley30": _p("Valley 30", "roof", 2, 2, t30 + 0.2, 2, {shape = "valley", tags = ["roofkit"]}),
		"valley45": _p("Valley 45", "roof", 2, 2, 1.2, 2, {shape = "valley", tags = ["roofkit"]}),
		"eave30": _p("Eave trim 30", "roof", 1, 2, 0.08, 0.5, {pitch = -PI / 6, tags = ["roofkit"]}),
		"eave45": _p("Eave trim 45", "roof", 1, 2, 0.08, 0.5, {pitch = -PI / 4, tags = ["roofkit"]}),
		# Frames for carved 1 m holes.
		"doorFrame": _p("Door + frame", "opening", 2, 1, 2, 0.15, {shape = "door", tags = ["opening"]}),
		# Hung by reactions: the leaves stand open, so people walk through.
		"doorOpen": _p("Open door", "opening", 2, 1, 2, 0.15, {shape = "doorOpen", tags = ["opening"]}),
		"doorOpenWide": _p("Open double door", "opening", 4, 2, 2, 0.15, {shape = "doorOpen", tags = ["opening"]}),
		"windowFrame": _p("Window frame", "opening", 1, 1, 1, 0.15, {shape = "window", tags = ["opening"]}),
		"zipLine": _p("Zip line 8m", "cable", 2, 0.04, 0.04, sqrt(68.0),
				{pitch = -atan2(2, 8), passable = true}),
	}
	all.merge(RuinPieces.make())
	all.merge(RoundTower.make())
	all.merge(Braces.make())
	all.merge(Rooftops.make())
	return all
