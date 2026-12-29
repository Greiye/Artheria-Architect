## Quarter turns about the origin for cells, edge walls, points and yaw.
## Turn 1 takes +x to +z, the same way as BuilderOps.stamp_keys.
class_name QuarterTurn


static func point(x: float, z: float, r: int) -> Vector2:
	match posmod(r, 4):
		0: return Vector2(x, z)
		1: return Vector2(-z, x)
		2: return Vector2(-x, -z)
	return Vector2(z, -x)


static func cell(x: int, z: int, r: int) -> Vector2i:
	match posmod(r, 4):
		0: return Vector2i(x, z)
		1: return Vector2i(-z - 1, x)
		2: return Vector2i(-x - 1, -z - 1)
	return Vector2i(z, -x - 1)


## An edge wall after the turn: (x, z, axis, flip). Flip is 1 when its -x/-z
## side ends up facing +x/+z, so the two paints have to trade places. That
## depends on the wall's axis as well as the turn.
static func wall(x: int, z: int, axis: int, r: int) -> Vector4i:
	match posmod(r, 4) * 2 + axis:
		2: return Vector4i(-z, x, 1, 1)
		3: return Vector4i(-z - 1, x, 0, 0)
		4: return Vector4i(-x - 1, -z, 0, 1)
		5: return Vector4i(-x, -z - 1, 1, 1)
		6: return Vector4i(z, -x - 1, 1, 0)
		7: return Vector4i(z, -x, 0, 1)
	return Vector4i(x, z, axis, 0)


## Yaw turns +x toward -z, the other way from the turns above.
static func yaw(angle: float, r: int) -> float:
	return angle if posmod(r, 4) == 0 else wrapf(angle - posmod(r, 4) * PI / 2, -PI, PI)


## A cell or wall key after the turn and then a shift in cells.
static func key(k: int, r: int, by := Vector3i.ZERO) -> int:
	if k < 0:
		var w := NodeKey.wall_of(k)
		var n := wall(w.x, w.z, w.w, r)
		return NodeKey.wall(n.x + by.x, w.y + by.y, n.y + by.z, n.z)
	var c := NodeKey.cell_of(k)
	var m := cell(c.x, c.z, r)
	return NodeKey.cell(m.x + by.x, c.y + by.y, m.y + by.z)
