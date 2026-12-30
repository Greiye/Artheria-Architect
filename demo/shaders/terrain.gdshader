shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 wp;
#ifdef CUTAWAY
#include "res://demo/shaders/cutaway.gdshaderinc"
#endif

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
#ifdef CUTAWAY
	if (!IN_SHADOW_PASS && cut_ground(wp)) discard;  // the ground in front of a cellar
#endif
	vec2 g = abs(fract(wp.xz / 0.5) - 0.5);
	float line = smoothstep(0.46, 0.5, max(g.x, g.y));
	float fade = clamp(1.0 - length(wp.xz) / 90.0, 0.0, 1.0);
	ALBEDO = mix(COLOR.rgb, vec3(0.55, 0.62, 0.45), line * 0.55 * fade);
	ROUGHNESS = 1.0;
}
