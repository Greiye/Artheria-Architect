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

// The looks to choose from (Looks): 0 = atlas, 1 = realistic, 2 = painted.
uniform int look = 0;
uniform sampler2DArray looks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray look_normals : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 look_means[9];
const int LAYER[32] = int[32](2, 2, 2, 2, 0, 1, 1, 2, 8, 8, 4, 3, 3, 7, 7, 7, -1, 2, -1, -1, -1, -1, 4, 4, -1, -1, -1, 6, 1, 5, 2, 6);

varying vec3 wp;
varying vec3 wn;
varying vec3 vcol;
varying vec2 vtile;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR.rgb;
	vtile = UV;
}

void fragment() {
	if (wp.y > cut_y) discard;
#ifdef CUTAWAY
	if (cut_away_or_unshadow(wp, IN_SHADOW_PASS)) discard;
#endif
	vec3 col = vcol;
	int layer = look > 0 && atlas_on > 0.5 ? LAYER[int(vtile.x + 0.5)] : -1;
	if (layer >= 0) {
		vec3 n = normalize(wn);
		vec3 an = abs(n);
		// Along the face and up it, so straw and planks follow a roof's slope.
		vec3 across = an.y > 0.95 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec3 up = cross(n, across);
		vec3 uv = vec3(dot(wp, across), -dot(wp, up), float(layer)) * (look == 1 ? vec3(0.5, 0.5, 1.0) : vec3(0.3, 0.3, 1.0)); // broader strokes
		vec3 ratio = texture(looks, uv).rgb / look_means[layer];
		if (vtile.y < 0.0) ratio = vec3(dot(ratio, vec3(0.2126, 0.7152, 0.0722)));
		if (look == 1) {
			// Paint and catalog colours are bright; scans of real stuff aren't.
			col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, vtile.y < 0.0 ? 0.9 : 0.75) * 0.85;
			vec3 bump = texture(look_normals, uv).rgb * 2.0 - 1.0;
			NORMAL = normalize((VIEW_MATRIX * vec4(across * bump.x + up * bump.y + n * bump.z, 0.0)).xyz);
		}
		col = min(col * ratio * 0.92, vec3(1.0));
	} else if (atlas_on > 0.5) {
		vec3 an = abs(normalize(wn));
		vec2 p = (an.y > an.x && an.y > an.z) ? wp.xz : (an.x > an.z ? wp.zy : wp.xy);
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
	ALBEDO = weather(col, wp, normalize(wn), atlas, atlas_on > 0.5 ? vtile.x : -1.0);
	ROUGHNESS = 0.95;
#ifdef CUTAWAY
	// The back of a face shows only where a wall is cut open: fill the cut.
	if (!FRONT_FACING) {
		ALBEDO = vcol * 0.3;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
#endif
}
