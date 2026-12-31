## Build > Castle: round towers a storey at a time, quarter rounds for the corners of a wall,
## and doors and arrow slits that take the place of a round panel.
class_name TowerTool
extends Node

const Kind := BuildTools.Kind
const TOWER_HINT := "Click the ground for a round tower, then the tower itself for the next storey. Height sets the storey, Door cuts a way in."
const CORNER_HINT := "Click where the middle of the bend goes: both ends meet straight walls flush. R turns it, a click on it adds a storey."
const SWAP := {
	"Door": "Click a 3 m round wall to put a doorway in it. Click it again to close it.",
	"Slit": "Click a 3 m round wall to put an arrow slit in it. Click it again to close it.",
}

var m: Main


func _init(main: Main) -> void:
	m = main


## The rows of the tool list.
static func tools() -> Array:
	var rows := []
	for width in RoundTower.WIDTHS:
		rows.append([Kind.TOWER, "tower%d" % width, "Round tower %d m" % width, TOWER_HINT])
	for width in RoundTower.WIDTHS:
		rows.append([Kind.TOWER, "corner%d" % width, "Round corner %d m" % (width / 2), CORNER_HINT])
	rows.append([Kind.TOWER, "Door", "Round wall door", SWAP.Door])
	rows.append([Kind.TOWER, "Slit", "Arrow slit", SWAP.Slit])
	return rows


func click(hit: Picker.Hit, pressed: bool) -> bool:
	if m.tools.kind != Kind.TOWER:
		return false
	if not pressed or hit == null:
		return true
	if SWAP.has(m.tools.id):
		_swap(hit)
		return true
	var plan := _plan(hit)
	var problem := RoundTower.problem(m.world, plan)
	if problem != "":
		m.say(problem)
		return true
	var fell := m.world.place_round(plan).size()
	m.changed()
	m.say("" if fell == 0 else "Nothing held up %d of its parts, so they fell." % fell)
	return true


func show_ghost(hit: Picker.Hit) -> bool:
	if m.tools.kind != Kind.TOWER:
		return false
	if SWAP.has(m.tools.id):
		var p := _panel(hit)
		if p == null:
			m.ghost.clear()
		else:
			m.ghost.show_turned(p.at.basis, p.pos, p.size + Vector3.ONE * 0.04, _fits(p))
		return true
	var plan := _plan(hit)
	m.ghost.show_pieces(plan.panels, RoundTower.problem(m.world, plan) == "")
	return true


func _panel(hit: Picker.Hit) -> BuildWorld.PieceNode:
	if hit.key == Picker.NOTHING or not NodeKey.is_piece(hit.key):
		return null
	var p := m.world.pieces[NodeKey.piece_id(hit.key)]
	return p if RoundTower.is_panel(p.def_id) else null


## On top of the round wall that was clicked, or else round the nearest grid point.
func _plan(hit: Picker.Hit) -> RoundTower.Plan:
	var width := m.tools.id.right(1).to_int()
	var below := _panel(hit)
	var centre := hit.point.snapped(Vector3(0.5, 0, 0.5))
	if below != null:
		centre = RoundTower.centre_of(below) + Vector3(0, below.size.y, 0)
	else:
		centre.y = m.sites.base_level(hit.point) * Catalog.CELL
	if m.tools.id.begins_with("corner"):
		return RoundTower.corner(width, m.tools.mat, centre, m.tools.height, m.tools.quarter_turns())
	return RoundTower.tower(width, m.tools.mat, centre, m.tools.height, below == null)


static func _fits(p: BuildWorld.PieceNode) -> bool:
	return absf(p.size.y - RoundTower.STOREY) < 0.01


func _swap(hit: Picker.Hit) -> void:
	var p := _panel(hit)
	if p == null:
		m.say(SWAP[m.tools.id])
	elif not _fits(p):
		m.say("Doors and slits need a round wall 3 m high.")
	else:
		var plain := "round%d" % RoundTower.width_of(p.def_id)
		var other: String = plain + m.tools.id
		m.world.swap_piece(NodeKey.piece_id(hit.key), plain if p.def_id == other else other)
		m.changed()
