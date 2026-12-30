## The doors that are building pieces, in Play: their leaves leave the chunk mesh and
## swing by hand. Nothing here touches the building, so leaving Play needs no undo.
## Swing doors of the Machines tab are parts of MachineWorks instead.
class_name PlayDoors
extends Node3D

const SECONDS := 0.45
const SHAPES: Array[String] = ["door", "doorOpen"]


class Door:
	var at: Transform3D  ## piece space to world
	var size: Vector3
	var leaves: Array[AnimatableBody3D] = []
	var open := 0.0  ## 0 shut to 1 open
	var target := 0.0
	var side := 1.0  ## opens towards +z of the piece, or -1

	## Would a shut leaf stand in whoever has their feet here?
	func blocked_by(feet: Vector3) -> bool:
		var p := at.affine_inverse() * (feet + Vector3.UP * 0.85)
		return absf(p.x) < size.x / 2 + 0.3 and absf(p.y) < size.y / 2 + 0.85 and absf(p.z) < 0.4


var doors: Dictionary[int, Door] = {}  ## by piece id


static func is_door(p: SupportGraph.PieceNode) -> bool:
	return Catalog.pieces[p.def_id].shape in SHAPES


func start(world: BuildWorld) -> void:
	clear()
	for id: int in world.pieces:
		var p := world.pieces[id]
		if is_door(p):
			doors[id] = _hang(p)


func clear() -> void:
	for child in get_children():
		child.queue_free()
	doors.clear()


func _hang(p: SupportGraph.PieceNode) -> Door:
	var door := Door.new()
	door.at = p.at
	door.size = Catalog.pieces[p.def_id].size
	var tile := BuilderCatalog.tile_for_material(p.mat)
	var color := BuilderCatalog.color(Catalog.materials[p.mat].color, Color.WHITE)
	for box: Array in MeshBuilder.leaf_boxes(door.size):
		var data := MeshData.new()
		for b: AABB in box:
			data.box(b, color, Vector2(tile, BuilderCatalog.TILE_LUM[tile]))
		var node := MeshInstance3D.new()
		node.mesh = data.to_mesh()
		node.material_override = ChunkRenderer.material
		var leaf := MachineWorks._leaf(box[0].size, box[0].get_center())
		leaf.add_child(node)
		add_child(leaf)
		door.leaves.append(leaf)
	if Catalog.pieces[p.def_id].shape == "doorOpen":
		door.open = 1
		door.target = 1
	_pose(door)
	return door


static func _pose(door: Door) -> void:
	for i in door.leaves.size():
		var hand := 1 if i == 0 else -1  # hinged left, then right
		var hinge := Vector3(hand * (MeshBuilder.JAMB - door.size.x / 2), 0, 0)
		door.leaves[i].transform = door.at * Transform3D(Basis(Vector3.UP, -hand * door.side * door.open * PI / 2), hinge)
		# Solid only at rest: a leaf on the move would shove people through walls.
		door.leaves[i].get_child(0).disabled = door.open != door.target


## The door nearest to a point: [id, metres], id 0 when none is within reach.
func nearest(from: Vector3, reach: float) -> Array:
	var best := 0
	for id in doors:
		var d := doors[id].at.origin.distance_to(from)
		if d < reach:
			reach = d
			best = id
	return [best, reach]


## Open it away from whoever stands at `feet`, or shut it.
func use(id: int, feet: Vector3) -> void:
	var door := doors[id]
	if door.open == 0:
		door.side = -1.0 if (door.at.affine_inverse() * feet).z > 0 else 1.0
	door.target = 1 - door.target
	_pose(door)


func step(delta: float, feet: Vector3) -> void:
	for id in doors:
		var door := doors[id]
		if door.open == door.target:
			continue
		if door.target == 0 and door.open < 0.5 and door.blocked_by(feet):
			door.target = 1  # never shut on someone
		door.open = move_toward(door.open, door.target, delta / SECONDS)
		_pose(door)
