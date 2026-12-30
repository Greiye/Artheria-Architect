## Pipes and pumps: what is in each cask and pool, and what moves between them.
##
## A line is every pipe joined without a pump or a shut valve between. An open pipe end
## is a mouth: it takes from the pool it is in and pours into what is below it. Liquids
## and goods run down a line by themselves, from a higher surface to a lower one, but
## never over a bend above that surface. A pump lifts them, from the line under it to the
## one on top, as fast as its shaft turns, either way round. A line holds one kind at a time.
##
## Amounts only move between start and stop (Play, or a game). Ten steps a second look
## at the ends of each line, never at its pipes. When nothing moves, it sleeps until a
## shaft or a signal changes. No scene nodes.
class_name FlowSim

## What pipes carry. Liquids have the ids of the liquid blocks.
const KINDS := {
	"water": {name = "water", goods = false, color = Color("2f86b8")},
	"lava": {name = "lava", goods = false, color = Color("ff7a1c")},
	"acid": {name = "acid", goods = false, color = Color("7fbf2a")},
	"grain": {name = "grain", goods = true, color = Color("d9b356")},
	"ore": {name = "ore", goods = true, color = Color("6d6a72")},
}
const TICK := 0.1
const PUMP_RATE := 0.02  ## cubic metres a second for each rpm
const PIPE_RATE := 0.5  ## the most that runs down a line to one end
const PIPE_HOLDS := 0.05
const CASK := 1.0  ## cubic metres
const FULL := 0.98  ## a cask sends its signal from here
const EVEN := 0.005  ## metres between two surfaces that count as level


## Where a line meets a cask, a pool or open air.
class End:
	var node: int  ## the pipe there, or -1 when a pump joins the cask itself
	var vessel: Vessel  ## null: it pours away
	var y: float  ## height of the opening
	var is_cask := false
	var rate := 0.0  ## cubic metres a second coming out, for the view
	var kind := ""
	var was := ""  ## what came out a step ago

	func height() -> float:
		return y if vessel == null else maxf(y, vessel.level() if vessel.volume > 0 else y)

	func spare(what: String) -> float:
		return INF if vessel == null and not KINDS[what].goods else vessel.room() if vessel != null and vessel.accepts(what) else 0.0


class Line:
	var pipes := PackedInt32Array()
	var ends: Array[End] = []
	var crests: Array[PackedFloat64Array] = []  ## end, end: the highest pipe on the lowest way between them
	var kind := ""
	var held := 0.0  ## on its way in the pipes


class Pump:
	var id: int
	var cell: Vector3i
	var down: bool  ## set to pump downwards
	var from: Line
	var to: Line
	var rate := 0.0


## An open pipe end.
class Mouth:
	var pipe: int
	var dir: Vector3i
	var end: End  ## null: something solid shuts it
	var land := 0.0  ## height of what is under it


var running := false
var version := 0  ## goes up when a valve, a line or a rate changes
var ticks := 0
var ids := PackedInt32Array()  ## pipes, valves and casks
var types := PackedStringArray()
var cells: Array[Vector3i] = []  ## the lowest cell of each
var joins: Array[PackedInt32Array] = []  ## of a pipe or valve: FlowParts.DIRS that lead on
var pumps: Array[Pump] = []
var mouths: Array[Mouth] = []
var lines: Array[Line] = []

var _index := {}  # id: node
var _at := {}  # cell: node
var _pump_at := {}  # cell: pump
var _next: Array[Dictionary] = []  # node: {node: true}
var _casks := {}  # node: Vessel
var _built := {}  # node: kind it starts with
var _open := PackedByteArray()
var _held := {}  # node: [kind, amount], while lines are worked out again
var _find: Callable
var _turning_seen := -1
var _logic_seen := -1
var _awake := true
var _due := 0.0


## site: null = no walls. previous: the sim before an edit, which carries on if it ran.
func _init(decor: Array, site: MachineSite = null, previous: FlowSim = null) -> void:
	for d: Variant in decor:
		var type := PartShape.type_of(d)
		if not PartShape.has_bounds(PartShape.saved_bounds(d)):
			continue
		if type == FlowParts.PUMP:
			var pump := Pump.new()
			pump.id = PartShape.id_of(d)
			pump.cell = FlowParts.cell_at(PartShape.saved_bounds(d).position)
			pump.down = LogicSim._flag(d, "inv")
			pumps.append(pump)
			_pump_at[pump.cell] = pump
		if not FlowParts.is_part(type):
			continue
		var node := ids.size()
		var own := FlowParts.cells_of(d)
		_index[PartShape.id_of(d)] = node
		ids.append(PartShape.id_of(d))
		types.append(type)
		cells.append(own[0])
		joins.append(PackedInt32Array())
		_next.append({})
		_open.append(1)
		for cell in own:
			_at[cell] = node
		if type == "flow_cask":
			_built[node] = holds_of(d)
	_join(site)
	_fill_casks()
	if previous != null and previous.running:
		_carry_on(previous)
	else:
		_solve()


