## Clockwork: treadle plates, drop weights, bells, hourglasses, water clocks, cams and
## escapements. Shafts carry what they do; RotationSim turns the shafts, this says when a
## treadle or a weight drives one and what a turning one sets off. Ratchets,
## counterweights and governors need no more than RotationSim itself, rods and pulley
## blocks are in Movers and sluices in FlowSim. A part whose shaft stands costs a few comparisons a
## frame. No scene nodes.
class_name Clockwork

const Kind := RotationParts.Kind
const TREADLE_TURNS := 3.0
const TREADLE_PLATE := Vector3(1, 0.06, 1)
const MOST_FALL := 8.0  ## metres, one a turn
const WEIGHT := Vector3(0.42, 0.33, 0.42)
const FLIP := 0.5  ## turns of the shaft that turn an hourglass over
const FLIP_SECONDS := 1.0  ## by hand
const BEAT := 0.125  ## turns an escapement lets through at a time
const GLASS_TIMES: Array[float] = [5, 10, 15, 30, 60, 120, 300]
const CLOCK_TIMES: Array[float] = [15, 30, 60, 120, 300, 600]
const BEATS: Array[float] = [0.5, 1, 2]
const LOBES: Array[float] = [1, 2, 3, 4]
const LIMITS: Array[float] = [4, 8, 12, 16, 24, 32, 48]
const FALLS: Array[float] = [1, 2, 3, 4, 5, 6, 8]
const SLUICE_TURNS := 2.0
const TIMES := {Kind.HOURGLASS: 10.0, Kind.WATER_CLOCK: 60.0, Kind.ESCAPEMENT: 1.0}

enum State { REST, TURNING, RUNS, OUT }  ## of an hourglass


class Piece:
	var id: int
	var kind: Kind
	var shape: RotationParts.Shape
	var time := 0.0
	var pos := 0.0  ## treadle: turns; weight: metres fallen; sluice: 0 shut to 1 open; hourglass: turns of this flip
	var reach := 0.0  ## of a weight: metres to the floor
	var weighed := false  ## someone is on the plate
	var falling := false
	var held := false  ## a weight: someone is under it
	var asked := false  ## the signal a frame ago
	var state := State.REST
	var by_hand := false  ## the glass is being turned over by hand
	var left := 0.0  ## seconds of sand in the top glass
	var over := false  ## which end of the glass is up
	var beat := 0.0  ## seconds since the last one
	var beats := 0
	var owed := 0.0  ## turns an escapement still lets through
	var rung := 0.0  ## turns at the last stroke, or -1
	var on := false  ## the signal it sends
	var tank: Vessel  ## of a water clock
	var lobes := 1


## Something to hear: [id, what].
var heard: Array[Array] = []
var pieces: Array[Piece] = []
var _index: Dictionary[int, Piece] = {}
var _turning: RotationSim
var _flow: FlowSim
var _drains := true
var _saved: Array = []


static func is_clockwork(kind: int) -> bool:
	return kind in [Kind.TREADLE, Kind.WEIGHT, Kind.BELL, Kind.HOURGLASS, Kind.WATER_CLOCK, Kind.CAM, Kind.ESCAPEMENT, Kind.SLUICE]


## previous: from before an edit, which carries on. site: null = nothing under a weight.
func _init(turning: RotationSim, decor: Array = [], flow: FlowSim = null, site: MachineSite = null, previous: Clockwork = null) -> void:
	_turning = turning
	_flow = flow
	_drains = not site is BakedSite  # a game doesn't fill it again yet, see Steam
	var by_id := {}
	for d: Variant in decor:
		by_id[PartShape.id_of(d)] = d
	if previous != null:
		_saved = previous._saved
	for part in turning.ids.size():
		var s := turning.shapes[part]
		if not is_clockwork(s.kind):
			continue
		var p := Piece.new()
		p.id = turning.ids[part]
		p.kind = s.kind
		p.shape = s
		var d: Dictionary = by_id[p.id]
		p.time = time_of(d)
		p.lobes = lobes_of(d)
		p.rung = -1
		match s.kind:
			Kind.WEIGHT:
				p.reach = fall_of(d)
				if site != null:
					p.reach = site.reaches[p.id] if site.reaches.has(p.id) else _room_below(site, s, p.reach)
			Kind.WATER_CLOCK:
				if flow != null and not flow.intake(p.id).is_empty():
					p.tank = flow.intake(p.id)[0]
		var was: Piece = previous._index.get(p.id) if previous != null else null
		if was != null and was.kind == p.kind:
			_copy(was, p)
			p.left = minf(p.left, p.time)
			if p.kind == Kind.WEIGHT:
				p.pos = minf(p.pos, p.reach)
		pieces.append(p)
		_index[p.id] = p
		if p.kind == Kind.WEIGHT:
			_drive_weight(p)


