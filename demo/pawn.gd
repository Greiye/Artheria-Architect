## Someone who lives in the building and uses its furniture stations by the segment
## clock: cook, eat, store and work by day, sleep at night. Walks the shortest way
## over a NavGrid. Edits and machine doors make a new grid a moment later, on another
## thread, and a walk in progress takes its new way from there.
class_name Pawn
extends Node3D

const SPEED := 2.2
const SETTLE := 0.3  ## seconds without edits before a new grid
const IDLE := 8.0  ## seconds without input before it looks for its station


## One search on a worker thread: the grid if it is missing, every way out of the
## pawn's spot, and where to stand at each station.
class Search:
	var nav: NavGrid
	var built := false
	var from: Vector3
	var stations: Array[Stations.Station]
	var stars: Dictionary[int, int]  # of the room each station is in
	var tag: String
	var segment: int
	var auto: bool
	var task := -1
	# Answers.
	var start: Vector3
	var moved := false  ## it stood where nobody can stand
	var goal: Stations.Station
	var path := PackedVector3Array()
	var cut_off: Array[Stations.Station] = []

	func run() -> void:
		if not built:
			nav.build()
		var at := nav.nearest(from, 1)
		if at < 0:  # built over, or left behind by another building
			at = nav.nearest(from)
			moved = true
		start = nav.point_of(at)
		var ways := nav.ways_from(at)
		var best := -1
		var best_stars := 0
		for s in stations:
			var spot := nav.spot_for(s, ways)
			if spot < 0:
				cut_off.append(s)
			elif s.tag == tag and s.is_open(segment):
				var rated: int = stars.get(s.decor_id, 0)
				if best < 0 or rated > best_stars or rated == best_stars and ways.distance[spot] < ways.distance[best]:
					best = spot
					best_stars = rated
					goal = s
		if best >= 0:
			path = nav.path_to(best, ways)
			if best != at:
				path.remove_at(0)


var m: Main
var auto_maintain := true:
	set(on):
		auto_maintain = on
		m.ui.refresh_segment()

var _floor := 0.5  # height of the floor under it; the body bobs
var _path := PackedVector3Array()  # corners still ahead
var _nav: NavGrid  # null = the building changed
var _stars: Dictionary[int, int] = {}  # room ratings it last chose by
var _rests := 0  # Movers.rests when _nav was made
var _shut: Array = []  # machine doors _nav treats as shut
var _search: Search
var _seek_again := false  # asked while a search was running
var _since_edit := 0.0
var _idle := 0.0
var _bob := 0.0
var _auto := false  # it set out by itself
var _station: Stations.Station
var _cut_off: Array[Stations.Station] = []
var _line := MeshInstance3D.new()


func _init(main: Main) -> void:
	m = main
	position = Vector3(0, 0.5, 2.2)
	add_child(body(Color(0.25, 0.55, 0.85)))
	var nose := MeshInstance3D.new()  # shows which way it faces
	var cone := CylinderMesh.new()
	cone.top_radius = 0
	cone.bottom_radius = 0.12
	cone.height = 0.4
	cone.radial_segments = 8
	nose.mesh = cone
	nose.position = Vector3(0, 1.45, 0.42)
	nose.rotation_degrees.x = 90
	nose.material_override = _paint(Color(0.95, 0.8, 0.3))
	add_child(nose)
	_line.mesh = ImmediateMesh.new()
	_line.top_level = true
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.35, 0.8, 1)
	blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line.material_override = blue
	add_child(_line)


static func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat


