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
		"forge": d("Forge and anvil", "floor", 4, 3, 2.2, 160, "#6a6a6a", {station = "blacksmith", open_segments = [2, 3, 4, 5], model = "furniture/forge", group = "Work"}),
		"doctorTable": d("Doctor's cot", "floor", 2, 4, 1.75, 120, "#e3dac6", {station = "doctor", open_segments = [2, 3, 4, 5], model = "furniture/doctorTable", group = "Work"}),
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
		"smithyBellows": d("Bellows", "floor", 3, 1, 1.02, 60, "#5c2a17", {model = "smithy/smithy-bellows", group = "Smithy"}),
		"templeAltar": d("Altar", "floor", 4, 3, 1.32, 180, "#5c5a55", {model = "temple/temple-altar", group = "Temple"}),
		"templeStatue": d("Guardian statue", "floor", 2, 2, 2.14, 250, "#5c5a55", {model = "temple/temple-statue", group = "Temple"}),
		"templeBrazier": d("Brazier", "floor", 2, 2, 1.21, 60, "#80592f", {model = "temple/temple-brazier", group = "Temple"}),
		"templeChest": d("Treasure chest", "floor", 3, 2, 0.88, 400, "#6f4a2c", {model = "temple/temple-chest", group = "Temple"}),
		"marketTankard": d("Tankard", "surface", 1, 1, 0.13, 3, "#80592f", {model = "market/market-tankard", group = "Market", pickupable = true}),
		"marketBottles": d("Bottles", "surface", 1, 1, 0.33, 9, "#1f4d2a", {model = "market/market-bottles", group = "Market", pickupable = true}),
		"marketStall": d("Market stall", "floor", 7, 4, 2.9, 120, "#8c1f1a", {model = "market/market-stall", group = "Market"}),
		"marketSign": d("Armaments sign", "wall", 1, 3, 0.5, 40, "#80592f", {model = "market/market-sign", group = "Market"}),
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
]
const TILE_LUM: Array[float] = [
	0.401, 0.352, 0.259, 0.321, 0.337, 0.229, 0.249, 0.288,
	0.338, 0.428, 0.614, 0.352, 0.332, 0.319, 0.318, 0.414,
	0.530, 0.323, 0.270, 0.264, 0.174, 0.244, 0.580, 0.673,
	0.863, 0.369, 0.301, 0.744, 0.295, 0.483, 0.239, 0.779,
]
const LOOK_TILE := {
	"planks": "wood_planks", "blocks": "stone_block", "brick": "brick", "plain": "plaster",
	"straw": "thatch", "marble": "marble", "metal": "iron_plate",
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