static func _copy(from: Piece, to: Piece) -> void:
	for field in ["pos", "weighed", "falling", "asked", "state", "by_hand", "left", "over", "beat", "beats", "owed", "rung", "on"]:
		to.set(field, from.get(field))


static func time_of(d: Dictionary) -> float:
	var time := JsonText.num(d.get("time"))
	return time if time > 0 else TIMES.get(RotationParts.PARTS[d.type].kind, 0.0)


static func lobes_of(d: Dictionary) -> int:
	return clampi(int(JsonText.num(d.get("lobes"))), 1, 4)


static func fall_of(d: Dictionary) -> float:
	var far := JsonText.num(d.get("rise"))
	return clampf(far, 0.5, MOST_FALL) if far > 0 else 4.0


## Metres a weight can fall: to the first thing under it.
static func _room_below(site: MachineSite, s: RotationParts.Shape, most: float) -> float:
	var free := most
	for at: Vector2 in [Vector2.ZERO, Vector2(-0.18, -0.18), Vector2(0.18, -0.18), Vector2(-0.18, 0.18), Vector2(0.18, 0.18)]:
		var from := weight_foot(s) + Vector3(at.x, 0, at.y)
		free = minf(free, minf(site.clear_way(from, Vector3.DOWN, most), from.y - site.ground_at(from.x, from.z)))
	return maxf(0, free)


## Underside of a weight that is wound up.
static func weight_foot(s: RotationParts.Shape) -> Vector3:
	return s.centre + Vector3.DOWN * 0.7


## Where to step on a treadle.
static func plate_box(s: RotationParts.Shape) -> AABB:
	var at := s.centre + Movers.out(s) * (0.25 + TREADLE_PLATE.x / 2) + Vector3.DOWN * (0.25 - TREADLE_PLATE.y / 2)
	return AABB(at - TREADLE_PLATE / 2, TREADLE_PLATE)


# ---------- by hand ----------
## Turn a glass over, let a weight go or stop it, or fill a water clock. False for anything else.
func use(id: int) -> bool:
	var p: Piece = _index.get(id)
	if p == null:
		return false
	match p.kind:
		Kind.HOURGLASS:
			if p.state != State.TURNING:
				p.by_hand = true
				_turn_over(p)
			return true
		Kind.WEIGHT:
			p.falling = not p.falling and p.pos < p.reach
			return true
		Kind.WATER_CLOCK:
			if p.tank != null and _flow != null:
				p.tank.put("water", p.tank.room())
				_flow.wake()
			return true
	return false


## A round of Play starts: remember how things stand, and put them back when it ends.
## movers: the gates and bridges on the shaft of a weight go back with it.
func start_round(movers: Movers) -> void:
	var there := []
	for p in pieces:
		var was := Piece.new()
		_copy(p, was)
		there.append([p.id, was])
	var gates := []
	for m in movers.movers:
		if pieces.any(func(p: Piece) -> bool: return p.kind == Kind.WEIGHT and _turning.are_joined(p.id, m.id)):
			gates.append([m.id, m.pos, m.turn])
	_saved = [there, gates]


