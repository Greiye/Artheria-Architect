// Furniture. The building's shader feeds its hex colours to ALBEDO unconverted, so
// painted models are lifted to match, or a wood table looks far darker than a wood
// wall. All wear the tiles of Surfaces. The dungeon kit gets its colours from a palette of
// its own, drawn light already, so there the colour says which tile, and the side a face
// looks at how it lies.
uniform sampler2D atlas : source_color, hint_default_white, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform vec3 glow = vec3(0.0);
global uniform float cut_y; // walls-down plane, as in building.gdshader
varying float wy;
uniform bool palette = false;
uniform vec4 repaint = vec4(0.0); // for models without tiles in their vertex colours
varying flat int tile;
varying vec3 spot;
varying vec3 side;

#include "res://machines/surfaces.gdshaderinc"

#ifdef CUTAWAY
#include "res://demo/shaders/cutaway.gdshaderinc"
#endif

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	tile = surface_tile(COLOR.a);
	if (palette) {
		spot = VERTEX * length(MODEL_MATRIX[0].xyz);
		side = NORMAL;
	}
#ifdef CUTAWAY
	// Goes whole or not at all. The ghost and what the player holds have no anchor (w = 0).
	if (INSTANCE_CUSTOM.w > 0.5 && cut_away_or_unshadow(INSTANCE_CUSTOM.xyz, IN_SHADOW_PASS)) VERTEX = vec3(0.0);
#endif
}

void fragment() {
	if (wy > cut_y) discard;
	vec3 c = pow(COLOR.rgb * tint, vec3(1.0 / 1.8));
	if (palette) {
		c *= texture(atlas, UV).rgb;
		vec3 n = abs(side);
		vec2 uv = n.y > n.x && n.y > n.z ? spot.xz : n.x > n.z ? spot.zy : spot.xy;
		int layer = c.r > c.b * 1.6 ? 1 : c.r > c.b * 1.12 ? 4 : 2; // wood, cloth, metal
		if (repaint.a > 0.5 && layer != 2) c = repaint.rgb * clamp(dot(c, vec3(0.2126, 0.7152, 0.0722)) / 0.5, 0.6, 1.0);
		c = surface(c, uv, layer);
	} else {
		c = surface(c, UV, tile);
	}
	ALBEDO = c;
	EMISSION = glow;
	ROUGHNESS = 0.95;
}
