shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://machines/surfaces.gdshaderinc"

uniform int look = 0;
uniform sampler2DArray looks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 look_means[9];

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
	// Two sizes of one tile, turned against each other, so no repeat shows.
	vec3 c = mix(COLOR.rgb, surface(COLOR.rgb, wp.xz * 0.5, 6), 0.45);
	c = mix(c, surface(c, vec2(wp.x + wp.z, wp.x - wp.z) * 0.083, 3), 0.25);
	if (look > 0) {
		vec3 g1 = texture(looks, vec3(wp.xz * 0.4, 8.0)).rgb / look_means[8];
		vec3 g2 = texture(looks, vec3(vec2(wp.x + wp.z, wp.x - wp.z) * 0.06, 8.0)).rgb / look_means[8];
		c = COLOR.rgb * mix(vec3(1.0), g1, look == 1 ? 0.8 : 0.5) * mix(vec3(1.0), g2, 0.6);
		if (look == 1) c = mix(vec3(dot(c, vec3(0.3333))), c, 0.7) * 0.8;
	}
	ALBEDO = mix(c, vec3(0.55, 0.62, 0.45), line * 0.55 * fade);
	ROUGHNESS = 1.0;
}