func end_round(movers: Movers) -> void:
	if _saved.is_empty():
		return
	for row: Array in _saved[0]:
		var p: Piece = _index.get(row[0])
		if p == null:
			continue
		_copy(row[1], p)
		if p.kind == Kind.WEIGHT:
			_drive_weight(p)
	for row: Array in _saved[1]:
		var m := movers.find(row[0])
		if m != null:
			m.pos = minf(row[1], m.reach)
			m.turn = row[2]
			movers.rests += 1
	_saved = []


# ---------- running ----------
## feet: of everyone about. crates: their boxes. logic: lets weights go and hears from
## glasses and cams; or null.
func update(dt: float, feet: Array = [], crates: Array = [], logic: Object = null) -> void:
	heard.clear()
	for p in pieces:
		match p.kind:
			Kind.TREADLE: _tread(p, dt, feet, crates)
			Kind.WEIGHT: _weigh(p, dt, feet, logic)
			Kind.BELL: _ring(p)
			Kind.HOURGLASS: _run_sand(p, dt, logic)
			Kind.WATER_CLOCK: _drain(p, dt)
			Kind.CAM:
				p.pos = fposmod(_turning.angle(_rotor(p)) / TAU * p.lobes, 1)
				_send(p, p.pos < 0.5, logic)
			Kind.ESCAPEMENT: _beat(p, dt)
			Kind.SLUICE:
				var speed := _turning.forward(p.id)
				if speed != 0:
					p.pos = clampf(p.pos + speed * dt / SLUICE_TURNS, 0, 1)
				if _flow != null:
					_flow.open_sluice(p.id, p.pos)


func _rotor(p: Piece) -> int:
	return _turning.first[_turning._index[p.id]]


func _send(p: Piece, on: bool, logic: Object) -> void:
	p.on = on
	if logic != null and logic.signal_of(p.id) != on:
		logic.set_sensor(p.id, on)


func _tread(p: Piece, dt: float, feet: Array, crates: Array) -> void:
	var box := plate_box(p.shape)
	var zone := AABB(box.position - Vector3(0.1, 0.15, 0.1), box.size + Vector3(0.2, 0.35, 0.2))
	var on := feet.any(zone.has_point) or crates.any(func(b: AABB) -> bool: return b.intersects(box.grow(0.05)))
	if on != p.weighed:
		p.weighed = on
		heard.append([p.id, "click"])
	var share := 1.0 if on and p.pos < TREADLE_TURNS else -1.0 if not on and p.pos > 0 else 0.0
	if signf(share) == signf(_turning.drive_of(p.id)) and share != 0:
		# The shaft may stand still for want of power; then the plate does too.
		p.pos = clampf(p.pos + _turning.forward(p.id) * dt, 0, TREADLE_TURNS)
		share = 0.0 if p.pos == (TREADLE_TURNS if on else 0.0) else share
	_turning.set_drive(p.id, share)


func _weigh(p: Piece, dt: float, feet: Array, logic: Object) -> void:
	var on: bool = logic != null and logic.signal_of(p.id)
	if on and not p.asked and p.pos < p.reach:
		p.falling = true
	p.asked = on
	p.held = p.falling and feet.any(_under.bind(p))
	var turned := _turning.forward(p.id) * dt
	if p.falling:
		if not (p.held and turned > 0):  # a stronger source may wind it up meanwhile
			p.pos = clampf(p.pos + turned, 0, p.reach)
		if p.pos >= p.reach:
			p.falling = false
			heard.append([p.id, "thud"])
	elif p.pos > 0:  # whichever way the shaft turns, the rope winds up
		p.pos = maxf(0, p.pos - absf(turned))
	_drive_weight(p)


func _drive_weight(p: Piece) -> void:
	_turning.set_drive(p.id, 1.0 if p.falling and not p.held else 0.0)


## Would the weight come down on a body here?
static func _under(at: Vector3, p: Piece) -> bool:
	var foot := weight_foot(p.shape) + Vector3.DOWN * p.pos
	var far := (at - foot).abs()
	return maxf(far.x, far.z) < WEIGHT.x / 2 + Traps.BODY_RADIUS and at.y < foot.y and at.y + Traps.BODY_HEIGHT > foot.y - 0.05


