// Automatic cutaway: the same rules as core/cutaway.gd, for each pixel. CutView sets
// the globals. Size 0 = nothing is cut.
global uniform sampler2D cutaway_map; // Cutaway.columns, a texel each
global uniform vec4 cutaway_box; // first column x, z, then columns across x, z
global uniform vec2 cutaway_height; // floor and top of the room
global uniform vec3 cutaway_eye;

const float CUT_C = 0.5;
const float CUT_STUB = 0.35;
const float CUT_WALL = 0.2;
const float CUT_SLACK = 0.03;
const float CUT_OUTSIDE = -1000.0;

vec4 cut_column(vec2 cell) {
	vec2 at = cell - cutaway_box.xy;
	if (any(lessThan(at, vec2(0.0))) || any(greaterThanEqual(at, cutaway_box.zw))) return vec4(CUT_OUTSIDE, 0.0, 0.0, 0.0);
	return texelFetch(cutaway_map, ivec2(at + 0.5), 0);
}

float cut_ceiling(vec2 cell, vec3 at) {
	vec4 c = cut_column(cell);
	return c.r + dot(at.xz - (cell + 0.5) * CUT_C, c.ba);
}

bool cut_above(vec3 p) {
	return p.y > cutaway_height.y + (cutaway_eye.y > cutaway_height.y ? -0.02 : 0.02)
			&& cut_column(floor(p.xz / CUT_C)).g > 0.5;
}

bool cut_in(vec3 p) {
	vec2 cell = floor(p.xz / CUT_C);
	float slack = cutaway_eye.y > cut_ceiling(cell, cutaway_eye) ? CUT_SLACK : -CUT_SLACK;
	return p.y + slack < cut_ceiling(cell, p);
}

bool cut_blocks(vec3 p) {
	vec3 d = p - cutaway_eye;
	bool x_in = cut_in(p - vec3(sign(d.x) * CUT_WALL, 0.0, 0.0));
	bool z_in = cut_in(p - vec3(0.0, 0.0, sign(d.z) * CUT_WALL));
	if (cut_in(p)) return !(x_in && z_in);
	if (x_in || z_in) return false;
	d = mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5)));
	vec3 t0 = (vec3(cutaway_box.x * CUT_C, cutaway_height.x, cutaway_box.y * CUT_C) - p) / d;
	vec3 t1 = (vec3((cutaway_box.x + cutaway_box.z) * CUT_C, cutaway_height.y,
			(cutaway_box.y + cutaway_box.w) * CUT_C) - p) / d;
	vec3 lo = min(t0, t1);
	vec3 hi = max(t0, t1);
	float from = max(max(lo.x, max(lo.y, lo.z)), 0.0);
	float to = min(hi.x, min(hi.y, hi.z));
	if (from >= to) return false;
	vec2 cell = floor((p.xz + d.xz * (from + 1e-5)) / CUT_C);
	vec2 way = vec2(d.x > 0.0 ? 1.0 : -1.0, d.z > 0.0 ? 1.0 : -1.0);
	vec2 next = ((cell + max(way, 0.0)) * CUT_C - p.xz) / d.xz;
	vec2 span = CUT_C / abs(d.xz);
	int most = int(cutaway_box.z + cutaway_box.w);
	for (int i = 0; i < most; i++) {
		float end = min(min(next.x, next.y), to);
		vec3 a = p + d * from;
		vec3 b = p + d * end;
		if (a.y < cut_ceiling(cell, a) || b.y < cut_ceiling(cell, b)) return true;
		if (end >= to) return false;
		from = end;
		if (next.x < next.y) {
			next.x += span.x;
			cell.x += way.x;
		} else {
			next.y += span.y;
			cell.y += way.y;
		}
	}
	return false;
}

bool cut_ground(vec3 p) {
	return cutaway_box.z > 0.5 && p.y > cutaway_height.x + CUT_STUB && cut_blocks(p);
}

bool cut_away(vec3 p) {
	return cutaway_box.z > 0.5 && (cut_above(p) || cut_ground(p));
}

// In a shadow pass only the roof goes: then shadows stand still while the camera turns.
bool cut_away_or_unshadow(vec3 p, bool shadow) {
	if (!shadow) return cut_away(p);
	return cutaway_box.z > 0.5 && cut_above(p);
}
