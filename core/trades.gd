## What a building makes, needs and lacks in a day, from its stations. The goods and
## recipes are data/trades.json, meant for Delver as well: a new trade is new rows there.
## No Node types.
##
## A station is known by its tag (see Stations), a machine by its decor type. In
## "stations": takes, burns (fuel) and makes are per batch, power: true needs a shaft with
## a source on it. "person" is what everyone with a bed uses in a day.
class_name Trades

const PATH := "res://data/trades.json"
const COUNTERS: Array[String] = ["marketStall", "tavernBarCounter"]


## Stations of one kind.
class Work:
	var tag: String
	var name: String
	var count := 0
	var idle := 0  ## of those, without power


## One good over a day, with every station at work.
class Line:
	var good: String
	var name: String
	var made := 0.0
	var used := 0.0
	var net: float:
		get: return made - used


## The day of one building.
class Day:
	var works: Array[Work] = []
	var goods: Array[Line] = []  ## in the order of the data
	var beds := 0
	var hands := 0  ## one for each station with power
	var no_recipe: Array[String] = []  ## names of work stations the data doesn't know
	var stores := 0
	var counters := 0

	func lacks() -> Array[Line]:
		return goods.filter(func(l: Line) -> bool: return l.net < -0.001)

	func spare() -> Array[Line]:
		return goods.filter(func(l: Line) -> bool: return l.net > 0.001)


static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


## powered: decor id of a machine -> can anything turn it?
static func day_of(world: BuildWorld, powered: Callable) -> Day:
	var day := Day.new()
	var by_tag: Dictionary[String, Work] = {}
	var add := func(tag: String, idle: bool) -> void:
		if not by_tag.has(tag):
			by_tag[tag] = Work.new()
			by_tag[tag].tag = tag
			by_tag[tag].name = data().stations[tag].name
		by_tag[tag].count += 1
		by_tag[tag].idle += int(idle)
	for s in Stations.derive(world):
		if data().stations.has(s.tag):
			add.call(s.tag, false)
		elif s.tag == "sleep":
			day.beds += 1
		elif s.tag in Stations.CRAFT_TAGS and s.tag != "pray":
			var name := DecorShape.def_of(world.decor_by_id(s.decor_id)).name
			if name not in day.no_recipe:
				day.no_recipe.append(name)
	for d: Variant in world.decor:
		var type := DecorShape.type_of(d)
		if data().stations.has(type):
			add.call(type, data().stations[type].get("power", false) and not powered.call(DecorShape.id_of(d)))
		elif Workshop.RECIPES.has(RotationParts.PARTS.get(type, {}).get("kind")) and RotationParts.PARTS[type].name not in day.no_recipe:
			day.no_recipe.append(RotationParts.PARTS[type].name)
		day.stores += int(type in RoomTypes.KINDS.storage)
		day.counters += int(type in COUNTERS)

	var made := {}
	var used := {}
	for tag: String in data().stations:
		if not by_tag.has(tag):
			continue
		var work := by_tag[tag]
		day.works.append(work)
		day.hands += work.count - work.idle
		var row: Dictionary = data().stations[tag]
		var batches: float = (work.count - work.idle) * data().batches_a_day
		_count(made, row.makes, batches)
		_count(used, row.takes, batches)
		_count(used, row.burns, batches)
	_count(used, data().person, day.beds)
	for good: String in data().goods:
		if made.get(good, 0.0) > 0 or used.get(good, 0.0) > 0:
			var line := Line.new()
			line.good = good
			line.name = data().goods[good].name
			line.made = made.get(good, 0.0)
			line.used = used.get(good, 0.0)
			day.goods.append(line)
	return day


## Runs one day of a building on its stock, and changes the stock. A day can't use more
## than is there, so the whole building runs for the share of the day that its scarcest
## input lasts. Returns that share, from 0 to 1. Stock never goes below zero.
static func advance(day: Day, stock: Dictionary) -> float:
	var share := 1.0
	for l: Line in day.goods:
		if l.used > 0.001:
			share = minf(share, stock.get(l.good, 0.0) / l.used)
	for l: Line in day.goods:
		stock[l.good] = stock.get(l.good, 0.0) + (l.made - l.used) * share
	return maxf(share, 0.0)


static func _count(into: Dictionary, amounts: Dictionary, times: float) -> void:
	for good: String in amounts:
		into[good] = into.get(good, 0.0) + amounts[good] * times


## Tag of the station that makes a good, or "".
static func maker_of(good: String) -> String:
	for tag: String in data().stations:
		if data().stations[tag].makes.has(good):
			return tag
	return ""


## How many stations at full work make this much a day.
static func makers_for(good: String, amount: float) -> int:
	var tag := maker_of(good)
	return 0 if tag == "" else ceili(amount / (data().stations[tag].makes[good] * data().batches_a_day) - 0.001)


## Can it be placed: is it a machine, or the station of some furniture?
static func can_build(tag: String) -> bool:
	return RotationParts.is_part(tag) or BuilderCatalog.decor.values().any(
			func(def: BuilderCatalog.DecorDef) -> bool: return def.station == tag)


## 12.0 to "12", 0.5 to "0.5".
static func amount(n: float) -> String:
	return String.num(n, 1).trim_suffix(".0")
