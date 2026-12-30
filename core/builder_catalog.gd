## Builder catalog: decor, stamps, Delta atlas tiles. Ids and sizes are the web
## version's, so its saves load here.
class_name BuilderCatalog


class DecorDef:
	var name: String
	## Where it goes: floor, wall, ceiling or surface.
	var rule: String
	## Footprint in half-metre cells.
	var fp_w: int
	var fp_d: int
	var h: float
	var price: int
	## Tints the stand-in box if the model file is missing.
	var color: String
	## Station tag and the clock segments it is open in (see Stations). "" = none.
	var station := ""
	var open_segments: Array = []
	## Stand-here offset in front, metres. 0 = footprint depth / 2 + 0.5.
	var approach := 0.0
	var pickupable := false
	## Key of PropModels.ALL. "" = drawn as a box.
	var model := ""
	var scale := 1.0
	var group := "House"
	## Flat pieces can be walked over.
	var flat := false
	## Local boxes that replace the model's bounds where a body fits inside it.
	var solids: Array = []


class StampDef:
	var name: String
	var size: Vector3i
	var group: String
	## (x, y, z) -> bool, or an empty Callable for a full block.
	var filter: Callable


## How wall and ceiling pieces stand or hang on the other surfaces, by the saved field
## "face". at: from the point on the surface to the piece itself, whose own "pos" stays
## that of the model, so a game that knows nothing of this still shows it in its place.
## boxes: the post or bracket, in the model's space, and its colour.
const HOLDERS := {
	"torch": {
		"floor": {at = Vector3(0, 1.2, 0), color = "#3a3d44", boxes = [
			AABB(Vector3(-0.03, -1.2, -0.06), Vector3(0.06, 1.36, 0.06)), AABB(Vector3(-0.18, -1.2, -0.21), Vector3(0.36, 0.05, 0.36))]},
		"ceiling": {at = Vector3(0, -0.95, 0), color = "#3a3d44", boxes = [
			AABB(Vector3(-0.02, -0.2, -0.04), Vector3(0.04, 1.15, 0.04)), AABB(Vector3(-0.1, 0.92, -0.12), Vector3(0.2, 0.03, 0.2))]},
	},
	"lantern": {
		"floor": {at = Vector3(0, 1.7, 0.3), color = "#5d4028", boxes = [
			AABB(Vector3(-0.04, -1.7, -0.34), Vector3(0.08, 1.8, 0.08)), AABB(Vector3(-0.03, 0, -0.3), Vector3(0.06, 0.06, 0.34)),
			AABB(Vector3(-0.18, -1.7, -0.48), Vector3(0.36, 0.06, 0.36))]},
		"wall": {at = Vector3(0, 0.15, 0.3), color = "#3a3d44", boxes = [
			AABB(Vector3(-0.02, 0, -0.3), Vector3(0.04, 0.04, 0.32)), AABB(Vector3(-0.05, -0.12, -0.3), Vector3(0.1, 0.24, 0.03))]},
	},
	"banner": {
		"floor": {at = Vector3(0, 1.6, 0), color = "#5d4028", boxes = [
			AABB(Vector3(-0.03, -1.6, -0.06), Vector3(0.06, 1.9, 0.06)), AABB(Vector3(-0.2, -1.6, -0.23), Vector3(0.4, 0.06, 0.4))]},
		"ceiling": {at = Vector3(0, -0.4, 0), color = "#3a3d44", boxes = [
			AABB(Vector3(-0.21, 0.1, 0.02), Vector3(0.02, 0.3, 0.02)), AABB(Vector3(0.19, 0.1, 0.02), Vector3(0.02, 0.3, 0.02))]},
	},
}

static var decor: Dictionary[String, DecorDef] = _decor()
static var stamps: Dictionary[String, StampDef] = _stamps()


static func d(name: String, rule: String, fp_w: int, fp_d: int, h: float, price: int,
		color: String, more := {}) -> DecorDef:
	var def := DecorDef.new()
	def.name = name
	def.rule = rule
	def.fp_w = fp_w
	def.fp_d = fp_d
	def.h = h
	def.price = price
	def.color = color
	for key: String in more:
		def.set(key, more[key])
	return def


static func s(name: String, sx: int, sy: int, sz: int, group := "blocks",
		filter := Callable()) -> StampDef:
	var def := StampDef.new()
	def.name = name
	def.size = Vector3i(sx, sy, sz)
	def.group = group
	def.filter = filter
	return def


