## Smooth roofs: closed low-poly prisms at 30/45/60 degrees. The record is the web
## version's { kind, x0, z0, x1, z1, y, pitch, overhang, color, wallColor } in
## metres, plus an optional "ridge" ("x" or "z"). The web version takes the ridge
## from the longer side, so a turned square gable would lose its direction there.
class_name RoofDef

const PITCHES: Array[int] = [30, 45, 60]
const DEFAULT_OVERHANG := 0.3
const WALL_DEFAULT := "#e4dccb"
const RIDGE_COLOR := "#6f4a2c"
const COLOR_DEFAULT := "#b39a5e"
const BANDS := 6  ## shingle bands per slope, every other one darker

var hip := false
var x0 := 0.0
var z0 := 0.0
var x1 := 0.0
var z1 := 0.0
var y := 0.0
var pitch := 45.0
var overhang := DEFAULT_OVERHANG
var color := COLOR_DEFAULT
var wall_color := WALL_DEFAULT
var paint := ""  ## a colour over the covering
## Asked-for ridge direction, "x" or "z"; "" follows the longer side.
var ridge := ""

# Eaves rectangle.
var a: float:
	get: return x0 - overhang
var b: float:
	get: return x1 + overhang
var c: float:
	get: return z0 - overhang
var d: float:
	get: return z1 + overhang
## Does the ridge run along x? A hip needs it on the longer side or the ends would cross.
var along_x: bool:
	get: return b - a >= d - c - 1e-9 if hip or ridge == "" else ridge == "x"
var slope: float:
	get: return tan(deg_to_rad(pitch))
var rise: float:
	get: return slope * (d - c if along_x else b - a) / 2


static func make(p_hip: bool, rect: Rect2, p_y: float, p_pitch: float, p_ridge := "") -> RoofDef:
	var r := RoofDef.new()
	r.hip = p_hip
	r.set_rect(rect)
	r.y = p_y
	r.pitch = p_pitch
	r.ridge = p_ridge
	return r


func set_rect(rect: Rect2) -> void:
	x0 = rect.position.x
	z0 = rect.position.y
	x1 = rect.end.x
	z1 = rect.end.y


func copy() -> RoofDef:
	return from_json(to_json())


## Roof surface height above a point, or -INF outside the roof.
func top_at(x: float, z: float) -> float:
	var dx := minf(x - a, b - x)
	var dz := minf(z - c, d - z)
	if dx < 0 or dz < 0:
		return -INF
	return y + slope * (minf(dx, dz) if hip else dz if along_x else dx)


## Which way the slope under a point faces. Up for a point that is not on one, such as on a gable end.
func normal_at(p: Vector3) -> Vector3:
	if absf(top_at(p.x, p.z) - p.y) > 0.05:
		return Vector3.UP
	var dx := minf(p.x - a, b - p.x)
	var dz := minf(p.z - c, d - p.z)
	var over_x := dx < dz if hip else not along_x
	var out := Vector3(signf(p.x - (a + b) / 2), 0, 0) if over_x else Vector3(0, 0, signf(p.z - (c + d) / 2))
	return (out * slope + Vector3.UP).normalized()


## Slope area, for the price.
func area() -> float:
	return (b - a) * (d - c) / cos(deg_to_rad(pitch))


## Roof colour for a building material.
static func color_for(mat: String) -> String:
	return {"thatch": "#b39a5e", "brick": "#9c5a44", "stone": "#5d6a72", "wood": "#7a5a3e"}.get(
			mat, Catalog.materials[mat].color)


static func _uv_for(css: String) -> Vector2:
	var name: String = {"#b39a5e": "thatch", "#9c5a44": "roof_tile", "#5d6a72": "slate",
			"#7a5a3e": "wood_dark"}.get(css.to_lower(), "")
	var tile := BuilderCatalog.tile_index(name) if name != "" else -1
	if tile < 0:
		for mat in Catalog.MATERIAL_ORDER:
			if Catalog.materials[mat].color.to_lower() == css.to_lower():
				tile = BuilderCatalog.tile_for_material(mat)
				break
	if tile < 0:
		tile = BuilderCatalog.tile_for_color(css)
	return Vector2(tile, BuilderCatalog.TILE_LUM[tile])