## What a cask is full of at the start, "" for an empty one.
static func holds_of(decor: Dictionary) -> String:
	var kind := JsonText.text(decor.get("holds"))
	return kind if KINDS.has(kind) else ""


static func next_kind(kind: String) -> String:
	var all: Array = [""] + KINDS.keys()
	return all[(all.find(kind) + 1) % all.size()]


func is_empty() -> bool:
	return ids.is_empty()


# ---------- what joins what ----------
func _join(site: MachineSite) -> void:
	for node in ids.size():
		if types[node] == "flow_cask":
			continue
		for i in FlowParts.DIRS.size():
			var dir := FlowParts.DIRS[i]
			var cell := cells[node] + dir
			var other: int = _at.get(cell, -1)
			if other < 0 and not _pump_at.has(cell) and _bored(site, cell):
				other = _at.get(cell + dir, -1)
				if other >= 0 and types[other] == "flow_cask":
					other = -1
			if other >= 0:
				_next[node][other] = true
				joins[node].append(i)
			elif dir.x == 0 and dir.z == 0 and _pump_at.has(cell):
				joins[node].append(i)
		if types[node] == "flow_pipe" and joins[node].size() == 1:
			var mouth := Mouth.new()
			mouth.pipe = node
			mouth.dir = -FlowParts.DIRS[joins[node][0]]
			mouths.append(mouth)


## Two pipes on either side of one solid block join through it.
static func _bored(site: MachineSite, cell: Vector3i) -> bool:
	return site != null and site.touches_anything(AABB(FlowParts.middle(cell), Vector3.ZERO).grow(0.1))


func _fill_casks() -> void:
	for node: int in _built:
		var y := cells[node].y * FlowParts.CELL
		var cask := Vessel.new(y, [y + 1.0], [CASK])
		cask.goods = true
		if _built[node] != "":
			cask.fill(_built[node], CASK)
		_casks[node] = cask


func _shut(node: int) -> bool:
	return types[node] == "flow_valve" and _open[node] == 0


## Gather the lines again: at the start and when a valve turns.
func _solve() -> void:
	version += 1
	_awake = true
	for line in lines:
		for pipe in line.pipes:
			if line.held > 0:
				_held[pipe] = [line.kind, line.held / line.pipes.size()]
	lines.clear()
	var mouth_of := {}
	for mouth in mouths:
		if mouth.end != null:
			mouth_of[mouth.pipe] = mouth
	var line_of := {}
	for start in ids.size():
		if types[start] == "flow_cask" or line_of.has(start) or _shut(start):
			continue
		var line := Line.new()
		lines.append(line)
		line.pipes.append(start)
		line_of[start] = line
		var seen_casks := {}
		var at := 0
		while at < line.pipes.size():
			var a := line.pipes[at]
			at += 1
			if _held.has(a) and (line.kind == "" or line.kind == _held[a][0]):
				line.kind = _held[a][0]
				line.held += _held[a][1]
			if mouth_of.has(a):
				line.ends.append(mouth_of[a].end)
			for b: int in _next[a]:
				if types[b] == "flow_cask":
					# The lowest pipe on a cask counts, it can empty the most.
					var end: End = seen_casks.get(b)
					var y := clampf(cells[a].y, cells[b].y, cells[b].y + 2) * FlowParts.CELL
					if end == null:
						end = _cask_end(b, a, y)
						seen_casks[b] = end
						line.ends.append(end)
					elif y < end.y:
						end.y = y
						end.node = a
				elif not line_of.has(b) and not _shut(b):
					line_of[b] = line
					line.pipes.append(b)
		_find_crests(line)
	_held.clear()
	for pump in pumps:
		pump.from = null
		pump.to = null
	for pump in pumps:
		var up := _line_at(pump, Vector3i.UP, line_of)
		var under := _line_at(pump, Vector3i.DOWN, line_of)
		pump.from = up if pump.down else under
		pump.to = under if pump.down else up


func _cask_end(cask: int, pipe: int, y: float) -> End:
	var end := End.new()
	end.node = pipe
	end.vessel = _casks[cask]
	end.y = y
	end.is_cask = true
	return end