static func box(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> AABB:
	return AABB(Vector3(x0, y0, z0), Vector3(x1 - x0, y1 - y0, z1 - z0))


## The six treads of the tavern stairs model, so they can be climbed.
static func stair_boxes() -> Array:
	var steps := []
	for i in 6:
		steps.append(box(-0.75, 0, 0.83 - i * 0.42, 0.75, 0.25 + i * 0.25, 1.27 - i * 0.42))
	return steps


static func _decor() -> Dictionary[String, DecorDef]:
	return {
		"table": d("Dining table", "floor", 2, 2, 0.78, 40, "#8a6238", {station = "eat", open_segments = [1, 7], model = "furniture/table"}),
		"chair": d("Chair", "floor", 1, 1, 0.95, 20, "#7a5630", {model = "furniture/chair"}),
		"bed": d("Bed", "floor", 2, 4, 0.6, 90, "#7a4a5a", {station = "sleep", open_segments = [8, 9, 10, 11, 12, 13, 14, 15], model = "furniture/bed"}),
		"chest": d("Chest", "floor", 2, 1, 0.5, 35, "#6f4a2c", {model = "furniture/chest"}),
		"barrel": d("Barrel", "floor", 1, 1, 0.9, 15, "#8a6a4a", {model = "furniture/barrel"}),
		"bookshelf": d("Bookshelf", "floor", 2, 1, 1.9, 60, "#5d4028", {model = "furniture/bookshelf"}),
		"rug": d("Rug", "floor", 4, 3, 0.02, 30, "#8a3a3a", {model = "furniture/rug", flat = true}),
		"hearth": d("Hearth", "floor", 2, 2, 1.0, 80, "#6a6a6a", {model = "furniture/hearth"}),
		"stove": d("Stove", "floor", 2, 2, 1.0, 85, "#4a4a52", {station = "cook", open_segments = [0, 1, 6, 7], model = "furniture/stove"}),
		"storageShelf": d("Storage shelf", "floor", 2, 1, 1.9, 55, "#6b4e2e", {station = "storage", open_segments = [0, 1, 2, 3, 4, 5, 6, 7], model = "furniture/storageShelf"}),
		"workbench": d("Workbench", "floor", 3, 2, 0.9, 50, "#7d5c36", {model = "furniture/workbench"}),
		"fern": d("Potted fern", "floor", 1, 1, 0.9, 15, "#3f7a3a", {model = "furniture/fern"}),
		"torch": d("Torch", "wall", 1, 1, 0.5, 5, "#c98a3a", {model = "furniture/torch"}),
		"banner": d("Banner", "wall", 1, 1, 1.4, 25, "#8a2f3a", {model = "furniture/banner"}),
		"painting": d("Painting", "wall", 1, 1, 0.6, 45, "#4a5a7a", {model = "furniture/painting"}),
		"lantern": d("Lantern", "ceiling", 1, 1, 0.55, 20, "#c9a44a", {model = "furniture/lantern"}),
		"candle": d("Candle", "surface", 1, 1, 0.2, 3, "#e8dcc0", {pickupable = true, model = "furniture/candle"}),
		"mug": d("Mug", "surface", 1, 1, 0.12, 2, "#9a5a3a", {pickupable = true, model = "furniture/mug"}),
		"books": d("Books", "surface", 1, 1, 0.15, 6, "#5a4a7a", {pickupable = true, model = "furniture/books"}),
		"pot": d("Small plant", "surface", 1, 1, 0.3, 5, "#4a7a44", {pickupable = true, model = "furniture/pot"}),
		"wallshelf": d("Wall shelf", "wall", 1, 1, 0.1, 20, "#7a5232", {model = "furniture/wallshelf"}),
		"chandelier": d("Chandelier", "ceiling", 2, 2, 0.7, 70, "#3d4047", {model = "furniture/chandelier"}),
		# Work stations: open through the working day (segments 2-5).
		"forge": d("Forge and anvil", "floor", 4, 3, 2.2, 160, "#6a6a6a", {station = "blacksmith", open_segments = [2, 3, 4, 5], model = "furniture/forge", group = "Stations"}),
		"doctorTable": d("Doctor's cot", "floor", 2, 4, 1.75, 120, "#e3dac6", {station = "doctor", open_segments = [2, 3, 4, 5], model = "furniture/doctorTable", group = "Stations"}),
		# Plants, stations and props of tools/gen-kits.mjs (its --rows prints these lines).
		"bushRound": d("Round bush", "floor", 2, 2, 0.82, 12, "#4a8a42", {model = "plants/bushRound", group = "Plants"}),
		"bushBerry": d("Berry bush", "floor", 2, 2, 0.77, 15, "#4a8a42", {model = "plants/bushBerry", group = "Plants"}),
		"bushFlower": d("Flowering bush", "floor", 2, 2, 0.93, 18, "#4a8a42", {model = "plants/bushFlower", group = "Plants"}),
		"bushLarge": d("Large bush", "floor", 3, 3, 1.27, 22, "#4a8a42", {model = "plants/bushLarge", group = "Plants"}),
		"hedge": d("Hedge 1 m", "floor", 2, 1, 0.98, 14, "#4a8a42", {model = "plants/hedge", group = "Plants"}),
		"hedgeLong": d("Hedge 2 m", "floor", 4, 1, 0.98, 26, "#4a8a42", {model = "plants/hedgeLong", group = "Plants"}),
		"hedgeCorner": d("Hedge corner", "floor", 1, 1, 1.17, 10, "#4a8a42", {model = "plants/hedgeCorner", group = "Plants"}),
		"hedgeArch": d("Hedge arch", "floor", 4, 1, 2.58, 60, "#4a8a42", {model = "plants/hedgeArch", group = "Plants", solids = [box(-1, 0, -0.25, -0.5, 2.6, 0.25), box(0.5, 0, -0.25, 1, 2.6, 0.25)]}),
		"flowers": d("Flowers", "floor", 1, 1, 0.36, 6, "#4a8a42", {model = "plants/flowers", group = "Plants", flat = true}),
		"flowerBed": d("Flower bed", "floor", 2, 2, 0.44, 20, "#4a8a42", {model = "plants/flowerBed", group = "Plants", flat = true}),
		"tallGrass": d("Tall grass", "floor", 1, 1, 0.59, 3, "#4a8a42", {model = "plants/tallGrass", group = "Plants", flat = true}),
		"reeds": d("Reeds", "floor", 1, 1, 1.37, 5, "#4a8a42", {model = "plants/reeds", group = "Plants", flat = true}),
		"mushrooms": d("Mushrooms", "floor", 1, 1, 0.22, 6, "#4a8a42", {model = "plants/mushrooms", group = "Plants", flat = true}),
		"glowMushrooms": d("Cave mushrooms", "floor", 1, 1, 0.38, 12, "#4a8a42", {model = "plants/glowMushrooms", group = "Plants", flat = true}),
		"ivy": d("Ivy", "wall", 2, 1, 1.36, 10, "#4a8a42", {model = "plants/ivy", group = "Plants"}),
		"wheat": d("Wheat", "floor", 2, 2, 0.8, 8, "#4a8a42", {model = "plants/wheat", group = "Plants", flat = true}),
		"cabbages": d("Cabbages", "floor", 2, 2, 0.22, 8, "#4a8a42", {model = "plants/cabbages", group = "Plants", flat = true}),
		"pumpkins": d("Pumpkin patch", "floor", 2, 2, 0.34, 10, "#4a8a42", {model = "plants/pumpkins", group = "Plants"}),
		"stump": d("Tree stump", "floor", 2, 2, 0.37, 6, "#4a8a42", {model = "plants/stump", group = "Plants"}),
		"log": d("Fallen log", "floor", 4, 1, 0.58, 8, "#4a8a42", {model = "plants/log", group = "Plants"}),
		"oak": d("Oak tree", "floor", 2, 2, 4.56, 60, "#4a8a42", {model = "plants/oak", group = "Plants", solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)]}),
		"birch": d("Birch tree", "floor", 1, 1, 4.51, 50, "#4a8a42", {model = "plants/birch", group = "Plants", solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)]}),
		"pine": d("Pine tree", "floor", 1, 1, 4.4, 50, "#4a8a42", {model = "plants/pine", group = "Plants", solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)]}),
		"willow": d("Willow tree", "floor", 2, 2, 3.72, 70, "#4a8a42", {model = "plants/willow", group = "Plants", solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)]}),
		"deadTree": d("Dead tree", "floor", 1, 1, 3.65, 30, "#4a8a42", {model = "plants/deadTree", group = "Plants", solids = [box(-0.2, 0, -0.2, 0.2, 2.2, 0.2)]}),
		"sapling": d("Sapling", "floor", 1, 1, 1.46, 10, "#4a8a42", {model = "plants/sapling", group = "Plants"}),
		"planter": d("Planter box", "floor", 2, 1, 0.62, 18, "#4a8a42", {model = "plants/planter", group = "Plants"}),
		"loom": d("Loom", "floor", 3, 3, 1.5, 110, "#7d5c36", {model = "stations/loom", group = "Stations", station = "weave", open_segments = [2, 3, 4, 5]}),
		"alchemyTable": d("Alchemy table", "floor", 3, 2, 1.26, 150, "#7d5c36", {model = "stations/alchemyTable", group = "Stations", station = "alchemy", open_segments = [2, 3, 4, 5]}),
		"tanningRack": d("Tanning rack", "floor", 3, 3, 1.51, 70, "#7d5c36", {model = "stations/tanningRack", group = "Stations", station = "tan", open_segments = [2, 3, 4, 5]}),
		"bakeOven": d("Bread oven", "floor", 4, 4, 2.2, 180, "#7d5c36", {model = "stations/bakeOven", group = "Stations", station = "bake", open_segments = [2, 3, 4, 5]}),
		"altar": d("Altar", "floor", 3, 2, 1.33, 200, "#7d5c36", {model = "stations/altar", group = "Stations", station = "pray", open_segments = [0, 1, 2, 3, 4, 5, 6, 7]}),
		"grindstone": d("Grindstone", "floor", 2, 3, 1.06, 80, "#7d5c36", {model = "stations/grindstone", group = "Stations", station = "grind", open_segments = [2, 3, 4, 5]}),
		"carpenterBench": d("Carpenter's bench", "floor", 4, 3, 0.99, 100, "#7d5c36", {model = "stations/carpenterBench", group = "Stations", station = "carpentry", open_segments = [2, 3, 4, 5]}),
		"potteryWheel": d("Potter's wheel", "floor", 2, 3, 0.88, 90, "#7d5c36", {model = "stations/potteryWheel", group = "Stations", station = "pottery", open_segments = [2, 3, 4, 5]}),
		"scribeDesk": d("Scribe's desk", "floor", 3, 3, 1.41, 120, "#7d5c36", {model = "stations/scribeDesk", group = "Stations", station = "scribe", open_segments = [2, 3, 4, 5]}),
		"butcherBlock": d("Butcher's block", "floor", 2, 2, 1.04, 85, "#7d5c36", {model = "stations/butcherBlock", group = "Stations", station = "butcher", open_segments = [2, 3, 4, 5]}),
		"cage": d("Cage", "floor", 2, 2, 1.9, 90, "#7a5232", {model = "props/cage", group = "Dungeon"}),
		"shackles": d("Shackles", "wall", 2, 1, 0.62, 20, "#7a5232", {model = "props/shackles", group = "Dungeon"}),
		"bones": d("Bones", "floor", 2, 2, 0.18, 5, "#7a5232", {model = "props/bones", group = "Dungeon", flat = true}),
		"coffin": d("Coffin", "floor", 2, 4, 0.42, 60, "#7a5232", {model = "props/coffin", group = "Dungeon"}),
		"sarcophagus": d("Sarcophagus", "floor", 2, 4, 1.08, 180, "#7a5232", {model = "props/sarcophagus", group = "Dungeon"}),
		"urn": d("Urn", "floor", 1, 1, 0.6, 25, "#7a5232", {model = "props/urn", group = "Dungeon"}),
		"cobweb": d("Cobweb", "wall", 2, 1, 0.49, 2, "#7a5232", {model = "props/cobweb", group = "Dungeon"}),
		"brokenCrate": d("Broken crate", "floor", 2, 3, 0.54, 5, "#7a5232", {model = "props/brokenCrate", group = "Dungeon"}),
		"brazier": d("Brazier", "floor", 2, 2, 0.98, 45, "#7a5232", {model = "props/brazier", group = "Dungeon"}),
		"gargoyle": d("Gargoyle", "floor", 3, 2, 1.26, 120, "#7a5232", {model = "props/gargoyle", group = "Dungeon"}),
		"cart": d("Cart", "floor", 3, 6, 1.13, 120, "#7a5232", {model = "props/cart", group = "Yard"}),
		"signpost": d("Signpost", "floor", 1, 1, 2.1, 20, "#7a5232", {model = "props/signpost", group = "Yard", solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)]}),
		"waterTrough": d("Water trough", "floor", 4, 2, 0.55, 35, "#7a5232", {model = "props/waterTrough", group = "Yard"}),
		"hayBale": d("Hay bale", "floor", 2, 2, 0.57, 8, "#7a5232", {model = "props/hayBale", group = "Yard"}),
		"hayStack": d("Hay stack", "floor", 3, 3, 1.74, 15, "#7a5232", {model = "props/hayStack", group = "Yard"}),
		"woodpile": d("Woodpile", "floor", 3, 1, 0.81, 12, "#7a5232", {model = "props/woodpile", group = "Yard"}),
		"streetLamp": d("Street lamp", "floor", 1, 1, 2.64, 60, "#7a5232", {model = "props/streetLamp", group = "Yard", solids = [box(-0.15, 0, -0.15, 0.15, 2.6, 0.15)]}),
		"beehive": d("Beehive", "floor", 2, 2, 1.02, 40, "#7a5232", {model = "props/beehive", group = "Yard"}),
		"scarecrow": d("Scarecrow", "floor", 1, 1, 2.1, 25, "#7a5232", {model = "props/scarecrow", group = "Yard", solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)]}),
		"trainingDummy": d("Training dummy", "floor", 2, 2, 1.9, 45, "#7a5232", {model = "props/trainingDummy", group = "Yard"}),
		"archeryTarget": d("Archery target", "floor", 2, 2, 1.46, 40, "#7a5232", {model = "props/archeryTarget", group = "Yard"}),
		"potRack": d("Pots and pans", "wall", 2, 1, 0.58, 30, "#7a5232", {model = "props/potRack", group = "Props"}),
		"bread": d("Bread", "surface", 1, 1, 0.11, 3, "#7a5232", {model = "props/bread", group = "Props", pickupable = true}),
		"cheese": d("Cheese", "surface", 1, 1, 0.11, 4, "#7a5232", {model = "props/cheese", group = "Props", pickupable = true}),
		"hangingMeat": d("Hanging meat", "ceiling", 2, 1, 0.9, 15, "#7a5232", {model = "props/hangingMeat", group = "Props"}),
		"herbs": d("Drying herbs", "ceiling", 2, 1, 0.42, 8, "#7a5232", {model = "props/herbs", group = "Props"}),
		"sack": d("Sack", "floor", 1, 1, 0.6, 6, "#7a5232", {model = "props/sack", group = "Props"}),
		"sackPile": d("Sack pile", "floor", 2, 2, 0.55, 18, "#7a5232", {model = "props/sackPile", group = "Props"}),
		"basket": d("Basket", "floor", 1, 1, 0.43, 8, "#7a5232", {model = "props/basket", group = "Props"}),
		"bottles": d("Bottles", "surface", 1, 1, 0.27, 6, "#7a5232", {model = "props/bottles", group = "Props", pickupable = true}),
		"wardrobe": d("Wardrobe", "floor", 3, 2, 2.03, 110, "#7a5232", {model = "props/wardrobe", group = "Props"}),
		"mirror": d("Mirror", "wall", 1, 1, 0.89, 50, "#7a5232", {model = "props/mirror", group = "Props"}),
		"washbasin": d("Washstand", "floor", 2, 1, 1, 45, "#7a5232", {model = "props/washbasin", group = "Props"}),
		"curtains": d("Curtains", "wall", 3, 1, 1.54, 35, "#7a5232", {model = "props/curtains", group = "Props"}),
		"tapestry": d("Tapestry", "wall", 3, 1, 1.62, 80, "#7a5232", {model = "props/tapestry", group = "Props"}),
		"throne": d("Throne", "floor", 2, 2, 2.2, 400, "#7a5232", {model = "props/throne", group = "Props"}),
		"clock": d("Tall clock", "floor", 1, 1, 1.86, 150, "#7a5232", {model = "props/clock", group = "Props"}),
		"foldingScreen": d("Folding screen", "floor", 4, 1, 1.75, 70, "#7a5232", {model = "props/foldingScreen", group = "Props"}),
		"scrolls": d("Scrolls", "surface", 1, 1, 0.12, 8, "#7a5232", {model = "props/scrolls", group = "Props", pickupable = true}),
		"openBook": d("Open book", "surface", 1, 1, 0.06, 12, "#7a5232", {model = "props/openBook", group = "Props", pickupable = true}),
		"globe": d("Globe", "floor", 2, 2, 1.29, 90, "#7a5232", {model = "props/globe", group = "Props"}),
		"potions": d("Potions", "surface", 1, 1, 0.2, 30, "#7a5232", {model = "props/potions", group = "Props", pickupable = true}),
		"crystalBall": d("Crystal ball", "surface", 1, 1, 0.31, 120, "#7a5232", {model = "props/crystalBall", group = "Props", pickupable = true}),
		"skull": d("Skull", "surface", 1, 1, 0.21, 10, "#7a5232", {model = "props/skull", group = "Props", pickupable = true}),
		"ritualCircle": d("Ritual circle", "floor", 4, 4, 0.15, 60, "#7a5232", {model = "props/ritualCircle", group = "Props", flat = true}),
		"telescope": d("Telescope", "floor", 2, 2, 1.71, 130, "#7a5232", {model = "props/telescope", group = "Props"}),
		"toolRack": d("Tool rack", "wall", 3, 1, 0.93, 35, "#7a5232", {model = "props/toolRack", group = "Props"}),
		"bellows": d("Bellows", "floor", 2, 3, 1.12, 40, "#7a5232", {model = "props/bellows", group = "Props"}),
		"quenchBucket": d("Water bucket", "floor", 1, 1, 0.51, 10, "#7a5232", {model = "props/quenchBucket", group = "Props"}),
		"ingots": d("Ingots", "surface", 1, 1, 0.1, 40, "#7a5232", {model = "props/ingots", group = "Props", pickupable = true}),
		"coalPile": d("Coal pile", "floor", 2, 3, 0.61, 8, "#7a5232", {model = "props/coalPile", group = "Props"}),
		"scaffolding": d("Scaffolding", "floor", 4, 2, 2.9, 50, "#7a5232", {model = "props/scaffolding", group = "Props", solids = [box(-1, 1.9, -0.5, 1, 2, 0.5)]}),
		"pew": d("Pew", "floor", 4, 1, 1.08, 45, "#7a5232", {model = "props/pew", group = "Props"}),
		"candelabra": d("Candelabra", "floor", 2, 2, 1.59, 55, "#7a5232", {model = "props/candelabra", group = "Props"}),
		"statue": d("Statue", "floor", 2, 2, 2.75, 220, "#7a5232", {model = "props/statue", group = "Props"}),
		"offeringBowl": d("Offering bowl", "floor", 2, 2, 0.91, 35, "#7a5232", {model = "props/offeringBowl", group = "Props"}),
		"stainedGlass": d("Stained glass", "wall", 2, 1, 1.97, 140, "#7a5232", {model = "props/stainedGlass", group = "Props"}),
		"bell": d("Bell", "ceiling", 2, 2, 1.5, 100, "#7a5232", {model = "props/bell", group = "Props"}),
		"coinPouch": d("Coin pouch", "surface", 1, 1, 0.17, 50, "#7a5232", {model = "props/coinPouch", pickupable = true, group = "Loot"}),
		"gems": d("Gems", "surface", 1, 1, 0.11, 150, "#7a5232", {model = "props/gems", pickupable = true, group = "Loot"}),
		"goblet": d("Goblet", "surface", 1, 1, 0.2, 60, "#7a5232", {model = "props/goblet", pickupable = true, group = "Loot"}),
		"crown": d("Crown", "surface", 1, 1, 0.13, 300, "#7a5232", {model = "props/crown", pickupable = true, group = "Loot"}),
		"treasureMap": d("Map", "surface", 1, 1, 0.03, 40, "#7a5232", {model = "props/treasureMap", pickupable = true, group = "Loot"}),
		"keys": d("Keys", "surface", 1, 1, 0.02, 20, "#7a5232", {model = "props/keys", pickupable = true, group = "Loot"}),
		# Kits from the web version, same ids and sizes, so its saves load here.
		# Dungeon: KayKit Dungeon Remastered 1.0 (CC0), drawn at half size.
		"propChest": d("Dungeon chest", "floor", 2, 2, 0.65, 60, "#7a5232", {model = "dungeon/kaykit-chest", group = "Dungeon", scale = 0.5}),
		"propBarrel": d("Dungeon barrel", "floor", 1, 1, 0.51, 15, "#7a5232", {model = "dungeon/kaykit-barrel_small", group = "Dungeon", scale = 0.5}),
		"propCrate": d("Dungeon crate", "floor", 2, 2, 0.75, 20, "#7a5232", {model = "dungeon/kaykit-box_large", group = "Dungeon", scale = 0.5}),
		"propTrunk": d("Dungeon trunk", "floor", 1, 1, 0.36, 25, "#7a5232", {model = "dungeon/kaykit-trunk_medium_B", group = "Dungeon", scale = 0.5}),
		"propTableLong": d("Long table", "floor", 2, 4, 0.5, 50, "#7a5232", {station = "eat", open_segments = [1, 7], model = "dungeon/kaykit-table_long", group = "Dungeon", scale = 0.5}),
		"propChair": d("Dungeon chair", "floor", 1, 1, 0.61, 20, "#7a5232", {model = "dungeon/kaykit-chair", group = "Dungeon", scale = 0.5}),
		"propShelf": d("Dungeon shelf", "wall", 2, 1, 0.23, 30, "#7a5232", {model = "dungeon/kaykit-shelf_large", group = "Dungeon", scale = 0.5}),
		"propBed": d("Dungeon bed", "floor", 3, 4, 0.85, 90, "#7a5232", {station = "sleep", open_segments = [8, 9, 10, 11, 12, 13, 14, 15], model = "dungeon/kaykit-bed_decorated", group = "Dungeon", scale = 0.5}),
		"propKeg": d("Dungeon keg", "floor", 2, 2, 1.03, 35, "#7a5232", {model = "dungeon/kaykit-keg", group = "Dungeon", scale = 0.5}),
		"propCoinStack": d("Coin stack", "floor", 2, 2, 0.58, 200, "#7a5232", {model = "dungeon/kaykit-coin_stack_large", group = "Dungeon", scale = 0.5}),
		"propStool": d("Dungeon stool", "floor", 1, 1, 0.25, 10, "#7a5232", {model = "dungeon/kaykit-stool", group = "Dungeon", scale = 0.5}),
		"propCandles": d("Triple candles", "floor", 1, 1, 0.44, 8, "#7a5232", {model = "dungeon/kaykit-candle_triple", group = "Dungeon", scale = 0.5}),
		# Tavern and cave: this project's own generated kits.
		"tavernRoundTable": d("Round table", "floor", 3, 3, 0.92, 40, "#7d5a34", {station = "eat", open_segments = [1, 7], model = "tavern/tavern-round-table", group = "Tavern"}),
		"tavernLongTable": d("Long table", "floor", 5, 2, 0.93, 55, "#7d5a34", {station = "eat", open_segments = [1, 7], model = "tavern/tavern-long-table", group = "Tavern"}),
		"tavernBench": d("Bench", "floor", 4, 1, 0.51, 25, "#7d5a34", {model = "tavern/tavern-bench", group = "Tavern"}),
		"tavernStool": d("Stool", "floor", 1, 1, 0.53, 12, "#7d5a34", {model = "tavern/tavern-stool", group = "Tavern"}),
		"tavernBarCounter": d("Curved bar counter", "floor", 9, 4, 1.42, 220, "#7d5a34", {model = "tavern/tavern-bar-counter", group = "Tavern"}),
		"tavernBarrelShelf": d("Barrel shelf", "floor", 6, 2, 2.21, 180, "#7d5a34", {model = "tavern/tavern-barrel-shelf", group = "Tavern"}),
		"tavernBarrel": d("Barrel", "floor", 2, 2, 0.87, 30, "#7d5a34", {model = "tavern/tavern-barrel", group = "Tavern"}),
		"tavernBarrelStack": d("Barrel stack", "floor", 4, 3, 1.67, 90, "#7d5a34", {model = "tavern/tavern-barrel-stack", group = "Tavern"}),
		"tavernCauldron": d("Cauldron", "floor", 3, 3, 1.53, 140, "#7d5a34", {station = "cook", open_segments = [0, 1, 6, 7], model = "tavern/tavern-cauldron", group = "Tavern"}),
		"tavernFireplace": d("Fireplace", "floor", 5, 3, 2.79, 260, "#7d5a34", {model = "tavern/tavern-fireplace", group = "Tavern"}),
		"tavernDragonHead": d("Dragon-head fireplace", "floor", 6, 5, 3.43, 600, "#7d5a34", {model = "tavern/tavern-dragon-head", group = "Tavern"}),
		"tavernRailing": d("Balcony railing", "floor", 6, 1, 1.26, 70, "#7d5a34", {model = "tavern/tavern-railing", group = "Tavern"}),
		"tavernStairs": d("Tavern stairs", "floor", 4, 6, 2.68, 160, "#7d5a34", {model = "tavern/tavern-stairs", group = "Tavern", solids = stair_boxes()}),
		"tavernNoticeBoard": d("Notice board", "floor", 4, 1, 2.09, 45, "#7d5a34", {model = "tavern/tavern-notice-board", group = "Tavern"}),
		"tavernLantern": d("Lantern post", "floor", 2, 2, 2.24, 35, "#7d5a34", {model = "tavern/tavern-lantern", group = "Tavern"}),
		"tavernTabletopSet": d("Mugs + plates", "floor", 2, 2, 0.35, 10, "#7d5a34", {model = "tavern/tavern-tabletop-set", group = "Tavern", flat = true}),
		"tavernPlankFloor": d("Wood plank floor", "floor", 8, 8, 0.1, 30, "#7d5a34", {model = "tavern/tavern-plank-floor", group = "Tavern", flat = true}),
		"tavernStoneFloor": d("Stone tile floor", "floor", 8, 8, 0.1, 35, "#7d5a34", {model = "tavern/tavern-stone-floor", group = "Tavern", flat = true}),
		"caveFacade": d("Cave facade", "floor", 19, 5, 5.0, 300, "#527a3e", {model = "cave/cave-facade", group = "Cave", solids = [box(-4.75, 0, -1.1, -2.2, 5.6, 1.1), box(2.2, 0, -1.1, 4.75, 5.6, 1.1), box(-2.2, 4, -1.1, 2.2, 5.6, 1.1)]}),
		"caveTunnel": d("Cave tunnel", "floor", 9, 14, 4.6, 200, "#527a3e", {model = "cave/cave-tunnel", group = "Cave", solids = [box(-2.3, 0, -3.5, -2, 4.8, 3.5), box(2, 0, -3.5, 2.3, 4.8, 3.5), box(-2, 0, -3.5, 2, 4.8, -3.3), box(-2, 4, -3.5, 2, 4.8, 3.5)]}),
		"caveVines": d("Vine curtain", "floor", 17, 1, 5.5, 60, "#527a3e", {model = "cave/vine-curtain", group = "Cave", flat = true}),
		"fernCluster": d("Fern cluster", "floor", 4, 4, 0.95, 20, "#527a3e", {model = "cave/fern-cluster", group = "Cave"}),
		"mossBoulder": d("Moss boulder", "floor", 3, 2, 0.85, 30, "#527a3e", {model = "cave/moss-boulder", group = "Cave"}),
		# Armory, smithy, temple and market: modelled in Marmor, see tools/gen-marmor-props.mjs.
		"armoryLongsword": d("Longsword", "wall", 1, 1, 1.12, 60, "#6f747c", {model = "armory/armory-longsword", group = "Armory"}),
		"armoryDaggers": d("Crossed daggers", "wall", 1, 1, 0.4, 30, "#6f747c", {model = "armory/armory-daggers", group = "Armory"}),
		"armorySpear": d("Spear", "wall", 4, 1, 0.09, 35, "#6f747c", {model = "armory/armory-spear", group = "Armory"}),
		"armoryAxe": d("Axe", "wall", 1, 1, 0.73, 40, "#6f747c", {model = "armory/armory-axe", group = "Armory"}),
		"armoryStaff": d("Carved staff", "wall", 1, 1, 1.8, 45, "#6f747c", {model = "armory/armory-staff", group = "Armory"}),
		"armoryShield": d("Shield", "wall", 1, 1, 0.8, 45, "#6f747c", {model = "armory/armory-shield", group = "Armory"}),
		"armoryBow": d("Bow", "wall", 1, 1, 1.36, 40, "#6f747c", {model = "armory/armory-bow", group = "Armory"}),
		"armoryWarhammer": d("Spiked warhammer", "wall", 1, 1, 1.62, 90, "#6f747c", {model = "armory/armory-warhammer", group = "Armory"}),
		"armoryRack": d("Weapon rack", "floor", 3, 1, 2.15, 220, "#5c4026", {model = "armory/armory-rack", group = "Armory"}),
		"armoryPlate": d("Plate armor", "floor", 2, 2, 2.0, 300, "#6b7078", {model = "armory/armory-plate", group = "Armory"}),
		"armoryMace": d("Flanged mace", "wall", 1, 1, 0.8, 45, "#6f747c", {model = "armory/armory-mace", group = "Armory"}),
		"armoryHalberd": d("Halberd", "wall", 5, 1, 0.43, 70, "#6f747c", {model = "armory/armory-halberd", group = "Armory"}),
		"armoryCrossbow": d("Crossbow", "wall", 2, 1, 0.93, 80, "#6f4a2c", {model = "armory/armory-crossbow", group = "Armory"}),
		"armoryPistol": d("Flintlock pistol", "wall", 1, 1, 0.15, 120, "#6f4a2c", {model = "armory/armory-pistol", group = "Armory"}),
		"armoryHammer": d("Smith's hammer", "wall", 1, 1, 0.34, 15, "#6f747c", {model = "armory/armory-hammer", group = "Armory"}),
		"armoryRoundShield": d("Round shield", "wall", 2, 1, 0.75, 40, "#80592f", {model = "armory/armory-round-shield", group = "Armory"}),
		"armoryKiteShield": d("Kite shield", "wall", 2, 1, 1.13, 55, "#1f2f66", {model = "armory/armory-kite-shield", group = "Armory"}),
		"armoryLeather": d("Leather armor", "floor", 2, 2, 1.99, 150, "#5c2a17", {model = "armory/armory-leather", group = "Armory"}),
		"armoryHelmet": d("Helmet", "surface", 1, 1, 0.34, 40, "#6b7078", {model = "armory/armory-helmet", group = "Armory", pickupable = true}),
		"smithyForge": d("Hooded forge", "floor", 3, 2, 2.5, 200, "#5c5a55", {model = "smithy/smithy-forge", group = "Smithy"}),
		"smithyAnvil": d("Anvil", "floor", 2, 1, 0.9, 90, "#4a4e55", {model = "smithy/smithy-anvil", group = "Smithy"}),
		"smithyGrinder": d("Grinding wheel", "floor", 2, 2, 1.1, 70, "#5c5a55", {model = "smithy/smithy-grinder", group = "Smithy"}),
		"smithyBellows": d("Forge bellows", "floor", 3, 1, 1.02, 60, "#5c2a17", {model = "smithy/smithy-bellows", group = "Smithy"}),
		"templeAltar": d("Stone altar", "floor", 4, 3, 1.32, 180, "#5c5a55", {model = "temple/temple-altar", group = "Temple"}),
		"templeStatue": d("Guardian statue", "floor", 2, 2, 2.14, 250, "#5c5a55", {model = "temple/temple-statue", group = "Temple"}),
		"templeBrazier": d("Temple brazier", "floor", 2, 2, 1.21, 60, "#80592f", {model = "temple/temple-brazier", group = "Temple"}),
		"templeChest": d("Treasure chest", "floor", 3, 2, 0.88, 400, "#6f4a2c", {model = "temple/temple-chest", group = "Temple"}),
		"marketTankard": d("Tankard", "surface", 1, 1, 0.13, 3, "#80592f", {model = "market/market-tankard", group = "Market", pickupable = true}),
		"marketBottles": d("Wine bottles", "surface", 1, 1, 0.33, 9, "#1f4d2a", {model = "market/market-bottles", group = "Market", pickupable = true}),
		"marketStall": d("Market stall", "floor", 7, 4, 2.9, 120, "#8c1f1a", {model = "market/market-stall", group = "Market"}),
		"marketSign": d("Armaments sign", "wall", 1, 3, 0.5, 40, "#80592f", {model = "market/market-sign", group = "Market"}),
		"hourglass": d("Hourglass", "surface", 1, 1, 0.3, 30, "#8fb0bd", {pickupable = true, model = "market/market-hourglass", group = "Props"}),
		"copperStill": d("Copper still", "floor", 2, 2, 1.16, 140, "#a9683a", {model = "market/market-copper-still", group = "Tavern"}),
		"marketFireBasket": d("Fire basket", "floor", 1, 1, 0.74, 35, "#4a4e55", {model = "market/market-fire-basket", group = "Market"}),
	}