## Null for a record this version can't read.
static func from_json(o: Variant) -> RoofDef:
	if not o is Dictionary:
		return null
	for key: String in ["x0", "x1", "z0", "z1", "y"]:
		if not JsonText.is_num(o.get(key)):
			return null
	var r := make(JsonText.text(o.get("kind")) == "hip", Rect2(), o.y, JsonText.num(o.get("pitch"), 45))
	r.x0 = o.x0
	r.x1 = o.x1
	r.z0 = o.z0
	r.z1 = o.z1
	r.overhang = JsonText.num(o.get("overhang"), DEFAULT_OVERHANG)
	r.color = JsonText.text(o.get("color"), COLOR_DEFAULT)
	r.wall_color = JsonText.text(o.get("wallColor"), WALL_DEFAULT)
	r.paint = JsonText.text(o.get("paint"))
	var way := JsonText.text(o.get("ridge"))
	r.ridge = way if way == "x" or way == "z" else ""
	return r if r.b > r.a and r.d > r.c and r.pitch > 0 and r.pitch < 85 else null


func to_json() -> Dictionary:
	var o := {"kind": "hip" if hip else "gable", "x0": x0, "z0": z0, "x1": x1, "z1": z1, "y": y,
			"pitch": pitch, "overhang": overhang, "color": color, "wallColor": wall_color}
	if ridge != "":
		o["ridge"] = ridge
	if paint != "":
		o["paint"] = paint
	return o


# ---------- mesh ----------
static func mesh(roofs: Array) -> MeshData:
	var m := MeshData.new()
	for r: RoofDef in roofs:
		r._add_to(m)
	return m


## Convex polygon, turned so its front is on the outward side.
static func _face(m: MeshData, outward: Vector3, css: String, shade: float, uv: Vector2, pts: Array) -> void:
	# The last band of a hip end is a triangle: drop the doubled corner.
	var loop := PackedVector3Array()
	for i in pts.size():
		if (pts[i] as Vector3).distance_to(pts[(i + 1) % pts.size()]) > 1e-5:
			loop.append(pts[i])
	if loop.size() < 3:
		return
	var normal := (loop[1] - loop[0]).cross(loop[2] - loop[0])
	if normal.length() < 1e-9:
		return  # a pyramid's ridge has no length
	normal = normal.normalized()
	if normal.dot(outward) < 0:
		loop.reverse()
		normal = -normal
	var col := BuilderCatalog.color(css, Color.BLACK)
	m.face(loop, normal, Color(col.r * shade, col.g * shade, col.b * shade), uv)


func _add_to(m: MeshData) -> void:
	# Work in (along the ridge, across it) and turn at the end.
	var ax := along_x
	var u0 := a if ax else c
	var u1 := b if ax else d
	var v0 := c if ax else a
	var v1 := d if ax else b
	var mid := (v0 + v1) / 2
	var top := y + rise
	var inset := (v1 - v0) / 2 if hip else 0.0
	var s := slope
	var p := func(u: float, h: float, v: float) -> Vector3: return Vector3(u, h, v) if ax else Vector3(v, h, u)
	var r0: Vector3 = p.call(u0 + inset, top, mid)
	var r1: Vector3 = p.call(u1 - inset, top, mid)
	var tile := _uv_for(color)
	var css := color
	if paint != "":  # see BuilderCatalog.look
		css = paint
		tile.y = -tile.y
	var slope_face := func(outward: Vector3, e0: Vector3, e1: Vector3, t1: Vector3, t0: Vector3) -> void:
		for i in BANDS:
			var from := i / float(BANDS)
			var to := (i + 1) / float(BANDS)
			_face(m, outward, css, 1.0 if i % 2 == 0 else 0.85, tile,
					[e0.lerp(t0, from), e1.lerp(t1, from), e1.lerp(t1, to), e0.lerp(t0, to)])

	slope_face.call(p.call(0, 1, -s), p.call(u0, y, v0), p.call(u1, y, v0), r1, r0)
	slope_face.call(p.call(0, 1, s), p.call(u0, y, v1), p.call(u1, y, v1), r1, r0)
	var wall := _uv_for(wall_color)
	if hip:
		slope_face.call(p.call(-s, 1, 0), p.call(u0, y, v0), p.call(u0, y, v1), r0, r0)
		slope_face.call(p.call(s, 1, 0), p.call(u1, y, v0), p.call(u1, y, v1), r1, r1)
	else:
		_face(m, p.call(-1, 0, 0), wall_color, 1, wall, [p.call(u0, y, v0), p.call(u0, y, v1), r0])
		_face(m, p.call(1, 0, 0), wall_color, 1, wall, [p.call(u1, y, v0), p.call(u1, y, v1), r1])
	_face(m, Vector3.DOWN, wall_color, 0.9, wall,
			[p.call(u0, y, v0), p.call(u1, y, v0), p.call(u1, y, v1), p.call(u0, y, v1)])

	# Ridge cap: a slim prism over the ridge, 4 cm proud of both slopes.
	if u1 - u0 - 2 * inset < 1e-6:
		return
	const HALF := 0.14
	const LIFT := 0.04
	var dark := BuilderCatalog.tile_index("wood_dark")
	var wood := Vector2(dark, BuilderCatalog.TILE_LUM[dark])
	var c0 := u0 + inset
	var c1 := u1 - inset
	var low := top + LIFT - HALF * s
	var h0: Vector3 = p.call(c0, top + LIFT, mid)
	var h1: Vector3 = p.call(c1, top + LIFT, mid)
	for side: int in [-1, 1]:
		_face(m, p.call(0, 1, side * s), RIDGE_COLOR, 1, wood,
				[p.call(c0, low, mid + side * HALF), p.call(c1, low, mid + side * HALF), h1, h0])
	_face(m, p.call(-1, 0, 0), RIDGE_COLOR, 1, wood, [p.call(c0, low, mid - HALF), p.call(c0, low, mid + HALF), h0])
	_face(m, p.call(1, 0, 0), RIDGE_COLOR, 1, wood, [p.call(c1, low, mid - HALF), p.call(c1, low, mid + HALF), h1])