static func body(color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	capsule.radial_segments = 16  # the default is 3,456 triangles, more than a tavern
	capsule.rings = 4
	node.mesh = capsule
	node.position.y = 0.85
	node.material_override = _paint(color)
	return node


func _exit_tree() -> void:
	if _search != null:
		WorkerThreadPool.wait_for_task_completion(_search.task)
		_search = null


## The ways through may have changed.
func forget_ways() -> void:
	_nav = null
	_since_edit = 0


func put(at: Vector3) -> void:
	position = at
	_floor = at.y


## Standing on something that moves. A walk goes on from where that takes it.
func ride(at: Vector3) -> void:
	position = Vector3(at.x, at.y, at.z)
	_floor = at.y
	_since_edit = 0


func _ready() -> void:
	m.rooms.changed.connect(func() -> void:
		if _nav != null and m.rooms.rooms != null and m.rooms.station_stars() != _stars:
			seek(_auto))


# ---------- finding the way ----------
## Send it to the open station for this segment in the best room, the shortest walk
## away among equals.
func seek(auto := false) -> void:
	if _search != null:
		_seek_again = true
		_auto = auto
		return
	_seek_again = false
	var s := Search.new()
	s.from = Vector3(position.x, _floor, position.z)
	s.stations = Stations.derive(m.world)
	_stars = m.rooms.station_stars()
	s.stars = _stars
	s.segment = m.segment
	s.tag = Stations.pawn_tag(m.segment, s.stations)
	s.auto = auto
	s.built = _nav != null
	if _nav == null:
		var shut := m.machines.sim.shut_doors()
		_shut = shut.keys()
		_nav = NavGrid.new(m.world, [s.from], shut.values(), m.machines.loads_now())
		_rests = m.machines.movers.rests
	s.nav = _nav
	_search = s
	s.task = WorkerThreadPool.add_task(s.run)


func _finish_search() -> void:
	var s := _search
	_search = null
	WorkerThreadPool.wait_for_task_completion(s.task)
	if s.nav != _nav or _seek_again:  # edited or sent elsewhere meanwhile
		if not _seek_again:
			_auto = s.auto
		if _nav != null:
			seek(_auto)
		return
	if s.moved:
		put(s.start)
	_station = s.goal
	_auto = s.auto
	_path = s.path
	_cut_off = s.cut_off
	_draw_path()
	m.ui.refresh_segment()


func note_input() -> void:
	_idle = 0
	if _auto and not _path.is_empty():  # any input calls off a walk it started itself
		_path.clear()
		_station = null
		_auto = false
		_draw_path()
		m.ui.refresh_segment()


func _process(delta: float) -> void:
	_idle += delta
	_since_edit += delta
	visible = not m.hidden.hides_point(position) and not m.cutaway.cut.hides(position + Vector3.UP)
	if _search != null and WorkerThreadPool.is_task_completed(_search.task):
		_finish_search()
	if _nav != null and (m.machines.movers.rests != _rests or m.machines.sim.shut_doors().keys() != _shut):
		forget_ways()
	if _nav == null and _since_edit > SETTLE:
		if _search == null:
			seek(_auto)
	elif auto_maintain and _idle >= IDLE and _path.is_empty() and _station == null and _search == null:
		_idle = 0
		seek(true)
	_walk(delta)


# ---------- walking ----------
func _walk(delta: float) -> void:
	if _path.is_empty():
		_bob += delta
		position.y = _floor + sin(_bob * 2.4) * 0.03
		return
	var step := SPEED * delta
	var at := Vector3(position.x, _floor, position.z)
	while step > 0 and not _path.is_empty():
		var to := _path[0] - at
		_face(to)
		var dist := to.length()
		if dist > step:
			at += to / dist * step
			break
		at = _path[0]
		step -= dist
		_path.remove_at(0)
	put(at)
	_draw_path()
	if _path.is_empty():
		_auto = false
		if _station != null:
			_face(_station.pos - position)
		m.ui.refresh_segment()


func _face(to: Vector3) -> void:
	if Vector2(to.x, to.z).length_squared() > 1e-6:
		rotation.y = atan2(to.x, to.z)


## A flat ribbon a little above the floor; a one-pixel line vanishes when zoomed out.
func _draw_path() -> void:
	var line: ImmediateMesh = _line.mesh
	line.clear_surfaces()
	var ribbon := PackedVector3Array()
	var a := Vector3(position.x, _floor, position.z)
	for b in _path:
		var side := (b - a).cross(Vector3.UP).normalized() * 0.04
		if side != Vector3.ZERO:
			ribbon.append_array([a - side, b - side, b + side, a - side, b + side, a + side])
			a = b
	if ribbon.is_empty():
		return
	line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in ribbon:
		line.surface_add_vertex(v + Vector3.UP * 0.04)
	line.surface_end()


# ---------- what it is up to ----------
func status() -> String:
	var stations := Stations.derive(m.world)
	var missing := Stations.missing_tags(stations)
	var text := "Home: maintainable (sleep/cook/eat/storage)" if missing.is_empty() \
			else "Home: missing %s" % ", ".join(missing)
	var tag := Stations.pawn_tag(m.segment, stations)
	if _station != null:
		text += "\nPawn: %s %s (%s)" % ["at" if _path.is_empty() else "walking to", _station.tag, _station.decor_type]
	elif stations.any(func(s: Stations.Station) -> bool: return s.tag == tag and s.is_open(m.segment)):
		text += "\nPawn: looking for a way to %s" % tag if _search != null or _nav == null \
				else "\nPawn: can't get to %s, the way is blocked" % tag
	else:
		text += "\nPawn: no open %s station" % tag
	if not _cut_off.is_empty():
		text += "\nNo way to: %s" % ", ".join(_cut_off.map(func(s: Stations.Station) -> String:
			var decor: BuilderCatalog.DecorDef = BuilderCatalog.decor.get(s.decor_type)
			return decor.name if decor != null else MachineCatalog.parts[s.decor_type].name))
	return text
