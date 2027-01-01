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
	## What it is, one of BuilderUi.GROUPS.Furnish, and the set it belongs to, for the search.
	var group := ""
	var theme := "House"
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


## How well a furnishing answers the words typed: 0 not at all, else more for a match in
## its name. Every word must fit its name, id, group, theme, station or place.
static func fit(id: String, typed: String) -> int:
	var def := decor[id]
	return match_words(def.name, " ".join([id.capitalize(), def.group, def.theme, def.model.get_slice("/", 0), def.station, def.rule]), typed)


## The same for anything with a name and some words about it.
static func match_words(name: String, more: String, typed: String) -> int:
	name = name.to_lower()
	var about := name + " " + more.to_lower()
	var words := typed.to_lower().split(" ", false)
	for word in words:
		if not about.contains(word):
			return 0
	var whole := " ".join(words)
	return 4 if name == whole else 3 if name.begins_with(whole) else 2 if name.contains(whole) else 1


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
		"table": d("Dining table", "floor", 2, 2, 0.78, 40, "#8a6238", {station = "eat", open_segments = [1, 7], model = "furniture/table", group = "Tables & seats"}),
		"chair": d("Chair", "floor", 1, 1, 0.95, 20, "#7a5630", {model = "furniture/chair", group = "Tables & seats"}),
		"bed": d("Bed", "floor", 2, 4, 0.6, 90, "#7a4a5a", {station = "sleep", open_segments = [8, 9, 10, 11, 12, 13, 14, 15], model = "furniture/bed", group = "Beds & storage"}),
		"chest": d("Chest", "floor", 2, 1, 0.5, 35, "#6f4a2c", {model = "furniture/chest", group = "Beds & storage"}),
		"barrel": d("Barrel", "floor", 1, 1, 0.9, 15, "#8a6a4a", {model = "furniture/barrel", group = "Beds & storage"}),
		"bookshelf": d("Bookshelf", "floor", 2, 1, 1.9, 60, "#5d4028", {model = "furniture/bookshelf", group = "Beds & storage"}),
		"rug": d("Rug", "floor", 4, 3, 0.02, 30, "#8a3a3a", {model = "furniture/rug", flat = true, group = "Decor"}),
		"hearth": d("Hearth", "floor", 2, 2, 1.0, 80, "#6a6a6a", {model = "furniture/hearth", group = "Light & fire"}),
		"stove": d("Stove", "floor", 2, 2, 1.0, 85, "#4a4a52", {station = "cook", open_segments = [0, 1, 6, 7], model = "furniture/stove", group = "Kitchen & food"}),
		"storageShelf": d("Storage shelf", "floor", 2, 1, 1.9, 55, "#6b4e2e", {station = "storage", open_segments = [0, 1, 2, 3, 4, 5, 6, 7], model = "furniture/storageShelf", group = "Beds & storage"}),
		"workbench": d("Workbench", "floor", 3, 2, 0.9, 50, "#7d5c36", {model = "furniture/workbench", group = "Work"}),
		"fern": d("Potted fern", "floor", 1, 1, 0.9, 15, "#3f7a3a", {model = "furniture/fern", group = "Decor"}),
		"torch": d("Torch", "wall", 1, 1, 0.5, 5, "#c98a3a", {model = "furniture/torch", group = "Light & fire"}),
		"banner": d("Banner", "wall", 1, 1, 1.4, 25, "#8a2f3a", {model = "furniture/banner", group = "Decor"}),
		"painting": d("Painting", "wall", 1, 1, 0.6, 45, "#4a5a7a", {model = "furniture/painting", group = "Decor"}),
		"lantern": d("Lantern", "ceiling", 1, 1, 0.55, 20, "#c9a44a", {model = "furniture/lantern", group = "Light & fire"}),
		"candle": d("Candle", "surface", 1, 1, 0.2, 3, "#e8dcc0", {pickupable = true, model = "furniture/candle", group = "Light & fire"}),
		"mug": d("Mug", "surface", 1, 1, 0.12, 2, "#9a5a3a", {pickupable = true, model = "furniture/mug", group = "Kitchen & food"}),
		"books": d("Books", "surface", 1, 1, 0.15, 6, "#5a4a7a", {pickupable = true, model = "furniture/books", group = "Loot & books"}),
		"pot": d("Small plant", "surface", 1, 1, 0.3, 5, "#4a7a44", {pickupable = true, model = "furniture/pot", group = "Decor"}),
		"wallshelf": d("Wall shelf", "wall", 1, 1, 0.1, 20, "#7a5232", {model = "furniture/wallshelf", group = "Beds & storage"}),
		"chandelier": d("Chandelier", "ceiling", 2, 2, 0.7, 70, "#3d4047", {model = "furniture/chandelier", group = "Light & fire"}),
		# Work stations: open through the working day (segments 2-5).
		"well": d("Well", "floor", 2, 2, 1.47, 60, "#6f7a80", {model = "water/water-well", group = "Work", theme = "Water and salt"}),
		"saltPan": d("Salt pan", "floor", 2, 2, 0.14, 70, "#9aa0a6", {model = "salt/salt-pan", group = "Work", theme = "Water and salt"}),
		"forge": d("Forge and anvil", "floor", 4, 3, 2.2, 160, "#6a6a6a", {station = "blacksmith", open_segments = [2, 3, 4, 5], model = "furniture/forge", theme = "Stations", group = "Work"}),
		"doctorTable": d("Doctor's cot", "floor", 2, 4, 1.75, 120, "#e3dac6", {station = "doctor", open_segments = [2, 3, 4, 5], model = "furniture/doctorTable", theme = "Stations", group = "Beds & storage"}),
		# Plants, stations and props of tools/gen-kits.mjs (its --rows prints these lines).
		"bushRound": d("Round bush", "floor", 2, 2, 0.82, 12, "#4a8a42", {model = "plants/bushRound", theme = "Plants", group = "Plants"}),
		"bushBerry": d("Berry bush", "floor", 2, 2, 0.77, 15, "#4a8a42", {model = "plants/bushBerry", theme = "Plants", group = "Plants"}),
		"bushFlower": d("Flowering bush", "floor", 2, 2, 0.93, 18, "#4a8a42", {model = "plants/bushFlower", theme = "Plants", group = "Plants"}),
		"bushLarge": d("Large bush", "floor", 3, 3, 1.27, 22, "#4a8a42", {model = "plants/bushLarge", theme = "Plants", group = "Plants"}),
		"hedge": d("Hedge 1 m", "floor", 2, 1, 0.98, 14, "#4a8a42", {model = "plants/hedge", theme = "Plants", group = "Plants"}),
		"hedgeLong": d("Hedge 2 m", "floor", 4, 1, 0.98, 26, "#4a8a42", {model = "plants/hedgeLong", theme = "Plants", group = "Plants"}),
		"hedgeCorner": d("Hedge corner", "floor", 1, 1, 1.17, 10, "#4a8a42", {model = "plants/hedgeCorner", theme = "Plants", group = "Plants"}),
		"hedgeArch": d("Hedge arch", "floor", 4, 1, 2.58, 60, "#4a8a42", {model = "plants/hedgeArch", theme = "Plants", solids = [box(-1, 0, -0.25, -0.5, 2.6, 0.25), box(0.5, 0, -0.25, 1, 2.6, 0.25)], group = "Plants"}),
		"flowers": d("Flowers", "floor", 1, 1, 0.36, 6, "#4a8a42", {model = "plants/flowers", theme = "Plants", flat = true, group = "Plants"}),
		"flowerBed": d("Flower bed", "floor", 2, 2, 0.44, 20, "#4a8a42", {model = "plants/flowerBed", theme = "Plants", flat = true, group = "Plants"}),
		"tallGrass": d("Tall grass", "floor", 1, 1, 0.59, 3, "#4a8a42", {model = "plants/tallGrass", theme = "Plants", flat = true, group = "Plants"}),
		"reeds": d("Reeds", "floor", 1, 1, 1.37, 5, "#4a8a42", {model = "plants/reeds", theme = "Plants", flat = true, group = "Plants"}),
		"mushrooms": d("Mushrooms", "floor", 1, 1, 0.22, 6, "#4a8a42", {model = "plants/mushrooms", theme = "Plants", flat = true, group = "Plants"}),
		"glowMushrooms": d("Cave mushrooms", "floor", 1, 1, 0.38, 12, "#4a8a42", {model = "plants/glowMushrooms", theme = "Plants", flat = true, group = "Plants"}),
		"ivy": d("Ivy", "wall", 2, 1, 1.36, 10, "#4a8a42", {model = "plants/ivy", theme = "Plants", group = "Plants"}),
		"wheat": d("Wheat", "floor", 2, 2, 0.8, 8, "#4a8a42", {model = "plants/wheat", theme = "Plants", flat = true, group = "Farm & street"}),
		"cabbages": d("Cabbages", "floor", 2, 2, 0.22, 8, "#4a8a42", {model = "plants/cabbages", theme = "Plants", flat = true, group = "Farm & street"}),
		"pumpkins": d("Pumpkin patch", "floor", 2, 2, 0.34, 10, "#4a8a42", {model = "plants/pumpkins", theme = "Plants", group = "Farm & street"}),
		"stump": d("Tree stump", "floor", 2, 2, 0.37, 6, "#4a8a42", {model = "plants/stump", theme = "Plants", group = "Plants"}),
		"log": d("Fallen log", "floor", 4, 1, 0.58, 8, "#4a8a42", {model = "plants/log", theme = "Plants", group = "Plants"}),
		"oak": d("Oak tree", "floor", 2, 2, 4.56, 60, "#4a8a42", {model = "plants/oak", theme = "Plants", solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)], group = "Plants"}),
		"birch": d("Birch tree", "floor", 1, 1, 4.51, 50, "#4a8a42", {model = "plants/birch", theme = "Plants", solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)], group = "Plants"}),
		"pine": d("Pine tree", "floor", 1, 1, 4.4, 50, "#4a8a42", {model = "plants/pine", theme = "Plants", solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)], group = "Plants"}),
		"willow": d("Willow tree", "floor", 2, 2, 3.72, 70, "#4a8a42", {model = "plants/willow", theme = "Plants", solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)], group = "Plants"}),
		"deadTree": d("Dead tree", "floor", 1, 1, 3.65, 30, "#4a8a42", {model = "plants/deadTree", theme = "Plants", solids = [box(-0.2, 0, -0.2, 0.2, 2.2, 0.2)], group = "Plants"}),
		"sapling": d("Sapling", "floor", 1, 1, 1.46, 10, "#4a8a42", {model = "plants/sapling", theme = "Plants", group = "Plants"}),
		"planter": d("Planter box", "floor", 2, 1, 0.62, 18, "#4a8a42", {model = "plants/planter", theme = "Plants", group = "Plants"}),
		"loom": d("Loom", "floor", 3, 3, 1.5, 110, "#7d5c36", {model = "stations/loom", theme = "Stations", station = "weave", open_segments = [2, 3, 4, 5], group = "Work"}),
		"alchemyTable": d("Alchemy table", "floor", 3, 2, 1.26, 150, "#7d5c36", {model = "stations/alchemyTable", theme = "Stations", station = "alchemy", open_segments = [2, 3, 4, 5], group = "Work"}),
		"tanningRack": d("Tanning rack", "floor", 3, 3, 1.51, 70, "#7d5c36", {model = "stations/tanningRack", theme = "Stations", station = "tan", open_segments = [2, 3, 4, 5], group = "Work"}),
		"bakeOven": d("Bread oven", "floor", 4, 4, 2.2, 180, "#7d5c36", {model = "stations/bakeOven", theme = "Stations", station = "bake", open_segments = [2, 3, 4, 5], group = "Kitchen & food"}),
		"altar": d("Altar", "floor", 3, 2, 1.33, 200, "#7d5c36", {model = "stations/altar", theme = "Stations", station = "pray", open_segments = [0, 1, 2, 3, 4, 5, 6, 7], group = "Temple & tomb"}),
		"grindstone": d("Grindstone", "floor", 2, 3, 1.06, 80, "#7d5c36", {model = "stations/grindstone", theme = "Stations", station = "grind", open_segments = [2, 3, 4, 5], group = "Work"}),
		"carpenterBench": d("Carpenter's bench", "floor", 4, 3, 0.99, 100, "#7d5c36", {model = "stations/carpenterBench", theme = "Stations", station = "carpentry", open_segments = [2, 3, 4, 5], group = "Work"}),
		"potteryWheel": d("Potter's wheel", "floor", 2, 3, 0.88, 90, "#7d5c36", {model = "stations/potteryWheel", theme = "Stations", station = "pottery", open_segments = [2, 3, 4, 5], group = "Work"}),
		"scribeDesk": d("Scribe's desk", "floor", 3, 3, 1.41, 120, "#7d5c36", {model = "stations/scribeDesk", theme = "Stations", station = "scribe", open_segments = [2, 3, 4, 5], group = "Work"}),
		"butcherBlock": d("Butcher's block", "floor", 2, 2, 1.04, 85, "#7d5c36", {model = "stations/butcherBlock", theme = "Stations", station = "butcher", open_segments = [2, 3, 4, 5], group = "Kitchen & food"}),
		"cage": d("Cage", "floor", 2, 2, 1.9, 90, "#7a5232", {model = "props/cage", theme = "Dungeon", group = "Temple & tomb"}),
		"shackles": d("Shackles", "wall", 2, 1, 0.62, 20, "#7a5232", {model = "props/shackles", theme = "Dungeon", group = "Temple & tomb"}),
		"bones": d("Bones", "floor", 2, 2, 0.18, 5, "#7a5232", {model = "props/bones", theme = "Dungeon", flat = true, group = "Temple & tomb"}),
		"coffin": d("Coffin", "floor", 2, 4, 0.42, 60, "#7a5232", {model = "props/coffin", theme = "Dungeon", group = "Temple & tomb"}),
		"sarcophagus": d("Sarcophagus", "floor", 2, 4, 1.08, 180, "#7a5232", {model = "props/sarcophagus", theme = "Dungeon", group = "Temple & tomb"}),
		"urn": d("Urn", "floor", 1, 1, 0.6, 25, "#7a5232", {model = "props/urn", theme = "Dungeon", group = "Temple & tomb"}),
		"cobweb": d("Cobweb", "wall", 2, 1, 0.49, 2, "#7a5232", {model = "props/cobweb", theme = "Dungeon", group = "Temple & tomb"}),
		"brokenCrate": d("Broken crate", "floor", 2, 3, 0.54, 5, "#7a5232", {model = "props/brokenCrate", theme = "Dungeon", group = "Beds & storage"}),
		"brazier": d("Brazier", "floor", 2, 2, 0.98, 45, "#7a5232", {model = "props/brazier", theme = "Dungeon", group = "Light & fire"}),
		"gargoyle": d("Gargoyle", "floor", 3, 2, 1.26, 120, "#7a5232", {model = "props/gargoyle", theme = "Dungeon", group = "Temple & tomb"}),
		"cart": d("Cart", "floor", 3, 6, 1.13, 120, "#7a5232", {model = "props/cart", theme = "Yard", group = "Farm & street"}),
		"signpost": d("Signpost", "floor", 1, 1, 2.1, 20, "#7a5232", {model = "props/signpost", theme = "Yard", solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)], group = "Farm & street"}),
		"waterTrough": d("Water trough", "floor", 4, 2, 0.55, 35, "#7a5232", {model = "props/waterTrough", theme = "Yard", group = "Farm & street"}),
		"hayBale": d("Hay bale", "floor", 2, 2, 0.57, 8, "#7a5232", {model = "props/hayBale", theme = "Yard", group = "Farm & street"}),
		"hayStack": d("Hay stack", "floor", 3, 3, 1.74, 15, "#7a5232", {model = "props/hayStack", theme = "Yard", group = "Farm & street"}),
		"woodpile": d("Woodpile", "floor", 3, 1, 0.81, 12, "#7a5232", {model = "props/woodpile", theme = "Yard", group = "Farm & street"}),
		"streetLamp": d("Street lamp", "floor", 1, 1, 2.64, 60, "#7a5232", {model = "props/streetLamp", theme = "Yard", solids = [box(-0.15, 0, -0.15, 0.15, 2.6, 0.15)], group = "Light & fire"}),
		"beehive": d("Beehive", "floor", 2, 2, 1.02, 40, "#7a5232", {model = "props/beehive", theme = "Yard", group = "Farm & street"}),
		"scarecrow": d("Scarecrow", "floor", 1, 1, 2.1, 25, "#7a5232", {model = "props/scarecrow", theme = "Yard", solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)], group = "Farm & street"}),
		"trainingDummy": d("Training dummy", "floor", 2, 2, 1.9, 45, "#7a5232", {model = "props/trainingDummy", theme = "Yard", group = "Weapons & armor"}),
		"archeryTarget": d("Archery target", "floor", 2, 2, 1.46, 40, "#7a5232", {model = "props/archeryTarget", theme = "Yard", group = "Weapons & armor"}),
		"potRack": d("Pots and pans", "wall", 2, 1, 0.58, 30, "#7a5232", {model = "props/potRack", theme = "Props", group = "Kitchen & food"}),
		"bread": d("Bread", "surface", 1, 1, 0.11, 3, "#7a5232", {model = "props/bread", theme = "Props", pickupable = true, group = "Kitchen & food"}),
		"cheese": d("Cheese", "surface", 1, 1, 0.11, 4, "#7a5232", {model = "props/cheese", theme = "Props", pickupable = true, group = "Kitchen & food"}),
		"hangingMeat": d("Hanging meat", "ceiling", 2, 1, 0.9, 15, "#7a5232", {model = "props/hangingMeat", theme = "Props", group = "Kitchen & food"}),
		"herbs": d("Drying herbs", "ceiling", 2, 1, 0.42, 8, "#7a5232", {model = "props/herbs", theme = "Props", group = "Kitchen & food"}),
		"sack": d("Sack", "floor", 1, 1, 0.6, 6, "#7a5232", {model = "props/sack", theme = "Props", group = "Beds & storage"}),
		"sackPile": d("Sack pile", "floor", 2, 2, 0.55, 18, "#7a5232", {model = "props/sackPile", theme = "Props", group = "Beds & storage"}),
		"basket": d("Basket", "floor", 1, 1, 0.43, 8, "#7a5232", {model = "props/basket", theme = "Props", group = "Beds & storage"}),
		"bottles": d("Bottles", "surface", 1, 1, 0.27, 6, "#7a5232", {model = "props/bottles", theme = "Props", pickupable = true, group = "Kitchen & food"}),
		"wardrobe": d("Wardrobe", "floor", 3, 2, 2.03, 110, "#7a5232", {model = "props/wardrobe", theme = "Props", group = "Beds & storage"}),
		"mirror": d("Mirror", "wall", 1, 1, 0.89, 50, "#7a5232", {model = "props/mirror", theme = "Props", group = "Decor"}),
		"washbasin": d("Washstand", "floor", 2, 1, 1, 45, "#7a5232", {model = "props/washbasin", theme = "Props", group = "Beds & storage"}),
		"curtains": d("Curtains", "wall", 3, 1, 1.54, 35, "#7a5232", {model = "props/curtains", theme = "Props", group = "Decor"}),
		"tapestry": d("Tapestry", "wall", 3, 1, 1.62, 80, "#7a5232", {model = "props/tapestry", theme = "Props", group = "Decor"}),
		"throne": d("Throne", "floor", 2, 2, 2.2, 400, "#7a5232", {model = "props/throne", theme = "Props", group = "Tables & seats"}),
		"clock": d("Tall clock", "floor", 1, 1, 1.86, 150, "#7a5232", {model = "props/clock", theme = "Props", group = "Decor"}),
		"foldingScreen": d("Folding screen", "floor", 4, 1, 1.75, 70, "#7a5232", {model = "props/foldingScreen", theme = "Props", group = "Beds & storage"}),
		"scrolls": d("Scrolls", "surface", 1, 1, 0.12, 8, "#7a5232", {model = "props/scrolls", theme = "Props", pickupable = true, group = "Loot & books"}),
		"openBook": d("Open book", "surface", 1, 1, 0.06, 12, "#7a5232", {model = "props/openBook", theme = "Props", pickupable = true, group = "Loot & books"}),
		"globe": d("Globe", "floor", 2, 2, 1.29, 90, "#7a5232", {model = "props/globe", theme = "Props", group = "Decor"}),
		"potions": d("Potions", "surface", 1, 1, 0.2, 30, "#7a5232", {model = "props/potions", theme = "Props", pickupable = true, group = "Loot & books"}),
		"crystalBall": d("Crystal ball", "surface", 1, 1, 0.31, 120, "#7a5232", {model = "props/crystalBall", theme = "Props", pickupable = true, group = "Loot & books"}),
		"skull": d("Skull", "surface", 1, 1, 0.21, 10, "#7a5232", {model = "props/skull", theme = "Props", pickupable = true, group = "Loot & books"}),
		"ritualCircle": d("Ritual circle", "floor", 4, 4, 0.15, 60, "#7a5232", {model = "props/ritualCircle", theme = "Props", flat = true, group = "Temple & tomb"}),
		"telescope": d("Telescope", "floor", 2, 2, 1.71, 130, "#7a5232", {model = "props/telescope", theme = "Props", group = "Decor"}),
		"toolRack": d("Tool rack", "wall", 3, 1, 0.93, 35, "#7a5232", {model = "props/toolRack", theme = "Props", group = "Work"}),
		"bellows": d("Bellows", "floor", 2, 3, 1.12, 40, "#7a5232", {model = "props/bellows", theme = "Props", group = "Work"}),
		"quenchBucket": d("Water bucket", "floor", 1, 1, 0.51, 10, "#7a5232", {model = "props/quenchBucket", theme = "Props", group = "Work"}),
		"ingots": d("Ingots", "surface", 1, 1, 0.1, 40, "#7a5232", {model = "props/ingots", theme = "Props", pickupable = true, group = "Loot & books"}),
		"coalPile": d("Coal pile", "floor", 2, 3, 0.61, 8, "#7a5232", {model = "props/coalPile", theme = "Props", group = "Work"}),
		"scaffolding": d("Scaffolding", "floor", 4, 2, 2.9, 50, "#7a5232", {model = "props/scaffolding", theme = "Props", solids = [box(-1, 1.9, -0.5, 1, 2, 0.5)], group = "Building parts"}),
		"pew": d("Pew", "floor", 4, 1, 1.08, 45, "#7a5232", {model = "props/pew", theme = "Props", group = "Tables & seats"}),
		"candelabra": d("Candelabra", "floor", 2, 2, 1.59, 55, "#7a5232", {model = "props/candelabra", theme = "Props", group = "Light & fire"}),
		"statue": d("Statue", "floor", 2, 2, 2.75, 220, "#7a5232", {model = "props/statue", theme = "Props", group = "Decor"}),
		"offeringBowl": d("Offering bowl", "floor", 2, 2, 0.91, 35, "#7a5232", {model = "props/offeringBowl", theme = "Props", group = "Temple & tomb"}),
		"stainedGlass": d("Stained glass", "wall", 2, 1, 1.97, 140, "#7a5232", {model = "props/stainedGlass", theme = "Props", group = "Decor"}),
		"bell": d("Bell", "ceiling", 2, 2, 1.5, 100, "#7a5232", {model = "props/bell", theme = "Props", group = "Temple & tomb"}),
		"coinPouch": d("Coin pouch", "surface", 1, 1, 0.17, 50, "#7a5232", {model = "props/coinPouch", pickupable = true, theme = "Loot", group = "Loot & books"}),
		"gems": d("Gems", "surface", 1, 1, 0.11, 150, "#7a5232", {model = "props/gems", pickupable = true, theme = "Loot", group = "Loot & books"}),
		"goblet": d("Goblet", "surface", 1, 1, 0.2, 60, "#7a5232", {model = "props/goblet", pickupable = true, theme = "Loot", group = "Loot & books"}),
		"crown": d("Crown", "surface", 1, 1, 0.13, 300, "#7a5232", {model = "props/crown", pickupable = true, theme = "Loot", group = "Loot & books"}),
		"treasureMap": d("Map", "surface", 1, 1, 0.03, 40, "#7a5232", {model = "props/treasureMap", pickupable = true, theme = "Loot", group = "Loot & books"}),
		"keys": d("Keys", "surface", 1, 1, 0.02, 20, "#7a5232", {model = "props/keys", pickupable = true, theme = "Loot", group = "Loot & books"}),
		# Kits from the web version, same ids and sizes, so its saves load here.
		# Dungeon: KayKit Dungeon Remastered 1.0 (CC0), drawn at half size.
		"propChest": d("Dungeon chest", "floor", 2, 2, 0.65, 60, "#7a5232", {model = "dungeon/kaykit-chest", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propBarrel": d("Dungeon barrel", "floor", 1, 1, 0.51, 15, "#7a5232", {model = "dungeon/kaykit-barrel_small", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propCrate": d("Dungeon crate", "floor", 2, 2, 0.75, 20, "#7a5232", {model = "dungeon/kaykit-box_large", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propTrunk": d("Dungeon trunk", "floor", 1, 1, 0.36, 25, "#7a5232", {model = "dungeon/kaykit-trunk_medium_B", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propTableLong": d("Long table", "floor", 2, 4, 0.5, 50, "#7a5232", {station = "eat", open_segments = [1, 7], model = "dungeon/kaykit-table_long", theme = "Dungeon", scale = 0.5, group = "Tables & seats"}),
		"propChair": d("Dungeon chair", "floor", 1, 1, 0.61, 20, "#7a5232", {model = "dungeon/kaykit-chair", theme = "Dungeon", scale = 0.5, group = "Tables & seats"}),
		"propShelf": d("Dungeon shelf", "wall", 2, 1, 0.23, 30, "#7a5232", {model = "dungeon/kaykit-shelf_large", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propBed": d("Dungeon bed", "floor", 3, 4, 0.85, 90, "#7a5232", {station = "sleep", open_segments = [8, 9, 10, 11, 12, 13, 14, 15], model = "dungeon/kaykit-bed_decorated", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propKeg": d("Dungeon keg", "floor", 2, 2, 1.03, 35, "#7a5232", {model = "dungeon/kaykit-keg", theme = "Dungeon", scale = 0.5, group = "Beds & storage"}),
		"propCoinStack": d("Coin stack", "floor", 2, 2, 0.58, 200, "#7a5232", {model = "dungeon/kaykit-coin_stack_large", theme = "Dungeon", scale = 0.5, group = "Loot & books"}),
		"propStool": d("Dungeon stool", "floor", 1, 1, 0.25, 10, "#7a5232", {model = "dungeon/kaykit-stool", theme = "Dungeon", scale = 0.5, group = "Tables & seats"}),
		"propCandles": d("Triple candles", "floor", 1, 1, 0.44, 8, "#7a5232", {model = "dungeon/kaykit-candle_triple", theme = "Dungeon", scale = 0.5, group = "Light & fire"}),
		# Tavern and cave: this project's own generated kits.
		"tavernRoundTable": d("Round table", "floor", 3, 3, 0.92, 40, "#7d5a34", {station = "eat", open_segments = [1, 7], model = "tavern/tavern-round-table", theme = "Tavern", group = "Tables & seats"}),
		"tavernLongTable": d("Long table", "floor", 5, 2, 0.93, 55, "#7d5a34", {station = "eat", open_segments = [1, 7], model = "tavern/tavern-long-table", theme = "Tavern", group = "Tables & seats"}),
		"tavernBench": d("Bench", "floor", 4, 1, 0.51, 25, "#7d5a34", {model = "tavern/tavern-bench", theme = "Tavern", group = "Tables & seats"}),
		"tavernStool": d("Stool", "floor", 1, 1, 0.53, 12, "#7d5a34", {model = "tavern/tavern-stool", theme = "Tavern", group = "Tables & seats"}),
		"tavernBarCounter": d("Curved bar counter", "floor", 9, 4, 1.42, 220, "#7d5a34", {model = "tavern/tavern-bar-counter", theme = "Tavern", group = "Tables & seats"}),
		"tavernBarrelShelf": d("Barrel shelf", "floor", 6, 2, 2.21, 180, "#7d5a34", {model = "tavern/tavern-barrel-shelf", theme = "Tavern", group = "Beds & storage"}),
		"tavernBarrel": d("Barrel", "floor", 2, 2, 0.87, 30, "#7d5a34", {model = "tavern/tavern-barrel", theme = "Tavern", group = "Beds & storage"}),
		"tavernBarrelStack": d("Barrel stack", "floor", 4, 3, 1.67, 90, "#7d5a34", {model = "tavern/tavern-barrel-stack", theme = "Tavern", group = "Beds & storage"}),
		"tavernCauldron": d("Cauldron", "floor", 3, 3, 1.53, 140, "#7d5a34", {station = "cook", open_segments = [0, 1, 6, 7], model = "tavern/tavern-cauldron", theme = "Tavern", group = "Kitchen & food"}),
		"tavernFireplace": d("Fireplace", "floor", 5, 3, 2.79, 260, "#7d5a34", {model = "tavern/tavern-fireplace", theme = "Tavern", group = "Light & fire"}),
		"tavernDragonHead": d("Dragon-head fireplace", "floor", 6, 5, 3.43, 600, "#7d5a34", {model = "tavern/tavern-dragon-head", theme = "Tavern", group = "Light & fire"}),
		"tavernRailing": d("Balcony railing", "floor", 6, 1, 1.26, 70, "#7d5a34", {model = "tavern/tavern-railing", theme = "Tavern", group = "Building parts"}),
		"tavernStairs": d("Tavern stairs", "floor", 4, 6, 2.68, 160, "#7d5a34", {model = "tavern/tavern-stairs", theme = "Tavern", solids = stair_boxes(), group = "Building parts"}),
		"tavernNoticeBoard": d("Notice board", "floor", 4, 1, 2.09, 45, "#7d5a34", {model = "tavern/tavern-notice-board", theme = "Tavern", group = "Farm & street"}),
		"tavernLantern": d("Lantern post", "floor", 2, 2, 2.24, 35, "#7d5a34", {model = "tavern/tavern-lantern", theme = "Tavern", group = "Light & fire"}),
		"tavernTabletopSet": d("Mugs + plates", "floor", 2, 2, 0.35, 10, "#7d5a34", {model = "tavern/tavern-tabletop-set", theme = "Tavern", flat = true, group = "Kitchen & food"}),
		"tavernPlankFloor": d("Wood plank floor", "floor", 8, 8, 0.1, 30, "#7d5a34", {model = "tavern/tavern-plank-floor", theme = "Tavern", flat = true, group = "Building parts"}),
		"tavernStoneFloor": d("Stone tile floor", "floor", 8, 8, 0.1, 35, "#7d5a34", {model = "tavern/tavern-stone-floor", theme = "Tavern", flat = true, group = "Building parts"}),
		"caveFacade": d("Cave facade", "floor", 19, 5, 5.0, 300, "#527a3e", {model = "cave/cave-facade", theme = "Cave", solids = [box(-4.75, 0, -1.1, -2.2, 5.6, 1.1), box(2.2, 0, -1.1, 4.75, 5.6, 1.1), box(-2.2, 4, -1.1, 2.2, 5.6, 1.1)], group = "Building parts"}),
		"caveTunnel": d("Cave tunnel", "floor", 9, 14, 4.6, 200, "#527a3e", {model = "cave/cave-tunnel", theme = "Cave", solids = [box(-2.3, 0, -3.5, -2, 4.8, 3.5), box(2, 0, -3.5, 2.3, 4.8, 3.5), box(-2, 0, -3.5, 2, 4.8, -3.3), box(-2, 4, -3.5, 2, 4.8, 3.5)], group = "Building parts"}),
		"caveVines": d("Vine curtain", "floor", 17, 1, 5.5, 60, "#527a3e", {model = "cave/vine-curtain", theme = "Cave", flat = true, group = "Plants"}),
		"fernCluster": d("Fern cluster", "floor", 4, 4, 0.95, 20, "#527a3e", {model = "cave/fern-cluster", theme = "Cave", group = "Plants"}),
		"mossBoulder": d("Moss boulder", "floor", 3, 2, 0.85, 30, "#527a3e", {model = "cave/moss-boulder", theme = "Cave", group = "Building parts"}),
		# Armory, smithy, temple and market: modelled in Marmor, see tools/gen-marmor-props.mjs.
		"armoryLongsword": d("Longsword", "wall", 1, 1, 1.12, 60, "#6f747c", {model = "armory/armory-longsword", theme = "Armory", group = "Weapons & armor"}),
		"armoryDaggers": d("Crossed daggers", "wall", 1, 1, 0.4, 30, "#6f747c", {model = "armory/armory-daggers", theme = "Armory", group = "Weapons & armor"}),
		"armorySpear": d("Spear", "wall", 4, 1, 0.09, 35, "#6f747c", {model = "armory/armory-spear", theme = "Armory", group = "Weapons & armor"}),
		"armoryAxe": d("Axe", "wall", 1, 1, 0.73, 40, "#6f747c", {model = "armory/armory-axe", theme = "Armory", group = "Weapons & armor"}),
		"armoryStaff": d("Carved staff", "wall", 1, 1, 1.8, 45, "#6f747c", {model = "armory/armory-staff", theme = "Armory", group = "Weapons & armor"}),
		"armoryShield": d("Shield", "wall", 1, 1, 0.8, 45, "#6f747c", {model = "armory/armory-shield", theme = "Armory", group = "Weapons & armor"}),
		"armoryBow": d("Bow", "wall", 1, 1, 1.36, 40, "#6f747c", {model = "armory/armory-bow", theme = "Armory", group = "Weapons & armor"}),
		"armoryWarhammer": d("Spiked warhammer", "wall", 1, 1, 1.62, 90, "#6f747c", {model = "armory/armory-warhammer", theme = "Armory", group = "Weapons & armor"}),
		"armoryRack": d("Weapon rack", "floor", 3, 1, 2.15, 220, "#5c4026", {model = "armory/armory-rack", theme = "Armory", group = "Weapons & armor"}),
		"armoryArmorRack": d("Armor rack", "floor", 4, 2, 2.05, 480, "#5c4026", {model = "armory/armory-armor-rack", theme = "Armory", group = "Weapons & armor"}),
		"armoryPlate": d("Plate armor", "floor", 2, 2, 2.0, 300, "#6b7078", {model = "armory/armory-plate", theme = "Armory", group = "Weapons & armor"}),
		"armoryMace": d("Flanged mace", "wall", 1, 1, 0.8, 45, "#6f747c", {model = "armory/armory-mace", theme = "Armory", group = "Weapons & armor"}),
		"armoryHalberd": d("Halberd", "wall", 5, 1, 0.43, 70, "#6f747c", {model = "armory/armory-halberd", theme = "Armory", group = "Weapons & armor"}),
		"armoryCrossbow": d("Crossbow", "wall", 2, 1, 0.93, 80, "#6f4a2c", {model = "armory/armory-crossbow", theme = "Armory", group = "Weapons & armor"}),
		"armoryPistol": d("Flintlock pistol", "wall", 1, 1, 0.15, 120, "#6f4a2c", {model = "armory/armory-pistol", theme = "Armory", group = "Weapons & armor"}),
		"armoryHammer": d("Smith's hammer", "wall", 1, 1, 0.34, 15, "#6f747c", {model = "armory/armory-hammer", theme = "Armory", group = "Weapons & armor"}),
		"armoryRoundShield": d("Round shield", "wall", 2, 1, 0.75, 40, "#80592f", {model = "armory/armory-round-shield", theme = "Armory", group = "Weapons & armor"}),
		"armoryKiteShield": d("Kite shield", "wall", 2, 1, 1.13, 55, "#1f2f66", {model = "armory/armory-kite-shield", theme = "Armory", group = "Weapons & armor"}),
		"armoryLeather": d("Leather armor", "floor", 2, 2, 1.99, 150, "#5c2a17", {model = "armory/armory-leather", theme = "Armory", group = "Weapons & armor"}),
		"armoryHelmet": d("Helmet", "surface", 1, 1, 0.34, 40, "#6b7078", {model = "armory/armory-helmet", theme = "Armory", pickupable = true, group = "Weapons & armor"}),
		"smithyForge": d("Hooded forge", "floor", 3, 2, 2.5, 200, "#5c5a55", {model = "smithy/smithy-forge", theme = "Smithy", group = "Work"}),
		"smithyAnvil": d("Anvil", "floor", 2, 1, 0.9, 90, "#4a4e55", {model = "smithy/smithy-anvil", theme = "Smithy", group = "Work"}),
		"templeChest": d("Treasure chest", "floor", 3, 2, 0.88, 400, "#6f4a2c", {model = "temple/temple-chest", theme = "Loot", group = "Loot & books"}),
		"marketTankard": d("Tankard", "surface", 1, 1, 0.13, 3, "#80592f", {model = "market/market-tankard", theme = "Market", pickupable = true, group = "Kitchen & food"}),
		"marketStall": d("Market stall", "floor", 7, 4, 2.9, 120, "#8c1f1a", {model = "market/market-stall", theme = "Market", group = "Farm & street"}),
		"marketSign": d("Armaments sign", "wall", 1, 3, 0.5, 40, "#80592f", {model = "market/market-sign", theme = "Market", group = "Farm & street"}),
		"hourglass": d("Hourglass", "surface", 1, 1, 0.3, 30, "#8fb0bd", {pickupable = true, model = "market/market-hourglass", theme = "Props", group = "Loot & books"}),
		"copperStill": d("Copper still", "floor", 2, 2, 1.16, 140, "#a9683a", {model = "market/market-copper-still", theme = "Tavern", group = "Kitchen & food"}),
		"marketFireBasket": d("Fire basket", "floor", 1, 1, 0.74, 35, "#4a4e55", {model = "market/market-fire-basket", theme = "Market", group = "Light & fire"}),
		# Ruins: the temple pieces of Delver's first chapter and its second floor.
		"ruinArch": d("Ruin arch", "floor", 8, 2, 3.37, 90, "#8a8568", {model = "ruin/ruin-arch", theme = "Ruin", solids = [box(-1.92, 0, -0.5, -1.05, 3.37, 0.5), box(1.05, 0, -0.5, 1.92, 3.37, 0.5), box(-1.05, 2.7, -0.5, 1.05, 3.37, 0.5)], group = "Building parts"}),
		"ruinColumn": d("Ruin column", "floor", 2, 2, 3.04, 40, "#8a8568", {model = "ruin/ruin-column", theme = "Ruin", group = "Building parts"}),
		"ruinColumnBroken": d("Fallen column", "floor", 4, 2, 1.24, 15, "#8a8568", {model = "ruin/ruin-column-broken", theme = "Ruin", group = "Building parts"}),
		"ruinDais": d("Stone dais", "floor", 8, 8, 0.44, 80, "#8a8568", {model = "ruin/ruin-dais", theme = "Ruin", group = "Temple & tomb"}),
		"ruinPedestal": d("Pedestal", "floor", 2, 2, 0.96, 30, "#8a8568", {model = "ruin/ruin-pedestal", theme = "Ruin", group = "Temple & tomb"}),
		"ruinTealPool": d("Glowing pool", "floor", 6, 6, 0.2, 120, "#3a9c86", {model = "ruin/ruin-teal-pool", theme = "Ruin", group = "Temple & tomb"}),
		"ruinGolem": d("Stone golem", "floor", 7, 3, 3.29, 500, "#7c8a78", {model = "ruin/golem", theme = "Ruin", group = "Temple & tomb"}),
		"ruinSentinel": d("Sentinel statue", "floor", 3, 1, 1.72, 250, "#7c8a78", {model = "ruin/sentinel", theme = "Ruin", group = "Temple & tomb"}),
		"ruinSentinelBrute": d("Brute statue", "floor", 4, 2, 2.25, 320, "#7c8a78", {model = "ruin/sentinel-brute", theme = "Ruin", group = "Temple & tomb"}),
		"ruinArtifact": d("Glowing artifact", "surface", 1, 1, 0.58, 900, "#58c8a8", {model = "ruin/artifact", theme = "Loot", pickupable = true, group = "Loot & books"}),
		"goldPile": d("Gold pile", "floor", 4, 4, 0.57, 600, "#c89a30", {model = "ruin/gold-small", theme = "Loot", group = "Loot & books"}),
		"goldHoard": d("Gold hoard", "floor", 8, 8, 1.37, 2000, "#c89a30", {model = "ruin/gold-large", theme = "Loot", group = "Loot & books"}),
		"grappleHook": d("Grappling hook", "floor", 3, 2, 0.79, 60, "#6b7078", {model = "ruin/grapple", theme = "Props", group = "Work"}),
		"ropeCoil": d("Rope coil", "floor", 3, 2, 0.32, 12, "#a08254", {model = "ruin/rope-coil", theme = "Props", group = "Work"}),
		# Training yard and the smallest cabinet.
		"stoneArch": d("Castle arch", "floor", 16, 3, 9.0, 350, "#77746c", {model = "training/stone-arch", theme = "Yard", solids = [box(-4, 0, -0.6, -3.2, 9, 0.6), box(3.2, 0, -0.6, 4, 9, 0.6), box(-3.2, 6.9, -0.6, 3.2, 9, 0.6)], group = "Building parts"}),
		"timberTower": d("Timber tower", "floor", 33, 15, 15.2, 900, "#6f4a2c", {model = "training/timber-tower", theme = "Yard", solids = [box(-3.4, 0, -3.3, 2.9, 12, 3.3), box(-4, 11.9, -3.7, 3.4, 15.2, 3.7)], group = "Whole buildings"}),
		"targetTree": d("Target tree", "floor", 5, 1, 3.13, 60, "#6f4a2c", {model = "training/target-tree", theme = "Yard", group = "Farm & street"}),
		"smallCabinet": d("Small cabinet", "floor", 2, 2, 1.0, 40, "#8a5f3a", {model = "furniture/smallCabinet", theme = "Furniture", group = "Beds & storage"}),
		# Town: KayKit Medieval Hexagon Pack 1.0 (CC0). The houses are closed shells.
		"townHouseA": d("Town house", "floor", 11, 12, 6.51, 700, "#8f4a3a", {model = "town/house-a", theme = "Town", group = "Whole buildings"}),
		"townHouseB": d("Tall town house", "floor", 12, 16, 8.96, 900, "#8f4a3a", {model = "town/house-b", theme = "Town", group = "Whole buildings"}),
		"townBlacksmith": d("Blacksmith", "floor", 18, 18, 6.86, 1100, "#77746c", {model = "town/blacksmith", theme = "Town", group = "Whole buildings"}),
		"townTavern": d("Town tavern", "floor", 17, 19, 9.78, 1200, "#8f4a3a", {model = "town/tavern", theme = "Town", group = "Whole buildings"}),
		"townChurch": d("Church", "floor", 21, 23, 16.45, 1600, "#77746c", {model = "town/church", theme = "Town", group = "Whole buildings"}),
		"townMarket": d("Market hall", "floor", 22, 16, 5.86, 1100, "#8f4a3a", {model = "town/market", theme = "Town", group = "Whole buildings"}),
		"townLumbermill": d("Lumber mill", "floor", 17, 15, 10.23, 1100, "#8a5f3a", {model = "town/lumbermill", theme = "Town", group = "Whole buildings"}),
		"townMine": d("Mine entrance", "floor", 20, 23, 6.82, 900, "#77746c", {model = "town/mine", theme = "Town", group = "Whole buildings"}),
		"townTower": d("Watch tower", "floor", 14, 16, 15.34, 1300, "#77746c", {model = "town/tower", theme = "Town", group = "Whole buildings"}),
		"townWindmill": d("Windmill", "floor", 21, 15, 13.12, 1300, "#8a5f3a", {model = "town/windmill", theme = "Town", group = "Whole buildings"}),
		"townRuin": d("Ruined house", "floor", 25, 21, 7.84, 300, "#77746c", {model = "town/ruined-house", theme = "Town", group = "Whole buildings"}),
		"townTent": d("Tent", "floor", 6, 6, 3.1, 60, "#b89a6a", {model = "town/tent", theme = "Town", group = "Whole buildings"}),
		"townWall": d("Town wall", "floor", 20, 8, 5.5, 250, "#77746c", {model = "town/town-wall", theme = "Town", group = "Building parts"}),
		"townFence": d("Plank fence", "floor", 1, 6, 1.3, 20, "#8a5f3a", {model = "town/fence", theme = "Town", group = "Farm & street"}),
		"townStoneFence": d("Stone fence", "floor", 2, 9, 0.88, 35, "#77746c", {model = "town/stone-fence", theme = "Town", group = "Farm & street"}),
		"townWheelbarrow": d("Wheelbarrow", "floor", 3, 5, 0.94, 30, "#8a5f3a", {model = "town/wheelbarrow", theme = "Town", group = "Farm & street"}),
		"townGoods": d("Market goods", "floor", 4, 2, 0.99, 50, "#8a5f3a", {model = "town/goods", theme = "Town", group = "Farm & street"}),
		"townLongCrate": d("Long crate", "floor", 4, 2, 0.75, 20, "#8a5f3a", {model = "town/long-crate", theme = "Town", group = "Beds & storage"}),
		"townLumber": d("Lumber pile", "floor", 7, 4, 1.05, 25, "#8a5f3a", {model = "town/lumber", theme = "Town", group = "Farm & street"}),
		"townStones": d("Cut stones", "floor", 4, 4, 1.4, 20, "#77746c", {model = "town/stones", theme = "Town", group = "Farm & street"}),
		"townRockA": d("Round rock", "floor", 6, 6, 1.56, 15, "#77746c", {model = "town/rock-a", theme = "Town", group = "Building parts"}),
		"townRockB": d("Long rock", "floor", 9, 7, 1.75, 20, "#77746c", {model = "town/rock-b", theme = "Town", group = "Building parts"}),
		"townRockC": d("Small rock", "floor", 4, 4, 1.14, 8, "#77746c", {model = "town/rock-c", theme = "Town", group = "Building parts"}),
		"townLilyPad": d("Lily pad", "floor", 3, 3, 0.1, 3, "#527a3e", {model = "town/lily-pad", theme = "Town", flat = true, group = "Plants"}),
		# Parked vehicles: Delver's own, in one piece. They do not drive.
		"parkedJeep": d("Parked steam jeep", "floor", 6, 10, 2.84, 1500, "#8a5f3a", {model = "vehicles/parked-jeep", theme = "Yard", group = "Farm & street"}),
		"parkedSteamWagon": d("Parked steam wagon", "floor", 4, 12, 2.79, 1200, "#1f5a38", {model = "vehicles/parked-steam-wagon", theme = "Yard", group = "Farm & street"}),
		"parkedMotorcycle": d("Parked motorcycle", "floor", 2, 5, 1.02, 700, "#6b2a20", {model = "vehicles/parked-motorcycle", theme = "Yard", group = "Farm & street"}),
		"armoryFoil": d("Fencing foil", "wall", 1, 1, 1.12, 80, "#6f747c", {model = "armory/armory-foil", theme = "Armory", group = "Weapons & armor"}),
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