## Sizes in half-metre cells.
static func _stamps() -> Dictionary[String, StampDef]:
	return {
		"b05": s("Block 0.5", 1, 1, 1, "blocks"),
		"b1": s("Block 1", 2, 2, 2, "blocks"),
		"b2": s("Block 2", 4, 4, 4, "blocks"),
		"slab": s("Floor 2x2", 4, 1, 4, "blocks"),
		"wallStamp": s("Wall 2x3", 4, 6, 1, "blocks"),
		"pillar": s("Pillar 3m", 1, 6, 1, "blocks"),
		"beamStamp": s("Beam 2m", 4, 1, 1, "blocks"),
		"stairsStamp": s("Stairs", 4, 4, 4, "blocks", func(x: int, y: int, z: int) -> bool: return y <= z),
		"roofStamp": s("Roof slope", 4, 4, 4, "blocks", func(x: int, y: int, z: int) -> bool: return y == z or y == z - 1),
		"lowWall": s("Low wall 1m", 4, 2, 1, "parkour"),
		"vaultBox": s("Vault box", 4, 2, 2, "parkour"),
		"midWall": s("Wall 2m", 4, 4, 1, "parkour"),
		"highWall": s("High wall 4m", 4, 8, 1, "parkour"),
		"ledgeWall": s("Ledge wall 6m", 6, 12, 2, "parkour", func(x: int, y: int, z: int) -> bool: return z == 0 or (y != 6 and y != 9)),
		"runWall": s("Run wall 6m", 12, 6, 1, "parkour"),
		"slideGate": s("Slide gate", 6, 4, 1, "parkour", func(x: int, y: int, z: int) -> bool: return y >= 2 or x == 0 or x == 5),
		"vaultWindow": s("Vault window", 6, 7, 1, "parkour", func(x: int, y: int, z: int) -> bool: return y < 2 or y > 4 or x < 2 or x > 3),
		"post": s("Post 1m", 1, 2, 1, "parkour"),
		# Square 0.5 m-cell modules share edges exactly. MeshBuilder culls
		# buried faces and greedily merges coplanar faces across modules.
		"moduleTile": s("Module tile 1x1", 2, 1, 2, "parkour"),
		"moduleLanding": s("Module landing 2x2", 4, 1, 4, "parkour"),
		"moduleDeck": s("Module deck 4x4", 8, 1, 8, "parkour"),
		"moduleWall": s("Module wall 2x2", 4, 4, 1, "parkour"),
		"moduleCorner": s("Module corner 2x2", 4, 1, 4, "parkour", func(x: int, y: int, z: int) -> bool: return x < 2 or z < 2),
	}


