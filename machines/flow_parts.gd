## Pipes, valves and casks: where they go on the half-metre grid and which join. The
## pump is a rotating part (RotationParts). Pure data and geometry, no scene nodes.
class_name FlowParts

const CELL := 0.5
const SIZES := {"flow_pipe": Vector3(0.5, 0.5, 0.5), "flow_valve": Vector3(0.5, 0.5, 0.5), "flow_cask": Vector3.ONE}
const PUMP := "mech_pump"
const DIRS: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD, Vector3i.UP, Vector3i.DOWN]


static func is_part(type: Variant) -> bool:
	return type is String and SIZES.has(type)


static func cell_at(p: Vector3) -> Vector3i:
	return Vector3i((p / CELL + Vector3.ONE * 1e-3).floor())


static func middle(cell: Vector3i) -> Vector3:
	return (Vector3(cell) + Vector3.ONE * 0.5) * CELL


## Every cell a part fills.
static func cells_of(decor: Dictionary) -> Array[Vector3i]:
	var box := PartShape.saved_bounds(decor)
	var from := cell_at(box.position)
	var out: Array[Vector3i] = []
	var n := 2 if decor.type == "flow_cask" else 1
	for x in n:
		for y in n:
			for z in n:
				out.append(from + Vector3i(x, y, z))
	return out


## centre: of the part.
static func json(type: String, centre: Vector3) -> Dictionary:
	return MachineCatalog.part_json(type, centre - Vector3.UP * SIZES[type].y / 2, 0)


## The part in front of a face that was clicked.
static func place(type: String, point: Vector3, normal: Vector3) -> Dictionary:
	var axis := normal.abs().max_axis_index()
	var n := Vector3.ZERO
	n[axis] = signf(normal[axis])
	var cell := cell_at(point + n * 0.05)
	if type != "flow_cask":
		return json(type, middle(cell))
	var centre := (point / CELL).round() * CELL
	centre[axis] = (cell[axis] + (1 if n[axis] > 0 else 0)) * CELL
	if axis != 1:
		centre.y = cell.y * CELL + 0.5
	else:
		centre.y = cell.y * CELL + (0.5 if n.y > 0 else 0.0)
	if n[axis] > 0:
		centre[axis] = cell[axis] * CELL + 0.5
	return json(type, centre)