## What a pump meets above or below: a line, or one made up for a cask or pump that
## touches it. Null: nothing.
func _line_at(pump: Pump, dir: Vector3i, line_of: Dictionary) -> Line:
	var cell := pump.cell + dir
	var node: int = _at.get(cell, -1)
	if node >= 0 and types[node] != "flow_cask":
		return line_of.get(node)
	var line := Line.new()
	if node >= 0:
		line.ends.append(_cask_end(node, -1, cells[node].y * FlowParts.CELL))
	elif _pump_at.has(cell):
		var other: Pump = _pump_at[cell]
		var shared := other.from if (dir == Vector3i.UP) != other.down else other.to
		if shared != null:
			return shared
	else:
		return null
	lines.append(line)
	return line


## For each end, how high one must go at least to reach every other.
func _find_crests(line: Line) -> void:
	for end in line.ends:
		var highest := {end.node: cells[end.node].y}
		var waiting := {cells[end.node].y: [end.node]}  # by height
		while not waiting.is_empty():
			var y: int = waiting.keys().min()
			var here: Array = waiting[y]
			waiting.erase(y)
			while not here.is_empty():
				for b: int in _next[here.pop_back()]:
					if highest.has(b) or types[b] == "flow_cask" or _shut(b):
						continue
					highest[b] = maxi(y, cells[b].y)
					if cells[b].y <= y:
						here.append(b)
					else:
						waiting.get_or_add(cells[b].y, []).append(b)
		var row := PackedFloat64Array()
		for other in line.ends:
			row.append(highest[other.node] * FlowParts.CELL)
		line.crests.append(row)


# ---------- running ----------
## Let things move. find: (cell in front of an open end, the end's own cell) ->
## {vessel, land}: the pool there or null, and the height of the ground below; empty when
## the end is shut. Without one every open end pours away and finds nothing to take.
func start(find := Callable()) -> void:
	_find = find
	running = true
	_look_out()
	_solve()


## Everything back to how it was built.
func stop() -> void:
	running = false
	for line in lines:
		line.held = 0
	for mouth in mouths:
		mouth.end = null
	_fill_casks()
	_solve()


func _look_out() -> void:
	for mouth in mouths:
		var cell := cells[mouth.pipe]
		var found := {"vessel": null, "land": 0.0}
		if _find.is_valid():
			found = _find.call(cell + mouth.dir, cell)
		mouth.end = null
		if found.is_empty():
			continue
		mouth.end = End.new()
		mouth.end.node = mouth.pipe
		mouth.end.vessel = found.vessel
		mouth.end.y = (cell.y + maxi(mouth.dir.y, 0)) * FlowParts.CELL
		mouth.land = found.land


func _carry_on(was: FlowSim) -> void:
	running = true
	_find = was._find
	for node: int in _casks:
		var before: int = was._index.get(ids[node], -1)
		if was._casks.has(before) and was._built[before] == _built[node]:
			_casks[node] = was._casks[before]
	for node in ids.size():
		var before: int = was._index.get(ids[node], -1)
		if before >= 0:
			_open[node] = was._open[before]
	for line in was.lines:
		for pipe in line.pipes:
			if line.held > 0 and _index.has(was.ids[pipe]):
				_held[_index[was.ids[pipe]]] = [line.kind, line.held / line.pipes.size()]
	_look_out()
	_solve()


## turning: speeds of the pumps. logic: turns valves, hears from full casks; or null.
func update(dt: float, turning: RotationSim = null, logic: Object = null) -> void:
	if not running:
		return
	if turning != null and turning.version != _turning_seen:
		_turning_seen = turning.version
		_awake = true
		for pump in pumps:
			pump.rate = PUMP_RATE * absf(turning.speed_of(pump.id))
	if logic != null and logic.version != _logic_seen:
		_logic_seen = logic.version
		var turned := false
		for node in ids.size():
			if types[node] == "flow_valve":
				var open := 1 if logic.switched_on(ids[node]) else 0
				turned = turned or open != _open[node]
				_open[node] = open
		if turned:
			_solve()
	if not _awake:
		return
	_due = minf(_due + dt, TICK * 5)
	while _due >= TICK - 1e-9 and _awake:
		_due -= TICK
		_awake = _tick()
	if logic != null:
		for node: int in _casks:
			logic.set_sensor(ids[node], _casks[node].volume >= CASK * FULL)


## One step. False when nothing moved.
func _tick() -> bool:
	ticks += 1
	for line in lines:
		for end in line.ends:
			end.was = end.kind if end.rate > 0 else ""
			end.rate = 0
	var moved := 0.0
	for line in lines:
		if line.held > 0:
			var out := _pour(line, line.kind, line.held)
			line.held = maxf(0, line.held - out)
			moved += out
		if line.held < 1e-9:
			line.held = 0
			line.kind = ""
		if line.ends.size() > 1:
			moved += _run_down(line)
	for pump in pumps:
		if pump.rate > 0 and pump.from != null and pump.to != null and pump.from != pump.to:
			moved += _lift(pump)
	var changed := false
	for line in lines:
		for end in line.ends:
			changed = changed or end.was != (end.kind if end.rate > 0 else "")
	version += int(changed)
	return moved > 1e-7


