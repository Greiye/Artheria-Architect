// Everything built, in one material: vertex colour times a painted texture, laid
// over the world along each face.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform float textured = 1.0;
// Walls-down plane (world y), 1e6 = walls up. MeshBuilder leaves out what lies
// wholly above it; this slices door frames and other tall pieces at the plane.
global uniform float cut_y;

#include "res://demo/shaders/painted.gdshaderinc"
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
	vec3 n = normalize(wn);
	if (textured > 0.5) {
		vec3 marks = strokes(LAYER[int(vtile.x + 0.5)], on_face(sp, n));
		// Painted (negative): only light and dark, or straw's yellow would dirty a blue.
		if (vtile.y < 0.0) marks = vec3(dot(marks, vec3(0.2126, 0.7152, 0.0722)));
		col = min(col * marks * 0.92, vec3(1.0));
	}
	ALBEDO = weather(col, sp, n, textured > 0.5 ? vtile.x : -1.0);
	ROUGHNESS = 0.95;
#ifdef CUTAWAY
	// The back of a face shows only where a wall is cut open: fill the cut.
	if (!FRONT_FACING) {
		ALBEDO = vcol * 0.3;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
#endif
}
