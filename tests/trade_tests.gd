## Goods and recipes, and what a building makes, needs and lacks in a day.
extends RefCounted


static func run(t: TestRun) -> void:
	_data(t)
	_days(t)
	_power(t)
	_stock(t)
	_village(t)


static func _data(t: TestRun) -> void:
	var goods: Dictionary = Trades.data().goods
	var stations: Dictionary = Trades.data().stations
	var known := true
	for tag: String in stations:
		var row: Dictionary = stations[tag]
		var spent := 0.0
		var earned := 0.0
		for side: String in ["takes", "burns", "makes"]:
			for good: String in row[side]:
				if not goods.has(good):
					known = false
					continue
				if side == "makes":
					earned += row[side][good] * goods[good].price
				else:
					spent += row[side][good] * goods[good].price
		t.check(earned > spent, "trades: %s is worth the work (%s from %s)" % [tag, earned, spent])
	t.check(known, "trades: recipes only name goods")
	for good: String in goods:
		t.check(Trades.maker_of(good) != "", "trades: something makes %s" % good)
		t.check(_ends(good, []), "trades: %s comes from raw materials, not from itself" % good)
	for good: String in Trades.data().person:
		t.check(goods.has(good), "trades: people use %s, a good" % good)
	for kind: int in Workshop.RECIPES:
		for type: String in RotationParts.PARTS:
			if RotationParts.PARTS[type].kind == kind and stations.has(type):
				t.check(stations[type].makes.keys() == [Workshop.RECIPES[kind].makes]
						and stations[type].takes.keys() == Workshop.RECIPES[kind].takes.keys(), "trades: %s works as in Play" % type)


static func _ends(good: String, above: Array) -> bool:
	if good in above:
		return false
	var row: Dictionary = Trades.data().stations[Trades.maker_of(good)]
	return (row.takes.keys() + row.burns.keys()).all(func(g: String) -> bool: return _ends(g, above + [good]))


static func _put(w: BuildWorld, types: Array) -> void:
	for i in types.size():
		w.place_decor(BuilderOps.decor_json(types[i], Vector3(i * 5, 0, 0), 0.0))


static func _show(day: Trades.Day) -> String:
	return ", ".join(day.goods.map(func(l: Trades.Line) -> String:
		return "%s %s-%s" % [l.good, Trades.amount(l.made), Trades.amount(l.used)]))


static func _days(t: TestRun) -> void:
	var no := func(_id: int) -> bool: return false
	var w := BuildWorld.new()
	var day := Trades.day_of(w, no)
	t.check(day.works.is_empty() and day.goods.is_empty(), "trades: an empty plot does nothing")

	_put(w, ["bakeOven", "bed", "bed", "barrel"])
	day = Trades.day_of(w, no)
	t.check(_show(day) == "flour 0-12, firewood 0-5, bread 24-2, water 0-4", "trades: a bakery with two beds (%s)" % _show(day))
	t.check(day.beds == 2 and day.hands == 1 and day.stores == 1 and day.counters == 0, "trades: beds, hands, stores and counters")
	t.check(day.lacks().map(func(l: Trades.Line) -> String: return l.good) == ["flour", "firewood", "water"]
			and day.spare().size() == 1, "trades: lacks flour and firewood, bread to spare")

	w = BuildWorld.new()
	_put(w, ["forge", "forge", "loom", "marketStall"])
	day = Trades.day_of(w, no)
	t.check(day.works.size() == 2 and day.works[0].count == 2 and _show(day) == "plank 0-4, charcoal 0-8, iron 0-8, ironware 8-0, cloth 8-0",
			"trades: two forges (%s)" % _show(day))
	t.check(day.no_recipe.is_empty() and day.counters == 1, "trades: a loom makes cloth, so it has a recipe")

	t.check(Trades.makers_for("iron", 8) == 2 and Trades.makers_for("iron", 9) == 3 and Trades.makers_for("flour", 16) == 1,
			"trades: stations that make up a shortage")
	t.check(Trades.can_build("bake") and Trades.can_build("mech_millstone") and not Trades.can_build("smelt"), "trades: what can be placed")
	t.check(Trades.amount(12.0) == "12" and Trades.amount(-0.5) == "-0.5", "trades: amounts")


## A building over days: stock is carried over and never goes below zero. With nothing
## to start from it does nothing, and it runs only while its flour and firewood last.
static func _stock(t: TestRun) -> void:
	var yes := func(_id: int) -> bool: return true
	var w := BuildWorld.new()
	_put(w, ["bakeOven", "bed"])
	var day := Trades.day_of(w, yes)
	var stock := {}
	t.check(Trades.advance(day, stock) == 0.0 and stock.get("bread", 0.0) == 0.0, "trades: no flour or bread, nothing is baked")

	stock = {"flour": 12.0, "firewood": 5.0, "bread": 1.0, "water": 2.0}
	var shares := []
	var never_below := true
	for i in 5:
		shares.append(Trades.advance(day, stock))
		for good: String in stock:
			never_below = never_below and stock[good] >= -0.000001
	t.check(never_below, "trades: stock never goes below zero over five days")
	t.check(shares[0] == 1.0 and shares.slice(1).all(func(s: float) -> bool: return s == 0.0),
			"trades: the flour runs out after one day (%s)" % [shares])
	t.check(is_equal_approx(stock.get("bread", 0.0), 24.0), "trades: the day's bread is kept, 24 less one for the bed (%s)" % stock.get("bread", 0.0))