## Share an amount among the ends that take it. Returns how much they took.
func _pour(line: Line, kind: String, amount: float) -> float:
	var left := amount
	var takers := line.ends.filter(func(e: End) -> bool: return e.spare(kind) > 0)
	while left > 1e-9 and not takers.is_empty():
		var share := left / takers.size()
		for i in range(takers.size() - 1, -1, -1):
			var part := minf(share, takers[i].spare(kind))
			_fill_end(takers[i], kind, part)
			left -= part
			if part < share:
				takers.remove_at(i)
	return amount - left


func _fill_end(end: End, kind: String, amount: float) -> void:
	if amount <= 0:
		return
	if end.vessel != null:
		end.vessel.put(kind, amount)
	end.rate += amount / TICK
	end.kind = kind


## From the higher ends of a line to the lower ones.
func _run_down(line: Line) -> float:
	var moved := 0.0
	for i in line.ends.size():
		var from := line.ends[i]
		if from.vessel == null or from.vessel.volume <= 0 or line.held > 0 and line.kind != from.vessel.kind:
			continue
		for j in line.ends.size():
			var to := line.ends[j]
			if to.vessel == from.vessel or from.vessel.volume <= 0:
				continue
			var kind := from.vessel.kind
			var sill := maxf(from.y, line.crests[i][j])
			var high := from.vessel.level()
			var fall := high - maxf(sill, to.height())
			if fall < EVEN or to.spare(kind) <= 0:
				continue
			var amount := minf(PIPE_RATE * TICK * clampf(fall / 0.25, 0.1, 1), from.vessel.volume - from.vessel.volume_below(sill))
			amount = minf(amount, to.spare(kind))
			if to.vessel != null:  # no further than level, or they would swing
				amount = minf(amount, fall / (1 / from.vessel.area() + 1 / to.vessel.area()))
			if amount > 0:
				_fill_end(to, kind, from.vessel.take(amount))
				moved += amount
	return moved


func _lift(pump: Pump) -> float:
	var want := pump.rate * TICK
	var from := pump.from
	if from.held > 0:
		want = _send(pump.to, from.kind, minf(want, from.held))
		from.held -= want
		return want
	for end in from.ends:
		if end.vessel == null or end.vessel.volume <= 0:
			continue
		# A cask is emptied from the top; a pool only down to the opening.
		var there := end.vessel.volume - (0.0 if end.is_cask else end.vessel.volume_below(end.y))
		if there <= 1e-9:
			continue
		var kind := end.vessel.kind
		var sent := _send(pump.to, kind, minf(want, there))
		if sent > 0:
			end.vessel.take(sent)
			return sent
	return 0.0


## Into a line: to its ends, and what they don't take waits in the pipes.
func _send(line: Line, kind: String, amount: float) -> float:
	if line.held > 0 and line.kind != kind:
		return 0.0
	var sent := _pour(line, kind, amount)
	var waits := minf(amount - sent, maxf(0, PIPE_HOLDS * maxi(1, line.pipes.size()) - line.held))
	if waits > 0:
		line.held += waits
		line.kind = kind
	return sent + waits


# ---------- questions ----------
func cask(id: int) -> Vessel:
	return _casks.get(_index.get(id, -1))


func is_open(id: int) -> bool:
	return _index.has(id) and _open[_index[id]] == 1


## All that casks, pools and pipes hold.
func total() -> float:
	var vessels := {}
	var sum := 0.0
	for node: int in _casks:
		vessels[_casks[node]] = true
	for line in lines:
		sum += line.held
		for end in line.ends:
			if end.vessel != null:
				vessels[end.vessel] = true
	for vessel: Vessel in vessels:
		sum += vessel.volume
	return sum


## One line for the hint bar.
func describe(id: int) -> String:
	for pump in pumps:
		if pump.id == id:
			if pump.from == null or pump.to == null:
				return "Join a pipe or cask above and below it."
			return "Lifts %s." % ("downwards" if pump.down else "upwards") if not running \
					else "Moves up to %d l a second." % roundi(pump.rate * 1000)
	if not _index.has(id):
		return ""
	var node: int = _index[id]
	match types[node]:
		"flow_cask":
			var vessel: Vessel = _casks[node]
			return "Cask: empty." if vessel.volume <= 0 else "Cask: %d l of %s." % [roundi(vessel.volume * 1000), KINDS[vessel.kind].name]
		"flow_valve":
			return "Valve: %s." % ("open" if _open[node] else "shut")
	for mouth in mouths:
		if mouth.pipe == node:
			return "Pipe: this end is open. It takes from a pool it is in, or pours out."
	return "Pipe: joined on %d sides." % joins[node].size()