# Delta atlas: 8 x 8 tiles of 64 px, same order and luminance as the web version.
const TILES: Array[String] = [
	"stone_block", "cracked_stone", "cave_rock", "cobble_floor", "wood_planks", "wood_dark", "bark", "dirt",
	"moss_ground", "grass", "plaster", "roof_tile", "brick", "metal_grate", "rust_metal", "iron_plate",
	"gold", "rune_stone", "emissive_cyan", "emissive_amber", "emissive_red", "cloth_red", "canvas", "sand",
	"snow", "water_teal", "lava", "bone", "leather", "thatch", "stone_dark", "marble",
	"slate", "copper", "glass",  # ours, after the web version's
]
const TILE_LUM: Array[float] = [
	0.401, 0.352, 0.259, 0.321, 0.337, 0.229, 0.249, 0.288,
	0.338, 0.428, 0.614, 0.352, 0.332, 0.319, 0.318, 0.414,
	0.530, 0.323, 0.270, 0.264, 0.174, 0.244, 0.580, 0.673,
	0.863, 0.369, 0.301, 0.744, 0.295, 0.483, 0.239, 0.779,
	0.3, 0.45, 0.8,
]
const LOOK_TILE := {
	"planks": "wood_planks", "blocks": "stone_block", "brick": "brick", "plain": "plaster",
	"straw": "thatch", "marble": "marble", "metal": "iron_plate",
	"slate": "slate", "tile": "roof_tile", "copper": "copper", "glass": "glass",
}


