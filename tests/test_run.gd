## Counts checks for the suites. A script error in a suite counts as a failure too:
## Godot only prints those and carries on.
class_name TestRun
extends Logger

var passed := 0
var failed := 0


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", name)


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool,
		error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
	if error_type != Logger.ERROR_TYPE_WARNING:
		failed += 1
		print("FAIL error at %s:%d: %s" % [file, line, rationale if rationale != "" else code])


## Milliseconds a call takes.
static func time(what: Callable) -> float:
	var start := Time.get_ticks_usec()
	what.call()
	return (Time.get_ticks_usec() - start) / 1000.0


static func read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func fixture(name: String) -> String:
	return read("res://tests/fixtures/%s.building.json" % name)


## A save or building file as text with sorted keys and rows: order means nothing.
static func canon(data: Variant) -> String:
	var o: Variant = JsonText.parse(JsonText.stringify(data))
	for save: Dictionary in [o, o.get("world", {})]:
		for field: String in ["cells", "walls", "pieces"]:
			if save.has(field):
				var rows: Array = save[field].map(func(r: Array) -> String: return JsonText.stringify(r))
				rows.sort()
				save[field] = rows
	return JSON.stringify(o, "", true, true)


## A block of cell keys, upper corner left out.
static func block(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> Array[int]:
	var keys: Array[int] = []
	for x in range(x0, x1):
		for y in range(y0, y1):
			for z in range(z0, z1):
				keys.append(NodeKey.cell(x, y, z))
	return keys


## Everything the viewer draws from MeshBuilder, empty meshes left out.
static func meshes(world: BuildWorld, hide_above := INF) -> Array[MeshData]:
	var found: Array[MeshData] = [MeshBuilder.build_plain_decor(world, hide_above)]
	for chunk in world.chunks:
		found.append(MeshBuilder.build_chunk(world, chunk, hide_above))
	return found.filter(func(m: MeshData) -> bool: return not m.is_empty())


static func triangles(found: Array[MeshData]) -> int:
	var total := 0
	for m in found:
		total += m.triangles()
	return total


## (lowest, highest) vertex.
static func heights(found: Array[MeshData]) -> Vector2:
	var span := Vector2(INF, -INF)
	for m in found:
		for v in m.vertices:
			span = Vector2(minf(span.x, v.y), maxf(span.y, v.y))
	return span


## Every triangle clockwise seen from the side its normal faces, Godot's front. The
## other way round loses the near faces and turns collision inside out.
static func faces_out(m: MeshData) -> bool:
	for i in range(0, m.indices.size(), 3):
		var a := m.vertices[m.indices[i]]
		var turn := (m.vertices[m.indices[i + 1]] - a).cross(m.vertices[m.indices[i + 2]] - a)
		if turn.length() < 1e-9 or turn.dot(m.normals[m.indices[i]]) >= 0:
			return false
	return not m.is_empty()


## Volume of a closed mesh; its triangles are clockwise, so the signed sum is negated.
static func volume(m: MeshData, skip_tile := -1) -> float:
	var sum := 0.0
	for i in range(0, m.indices.size(), 3):
		if int(m.uvs[m.indices[i]].x) != skip_tile:
			sum -= m.vertices[m.indices[i]].dot(
					m.vertices[m.indices[i + 1]].cross(m.vertices[m.indices[i + 2]])) / 6
	return sum
