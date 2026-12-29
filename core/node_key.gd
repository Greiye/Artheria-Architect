## Node identity as one int: cell keys are >= 0, edge-wall keys are < 0, and
## pieces sit above PIECE. The grid packing is the web version's, so keys stored
## in saves ("occ", "host") mean the same thing in both.
class_name NodeKey

## Cell key steps: one cell along x, z and y.
const DX := 1 << 20
const DZ := 1 << 9
const DY := 1
const PIECE := 1 << 40


static func cell(x: int, y: int, z: int) -> int:
	return (((x + 1024) * 2048 + z + 1024) << 9) + y + 128


## Edge wall on the low side of a cell: axis 0 runs along x, axis 1 along z.
static func wall(x: int, y: int, z: int, axis: int) -> int:
	return -((cell(x, y, z) << 1) + axis + 1)


static func piece(id: int) -> int:
	return PIECE + id


static func is_piece(k: int) -> bool:
	return k >= PIECE


static func is_wall(k: int) -> bool:
	return k < 0


static func is_cell(k: int) -> bool:
	return k >= 0 and k < PIECE


static func piece_id(k: int) -> int:
	return k - PIECE


static func cell_of(k: int) -> Vector3i:
	return Vector3i((k >> 20) - 1024, (k & 511) - 128, ((k >> 9) & 2047) - 1024)


## (x, y, z, axis) of an edge wall.
static func wall_of(k: int) -> Vector4i:
	var n := -k - 1
	var b := n >> 1
	return Vector4i((b >> 20) - 1024, (b & 511) - 128, ((b >> 9) & 2047) - 1024, n & 1)