static func tile_index(name: String) -> int:
	return maxi(0, TILES.find(name))


static func tile_for_material(mat: String) -> int:
	return tile_index(LOOK_TILE[Catalog.materials[mat].look]) if Catalog.materials.has(mat) else 0


## Tile for a flat hex colour, by hue family.
static func tile_for_color(css: String) -> int:
	if not is_hex(css):
		return tile_index("stone_block")
	# In doubles, as the web version: thresholds sit close to some catalog colours.
	var n := css.trim_prefix("#").hex_to_int()
	var r := ((n >> 16) & 255) / 255.0
	var g := ((n >> 8) & 255) / 255.0
	var b := (n & 255) / 255.0
	var lum := 0.2126 * r + 0.7152 * g + 0.0722 * b
	var sat := maxf(r, maxf(g, b)) - minf(r, minf(g, b))
	var tile := "stone_block"
	if sat > 0.35 and (lum > 0.62 or (r > 0.93 and g < 0.5)):
		tile = "emissive_cyan" if g > r else "emissive_amber"
	elif g > r * 1.25 and g > b * 1.25:
		tile = "grass" if lum > 0.3 else "moss_ground"
	elif b > r * 1.3 and b > g * 1.15:
		tile = "water_teal"
	elif r > b * 1.6 and g > r * 0.72 and lum > 0.45:
		tile = "gold"
	elif r > g * 2.2 and r > b * 1.7:
		tile = "cloth_red"
	elif r > b * 1.45 and r >= g:
		tile = "wood_dark" if lum < 0.22 else "wood_planks"
	elif lum < 0.14:
		tile = "cave_rock"
	elif lum < 0.24:
		tile = "stone_dark"
	elif lum > 0.72:
		tile = "marble"
	return tile_index(tile)


## [colour, uv] of a block, wall or piece. Paint keeps the material's tile and says so with
## a negative brightness, so the shader takes only light and dark from the tile. The paint
## tool used to paint with material colours: those still look like that material.
static func look(mat: String, paint: Variant) -> Array:
	var css: String = Catalog.materials[mat].color
	if paint is String and is_hex(paint):
		var was: Variant = Catalog.materials.find_key(Catalog.materials.values().filter(
				func(m: Catalog.MaterialDef) -> bool: return m.color == paint.to_lower()).pop_front())
		if was == null:
			var own := tile_for_material(mat)
			return [color(paint), Vector2(own, -TILE_LUM[own])]
		mat = was
		css = paint
	var tile := tile_for_material(mat)
	return [color(css), Vector2(tile, TILE_LUM[tile])]


static func is_hex(css: String) -> bool:
	var digits := css.trim_prefix("#")
	return digits.length() == 6 and digits.is_valid_hex_number()


## The colour as the building shader expects it: hex channels as they are.
static func color(css: String, fallback := Color.WHITE) -> Color:
	return Color.html(css) if is_hex(css) else fallback
