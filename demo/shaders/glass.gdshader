// Glass: a tint and leaded panes, a quarter metre across. No screen or depth reads and
// no shadow of its own, so a pane costs what a pool's surface does.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

global uniform float cut_y;

#ifdef CUTAWAY
#include "res://demo/shaders/cutaway.gdshaderinc"
#endif

varying vec3 wp;
varying vec3 wn;
varying vec3 sp; // where the panes are laid out: the world, or at rest for blocks that move

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	sp = COLOR.a < 0.5 ? VERTEX : wp;
	if (COLOR.a < 0.5) wn = NORMAL;
}

void fragment() {
	if (wp.y > cut_y) discard;
#ifdef CUTAWAY
	if (cut_away(wp)) discard;
#endif
	vec3 n = normalize(wn);
	vec3 across = abs(n.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : normalize(vec3(n.z, 0.0, -n.x));
	vec2 p = vec2(dot(sp, across), dot(sp, cross(n, across))) * 4.0;
	// Lead between the panes, fading where it would be thinner than a pixel.
	vec2 d = abs(fract(p) - 0.5);
	float wide = max(fwidth(p.x), fwidth(p.y));
	float lead = smoothstep(0.455 - wide, 0.47, max(d.x, d.y)) * clamp(0.06 / wide, 0.0, 1.0);
	float grazing = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = mix(COLOR.rgb * 0.9, vec3(0.16, 0.17, 0.19), lead);
	ALPHA = mix(0.3 + 0.35 * grazing * grazing, 0.95, lead);
	ROUGHNESS = 0.9;
}