## A hamlet for ten days, with the six things it needs to live: food (bread from flour),
## fuel (firewood), water (a well), rest (two beds), tools (a forge), and cloth, salt and
## medicine. Numbers are simple: one batch a station a day. Each day's stock must balance
## (what was there, plus made, minus used), never go below zero, and a short day stops
## exactly where an input runs out.
static func _village(t: TestRun) -> void:
	var yes := func(_id: int) -> bool: return true
	var w := BuildWorld.new()
	_put(w, ["bakeOven", "forge", "bed", "bed", "loom", "doctorTable", "well", "saltPan"])
	var bench := RotationParts.place("mech_sawmill", Vector3(3.1, 0, 30.1), Vector3.UP)
	w.place_decor(bench)
	var end: Array = RotationParts.shape_of(bench).ends[1]
	var out := RotationParts.axis_vector(end[1])
	w.place_decor(RotationParts.json("mech_crank", end[0] + out * 0.25, out))
	var sim := RotationSim.new(w.decor)
	var day := Trades.day_of(w, sim.has_source)
	var start := {"flour": 60.0, "firewood": 40.0, "timber": 40.0, "iron": 20.0, "plank": 10.0,
			"charcoal": 20.0, "bread": 2.0, "water": 40.0, "cloth": 10.0, "salt": 0.0, "medicine": 0.0,
			"ironware": 0.0}
	var stock := start.duplicate()
	var total := {}
	var shares := []
	var ok_every_day := true
	var explained := true
	for i in 10:
		var before := stock.duplicate()
		var share := Trades.advance(day, stock)
		shares.append(share)
		for good: String in stock:
			ok_every_day = ok_every_day and stock[good] >= -0.000001
		for l: Trades.Line in day.goods:
			total[l.good] = total.get(l.good, 0.0) + (l.made - l.used) * share
		if share < 1.0:
			var short := day.goods.any(func(l: Trades.Line) -> bool:
				return l.used > 0.001 and is_equal_approx(before.get(l.good, 0.0), l.used * share))
			explained = explained and short
	t.check(ok_every_day, "village: no good goes below zero in ten days")
	t.check(explained, "village: a short day stops where an input runs out (%s)" % [shares])
	var conserved := true
	for good: String in Trades.data().goods:
		conserved = conserved and is_equal_approx(stock.get(good, 0.0), start.get(good, 0.0) + total.get(good, 0.0))
	t.check(conserved, "village: stock = start + made - used, for every good")
	t.check(shares[0] == 1.0, "village: the first day has all it needs")
	t.check(stock["bread"] > 0.0 and stock["ironware"] > 0.0 and stock["cloth"] > 0.0,
			"village: bread, ironware and cloth are made (bread %s, ironware %s, cloth %s)" % [stock["bread"], stock["ironware"], stock["cloth"]])
	t.check(stock["salt"] > 0.0 and stock["medicine"] > 0.0, "village: salt and medicine are made")
	t.check(day.beds == 2 and day.hands >= 1, "village: two beds, and the saw bench has power")

	# Without power the saw bench does nothing: its planks never appear.
	var dark := BuildWorld.new()
	dark.place_decor(RotationParts.place("mech_sawmill", Vector3(3.1, 0, 30.1), Vector3.UP))
	var no_power := Trades.day_of(dark, func(_id: int) -> bool: return false)
	t.check(no_power.hands == 0 and no_power.goods.all(func(l: Trades.Line) -> bool: return l.good != "plank"),
			"village: an unpowered saw bench makes no planks")


## A saw bench works only on a shaft with a source, here a hand crank.
static func _power(t: TestRun) -> void:
	var w := BuildWorld.new()
	var bench := RotationParts.place("mech_sawmill", Vector3(3.1, 0, 3.1), Vector3.UP)
	w.place_decor(bench)
	var sim := RotationSim.new(w.decor)
	var day := Trades.day_of(w, sim.has_source)
	t.check(day.works[0].idle == 1 and day.goods.is_empty() and day.hands == 0, "trades: a saw bench without power makes nothing")
	var end: Array = RotationParts.shape_of(bench).ends[1]
	var out := RotationParts.axis_vector(end[1])
	w.place_decor(RotationParts.json("mech_crank", end[0] + out * 0.25, out))
	sim = RotationSim.new(w.decor)
	day = Trades.day_of(w, sim.has_source)
	t.check(day.works[0].idle == 0 and _show(day) == "timber 0-4, plank 8-0", "trades: with a crank it does (%s)" % _show(day))
	w.place_decor(RotationParts.place("mech_press", Vector3(9.1, 0, 9.1), Vector3.UP))
	t.check(Trades.day_of(w, sim.has_source).no_recipe == ["Press"], "trades: a press has no trade recipe yet")
