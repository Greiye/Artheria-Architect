# What a room is called and how good it is, from the furniture in it. Pure data plus
# one scoring function: a new room type is one new row in ALL, a new piece of
# furniture is one new word in KINDS.
class_name RoomTypes

const WANTED_EXTRAS := 2
## Bonus by stars, 0 to 3, as a fraction: 0.25 = +25%.
const BONUS: Array[float] = [0.0, 0.0, 0.10, 0.25]

## needs: each entry has to be there; [kind, count], or several of those when any will do.
## extras: kinds that make it better. space: floor in m2 for the space-and-light star.
## On equal matches the earlier row wins; "cottage" wins whenever it fits.
const ALL: Array[Dictionary] = [
	{id = "cottage", name = "Cottage room", needs = [[["bed", 1]], [["cooker", 1]], [["table", 1]]], extras = ["storage", "rug", "seat", "light"], space = 16.0},
	{id = "bedroom", name = "Bedroom", needs = [[["bed", 1]]], extras = ["chest", "rug", "light"], space = 6.0},
	{id = "kitchen", name = "Kitchen", needs = [[["cooker", 1]]], extras = ["shelf", "barrel", "table"], space = 6.0},
	{id = "smithy", name = "Smithy", needs = [[["forge", 1]]], extras = ["workbench", "barrel", "shelf", "chest", "grinder", "bucket"], space = 9.0},
	{id = "infirmary", name = "Infirmary", needs = [[["cot", 1]]], extras = ["shelf", "light", "plant"], space = 6.0},
	{id = "bakery", name = "Bakery", needs = [[["oven", 1]]], extras = ["table", "shelf", "sack", "barrel"], space = 6.0},
	{id = "chapel", name = "Chapel", needs = [[["altar", 1]]], extras = ["pew", "light", "statue", "glass"], space = 9.0},
	{id = "laboratory", name = "Laboratory", needs = [[["alchemy", 1]]], extras = ["bookshelf", "shelf", "light", "plant"], space = 6.0},
	{id = "weavery", name = "Weaving room", needs = [[["loom", 1]]], extras = ["chest", "shelf", "light", "basket"], space = 6.0},
	{id = "tannery", name = "Tannery", needs = [[["tanrack", 1]]], extras = ["barrel", "bucket", "shelf"], space = 6.0},
	{id = "pottery", name = "Pottery", needs = [[["wheel", 1]]], extras = ["shelf", "bucket", "table"], space = 6.0},
	{id = "scriptorium", name = "Scriptorium", needs = [[["desk", 1]]], extras = ["bookshelf", "light", "seat"], space = 6.0},
	{id = "butchery", name = "Butchery", needs = [[["block", 1]]], extras = ["meat", "barrel", "shelf"], space = 6.0},
	{id = "taproom", name = "Taproom", needs = [[["bar", 1]]], extras = ["barrel", "table", "seat"], space = 20.0},
	{id = "dining", name = "Dining room", needs = [[["table", 1]], [["seat", 1]]], extras = ["fire", "seat"], space = 6.0},
	{id = "workshop", name = "Workshop", needs = [[["workbench", 1]]], extras = ["shelf", "light"], space = 6.0},
	{id = "library", name = "Library", needs = [[["bookshelf", 2]]], extras = ["table", "seat", "light"], space = 6.0},
	{id = "storeroom", name = "Storeroom", needs = [[["shelf", 1], ["storage", 3]]], extras = ["storage"], space = 4.0},
]

