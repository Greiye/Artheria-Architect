// Everything built, in one material: vertex colour times a Delta atlas tile, laid
// over the world from the side a face looks at.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform float atlas_on = 1.0;
// Walls-down plane (world y), 1e6 = walls up. MeshBuilder leaves out what lies
// wholly above it; this slices door frames and other tall pieces at the plane.
global uniform float cut_y;

#include "res://demo/shaders/weather.gdshaderinc"
#ifdef CUTAWAY
#include "res://demo/shaders/cutaway.gdshaderinc"
#endif

varying vec3 wp;
varying vec3 wn;
varying vec3 sp; // where the texture is laid out: the world, or at rest for blocks that move
varying vec3 vcol;
varying vec2 vtile;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	sp = COLOR.a < 0.5 ? VERTEX : wp;
	if (COLOR.a < 0.5) wn = NORMAL;
	vcol = COLOR.rgb;
	vtile = UV;
}

void fragment() {
	if (wp.y > cut_y) discard;
#ifdef CUTAWAY
	if (cut_away_or_unshadow(wp, IN_SHADOW_PASS)) discard;
#endif
	vec3 col = vcol;
	if (atlas_on > 0.5) {
		vec3 an = abs(normalize(wn));
		vec2 p = (an.y > an.x && an.y > an.z) ? sp.xz : (an.x > an.z ? sp.zy : sp.xy);
		vec2 cell = fract(p * 0.5); // one 64px tile per 2 m = 32 texels/m
		float tile = vtile.x;
		vec2 uv = (vec2(mod(tile, 8.0), floor(tile / 8.0)) + cell) / 8.0;
		vec3 sampled = texture(atlas, uv).rgb;
		// Clamp the ratio at 1: above it a tile's strongest channel (thatch gold,
		// plaster cream) goes past white and sunny faces lose their texture.
		// Painted (negative): only its light and dark, or blue on wood would be black.
		if (vtile.y < 0.0) sampled = vec3(dot(sampled, vec3(0.2126, 0.7152, 0.0722)));
		col *= clamp(sampled / max(abs(vtile.y), 0.05), vec3(0.0), vec3(1.0));
	}
	ALBEDO = weather(col, sp, normalize(wn), atlas, atlas_on > 0.5 ? vtile.x : -1.0);
	ROUGHNESS = 0.95;
#ifdef CUTAWAY
	// The back of a face shows only where a wall is cut open: fill the cut.
	if (!FRONT_FACING) {
		ALBEDO = vcol * 0.3;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
#endif
}