## One stroke a turn.
func _ring(p: Piece) -> void:
	var turns := _turning.turns(p.id)
	if p.rung < 0 or turns < p.rung:
		p.rung = floorf(turns)
	if floorf(turns) > p.rung:
		p.rung = floorf(turns)
		heard.append([p.id, "bell"])


func _turn_over(p: Piece) -> void:
	p.state = State.TURNING
	p.pos = 0


func _run_sand(p: Piece, dt: float, logic: Object) -> void:
	if p.state == State.RUNS:
		p.left -= dt
		if p.left <= 0:
			p.left = 0
			p.state = State.OUT
			heard.append([p.id, "click"])
	else:  # a catch holds the glass while sand runs
		var speed := absf(_turning.forward(p.id))
		if speed > 0 and p.state != State.TURNING:
			p.by_hand = false
			_turn_over(p)
		if p.state == State.TURNING:
			p.pos += maxf(speed, FLIP / FLIP_SECONDS if p.by_hand else 0.0) * dt
			if p.pos >= FLIP:
				p.pos = 0
				p.over = not p.over
				p.left = p.time - p.left
				p.state = State.RUNS if p.left > 0 else State.OUT
	_send(p, p.state == State.OUT, logic)


func _drain(p: Piece, dt: float) -> void:
	var wet := p.tank == null or p.tank.volume > 0
	if p.tank != null and _drains and _flow.running and wet:
		p.tank.take(p.tank.capacity / p.time * dt)
		_flow.wake()
		wet = p.tank.volume > 0
	_turning.set_drive(p.id, 1.0 if wet else 0.0)


## The pendulum swings while the side behind is driven, and each beat lets the side in
## front on by an eighth of a turn.
func _beat(p: Piece, dt: float) -> void:
	if _turning.speed_of(p.id) != 0:
		p.beat += dt
		if p.beat >= p.time:
			p.beat = fmod(p.beat, p.time)
			p.beats += 1
			p.owed = minf(p.owed + BEAT, BEAT * 2)
			heard.append([p.id, "tick"])
	else:
		p.beat = 0
	var speed := absf(_turning.speed_of(p.id, 1)) / 60
	if _turning.drive_of(p.id) != 0:
		p.owed -= speed * dt  # below 0 when a frame went a little too far: the next beat is shorter
	_turning.set_drive(p.id, 1.0 if p.owed > 0 else 0.0)


# ---------- questions ----------
func find(id: int) -> Piece:
	return _index.get(id)


## What Use and the information card say about it.
func describe(id: int) -> String:
	var p: Piece = _index.get(id)
	if p == null:
		return ""
	match p.kind:
		Kind.TREADLE: return "Someone is on it." if p.weighed else "Nobody is on it."
		Kind.WEIGHT:
			if p.held:
				return "Waiting for someone to move."
			if p.falling:
				return "Falling, %s of %s m." % [String.num(p.pos, 1), String.num(p.reach, 1)]
			if p.pos > 0:
				return "%s m down. Turn its shaft, either way, to wind it up." % String.num(p.pos, 1)
			return "Wound up, %s m to fall." % String.num(p.reach, 1) if p.reach > 0 else "It has no room to fall."
		Kind.BELL: return "Rang %d times." % maxi(0, int(p.rung))
		Kind.HOURGLASS:
			return ["Turn it over to start it.", "Turning over.", "%d s of sand left." % ceili(p.left), "Run out."][p.state]
		Kind.WATER_CLOCK:
			if p.tank == null or p.tank.volume <= 0:
				return "Empty. Use it to fill it, or pipe water in."
			return "Runs another %d s." % ceili(p.tank.volume / p.tank.capacity * p.time)
		Kind.CAM: return "Follower %s." % ("up" if p.on else "down")
		Kind.ESCAPEMENT:
			return "A beat every %s s." % String.num(p.time, 1).trim_suffix(".0") if _turning.speed_of(id) != 0 else "Drive the side behind it."
		Kind.SLUICE: return "%d%% open." % roundi(p.pos * 100)
	return ""