const KINDS := {
	bed = ["bed", "propBed"],
	cooker = ["stove", "tavernCauldron"],
	table = ["table", "propTableLong", "tavernRoundTable", "tavernLongTable"],
	seat = ["chair", "propChair", "propStool", "tavernBench", "tavernStool"],
	forge = ["forge"],
	oven = ["bakeOven"],
	altar = ["altar"],
	alchemy = ["alchemyTable"],
	loom = ["loom"],
	tanrack = ["tanningRack"],
	wheel = ["potteryWheel"],
	desk = ["scribeDesk"],
	block = ["butcherBlock"],
	grinder = ["grindstone"],
	pew = ["pew"],
	statue = ["statue", "gargoyle"],
	glass = ["stainedGlass"],
	sack = ["sack", "sackPile"],
	basket = ["basket"],
	bucket = ["quenchBucket"],
	meat = ["hangingMeat"],
	cot = ["doctorTable"],
	workbench = ["workbench", "carpenterBench"],
	bookshelf = ["bookshelf"],
	bar = ["tavernBarCounter"],
	shelf = ["storageShelf"],
	chest = ["chest", "propChest", "propTrunk", "wardrobe"],
	barrel = ["barrel", "propBarrel", "propKeg", "tavernBarrel", "tavernBarrelStack", "tavernBarrelShelf"],
	storage = ["storageShelf", "chest", "propChest", "propTrunk", "propCrate", "barrel", "propBarrel",
		"propKeg", "tavernBarrel", "tavernBarrelStack", "tavernBarrelShelf"],
	fire = ["hearth", "tavernFireplace", "tavernDragonHead"],
	light = ["torch", "lantern", "chandelier", "candle", "propCandles", "tavernLantern",
		"hearth", "tavernFireplace", "tavernDragonHead", "candelabra", "brazier"],
	plant = ["fern", "pot", "fernCluster", "planter"],
	rug = ["rug"],
}

const WORDS := {shelf = "storage shelf", fire = "hearth", storage = "chest, barrel or crate", glass = "stained glass",
	grinder = "grindstone", bucket = "water bucket", meat = "hanging meat"}

## Furniture that alone is a reason for a room. Barrels, chairs and bookshelves are not.
const MAKERS := ["bed", "cooker", "table", "forge", "cot", "workbench", "bar", "shelf",
	"oven", "altar", "alchemy", "loom", "tanrack", "wheel", "desk", "block"]


static func makes_room(decor_type: String) -> bool:
	for kind: String in MAKERS:
		if decor_type in KINDS[kind]:
			return true
	return false


static func count_of(kinds: Array, furniture: Array[String]) -> int:
	var n := 0
	for f in furniture:
		for kind: String in kinds:
			if f in KINDS[kind]:
				n += 1
				break
	return n


## Best fitting type (most matching furniture), its stars, and what to add next:
## {type: Dictionary (empty = just a room), stars: int, advice: String}.
static func judge(furniture: Array[String], area: float) -> Dictionary:
	var best := {}
	var best_matches := 0
	var extras := 0
	for type in ALL:
		var useful: Array = type.extras.duplicate()
		var spent := 0 # needed pieces only count as extras once the need is covered
		var fits := true
		for need: Array in type.needs:
			var met := false
			for way: Array in need:
				useful.append(way[0])
				if not met and count_of([way[0]], furniture) >= way[1]:
					met = true
					if _overlaps(way[0], type.extras):
						spent += way[1]
			fits = fits and met
		if not fits:
			continue
		var matches := count_of(useful, furniture)
		if matches <= best_matches:
			continue
		best = type
		best_matches = matches
		extras = count_of(type.extras, furniture) - spent
		if type.id == "cottage":
			break
	if best.is_empty():
		return {type = {}, stars = 0, advice = ""}
	var space: bool = area >= best.space
	var light := count_of(["light"], furniture) > 0
	var rich := extras >= WANTED_EXTRAS
	var advice := ""
	if not light:
		advice = "needs a light"
	elif not space:
		advice = "needs %d m² of floor" % best.space
	elif not rich:
		advice = "add " + " or ".join(best.extras.map(func(e: String) -> String: return WORDS.get(e, e)))
	return {type = best, stars = 1 + int(space and light) + int(rich), advice = advice}


static func _overlaps(kind: String, extras: Array) -> bool:
	for e: String in extras:
		for f: String in KINDS[kind]:
			if f in KINDS[e]:
				return true
	return false
