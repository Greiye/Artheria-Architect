shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://demo/shaders/painted.gdshaderinc"

uniform float textured = 1.0;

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
	vec3 c = COLOR.rgb;
	if (textured > 0.5) {
		// Two sizes, turned against each other, so no repeat shows.
		c *= mix(vec3(1.0), strokes(8, wp.xz * 1.3), 0.5);
		c *= mix(vec3(1.0), strokes(8, vec2(wp.x + wp.z, wp.x - wp.z) * 0.2), 0.6);
	}
	ALBEDO = mix(c, vec3(0.55, 0.62, 0.45), line * 0.55 * fade);
	ROUGHNESS = 1.0;
}
