## Joins equal squares of a grid into rectangles. A square is one int: u in the low
## 12 bits, v in the next 12, and above them whatever has to match to join.
class_name GridMerge

const V := 1 << 12
const GROUP := 1 << 24


static func u_of(key: int) -> int:
	return key & 4095


static func v_of(key: int) -> int:
	return (key >> 12) & 4095


static func group_of(key: int) -> int:
	return key >> 24


## Rows of squares along u, then equal rows along v. Returns three ints per rectangle:
## its lowest square, its size along u and its size along v.
static func rects(keys: PackedInt64Array) -> PackedInt64Array:
	keys.sort()
	var found := PackedInt64Array()
	var open: Dictionary[int, int] = {}  # square that would continue a rectangle: its place in found
	var i := 0
	var n := keys.size()
	while i < n:
		var start := keys[i]
		var next := start + 1
		i += 1
		while i < n and keys[i] == next:
			next += 1
			i += 1
		var w := next - start
		var at: int = open.get(start, -1)
		if at >= 0 and found[at + 1] == w:
			found[at + 2] += 1
		else:
			at = found.size()
			found.append(start)
			found.append(w)
			found.append(1)
		open[start + V] = at
	return found
