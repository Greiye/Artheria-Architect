## The piece rule: a Furnish piece is made of boxes (12 triangles) and 8-sided cylinders (16, or 28
## with both ends), like Valheim's build pieces, and how many triangles it may have goes by its
## size, so that small things don't pack detail into a few pixels. tools/gen-primitive-kits.mjs
## builds pieces this way; tests/material_tests.gd holds every model to the numbers.
class_name PieceRule

const SMALL := 0.5  ## metres: below this a piece may have 40 triangles
const MEDIUM := 2.0  ## up to this 120, above it 240
const THIN := 0.05  ## no part is thinner; finer detail belongs in the texture
const HIDE_SMALL := 40.0  ## metres: from here on small pieces aren't drawn
const HIDE_MEDIUM := 100.0

## Made before the rule and over it. Take a name out when its model is rebuilt; none may be added.
const OLDER: Array[String] = [
	"armory/armory-armor-rack", "armory/armory-axe", "armory/armory-bow", "armory/armory-crossbow", "armory/armory-daggers",
	"armory/armory-foil", "armory/armory-halberd", "armory/armory-hammer", "armory/armory-helmet", "armory/armory-kite-shield",
	"armory/armory-leather", "armory/armory-longsword", "armory/armory-mace", "armory/armory-pistol", "armory/armory-plate",
	"armory/armory-rack", "armory/armory-round-shield", "armory/armory-shield", "armory/armory-spear", "armory/armory-staff",
	"armory/armory-warhammer", "cave/cave-facade", "cave/vine-curtain", "dungeon/kaykit-barrel_small", "dungeon/kaykit-bed_decorated",
	"dungeon/kaykit-box_large", "dungeon/kaykit-candle_triple", "dungeon/kaykit-chair", "dungeon/kaykit-chest", "dungeon/kaykit-coin_stack_large",
	"dungeon/kaykit-keg", "dungeon/kaykit-stool", "dungeon/kaykit-table_long", "dungeon/kaykit-trunk_medium_B", "furniture/banner",
	"furniture/barrel", "furniture/bed", "furniture/bookshelf", "furniture/candle", "furniture/chandelier",
	"furniture/doctorTable", "furniture/fern", "furniture/forge", "furniture/hearth", "furniture/lantern",
	"furniture/mug", "furniture/pot", "furniture/rug", "furniture/smallCabinet", "furniture/storageShelf",
	"furniture/stove", "furniture/torch", "furniture/wallshelf", "furniture/workbench", "market/market-copper-still",
	"market/market-fire-basket", "market/market-hourglass", "market/market-sign", "market/market-stall", "market/market-tankard",
	"plants/bushBerry", "plants/bushFlower", "plants/cabbages", "plants/flowerBed", "plants/flowers",
	"plants/glowMushrooms", "plants/mushrooms", "plants/planter", "plants/pumpkins", "plants/reeds",
	"plants/wheat", "props/archeryTarget", "props/basket", "props/beehive", "props/bell",
	"props/bones", "props/bottles", "props/brazier", "props/bread", "props/brokenCrate",
	"props/cage", "props/candelabra", "props/cart", "props/clock", "props/coalPile",
	"props/cobweb", "props/coinPouch", "props/crown", "props/crystalBall", "props/curtains",
	"props/gargoyle", "props/gems", "props/globe", "props/goblet", "props/herbs",
	"props/ingots", "props/keys", "props/offeringBowl", "props/openBook", "props/potRack",
	"props/potions", "props/quenchBucket", "props/ritualCircle", "props/sarcophagus", "props/scrolls",
	"props/shackles", "props/skull", "props/stainedGlass", "props/tapestry", "props/telescope",
	"props/toolRack", "props/trainingDummy", "props/treasureMap", "props/urn", "props/washbasin",
	"props/woodpile", "smithy/smithy-anvil", "stations/alchemyTable", "stations/altar", "stations/butcherBlock",
	"stations/carpenterBench", "stations/grindstone", "stations/loom", "stations/potteryWheel", "stations/scribeDesk",
	"stations/tanningRack", "tavern/tavern-bar-counter", "tavern/tavern-barrel-shelf", "tavern/tavern-barrel-stack", "tavern/tavern-barrel",
	"tavern/tavern-cauldron", "tavern/tavern-dragon-head", "tavern/tavern-fireplace", "tavern/tavern-long-table", "tavern/tavern-round-table",
	"tavern/tavern-tabletop-set", "temple/temple-chest",
]


static func most(size: float) -> int:
	return 40 if size < SMALL else 120 if size <= MEDIUM else 240


## The longest side of a model in PropModels.
static func size_of(model: String) -> float:
	var row: Array = PropModels.ALL[model]
	var span: Vector3 = row[1] - row[0]
	return maxf(span.x, maxf(span.y, span.z))


## "" when the model keeps the rule, else what is wrong.
static func fault(model: String) -> String:
	var tris: int = PropModels.ALL[model][2]
	var size := size_of(model)
	if tris <= most(size) or model in OLDER:
		return ""
	return "%s has %d triangles, at most %d at %.2f m" % [model, tris, most(size), size]