## Distance along a ray to the roof, or INF.
func raycast(o: Vector3, dir: Vector3, max_t: float) -> float:
	# Clip to the bounding box first so far rays stay cheap.
	var t0 := 0.0
	var t1 := max_t
	var lo := Vector3(a, y, c)
	var hi := Vector3(b, y + rise, d)
	for i in 3:
		if absf(dir[i]) < 1e-9:
			if o[i] < lo[i] or o[i] > hi[i]:
				return INF
			continue
		var p := (lo[i] - o[i]) / dir[i]
		var q := (hi[i] - o[i]) / dir[i]
		t0 = maxf(t0, minf(p, q))
		t1 = minf(t1, maxf(p, q))
	# March to the first point inside the prism, then halve the last step.
	var t := t0 + 1e-6
	while t <= t1:
		if _inside(o + dir * t):
			var near := maxf(t0, t - 0.05)
			var far := t
			for i in 8:
				var m := (near + far) / 2
				if _inside(o + dir * m):
					far = m
				else:
					near = m
			return far
		t += 0.05
	return INF


func _inside(p: Vector3) -> bool:
	return p.y >= y and p.y <= top_at(p.x, p.z)


## The roof as a hollow shell of 0.5 m blocks, for games whose reader has no
## smooth roofs.
func shell_cells() -> Array[Vector3i]:
	const C := Catalog.CELL
	var y0 := roundi(y / C)
	var filled := {}  # columns: (x, z) to the first empty level
	for x in range(floori(a / C), ceili(b / C) + 1):
		for z in range(floori(c / C), ceili(d / C) + 1):
			var top := top_at((x + 0.5) * C, (z + 0.5) * C)
			if top > -INF:
				filled[Vector2i(x, z)] = maxi(y0, floori(top / C - 0.5 + 1e-9) + 1)
	var cells: Array[Vector3i] = []
	for at: Vector2i in filled:
		var inner := mini(mini(filled.get(at + Vector2i.LEFT, y0), filled.get(at + Vector2i.RIGHT, y0)),
				mini(filled.get(at + Vector2i.UP, y0), filled.get(at + Vector2i.DOWN, y0)))
		inner = mini(inner, filled[at] - 1)
		for level in range(y0, filled[at]):
			if level == y0 or level >= inner:
				cells.append(Vector3i(at.x, level, at.y))
	return cells


## Quarter turns about the origin, then a shift (metres).
func turned(r: int, by := Vector3.ZERO) -> RoofDef:
	var o := copy()
	var p := QuarterTurn.point(x0, z0, r)
	var q := QuarterTurn.point(x1, z1, r)
	o.x0 = minf(p.x, q.x) + by.x
	o.x1 = maxf(p.x, q.x) + by.x
	o.z0 = minf(p.y, q.y) + by.z
	o.z1 = maxf(p.y, q.y) + by.z
	o.y = y + by.y
	if not hip:
		o.ridge = "x" if along_x != (posmod(r, 2) == 1) else "z"
	return o
