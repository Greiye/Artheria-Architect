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
varying flat int tile;
varying vec3 at;
varying vec3 side;

#include "../../machines/surfaces.gdshaderinc"

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	tile = surface_tile(COLOR.a);
	if (palette) {
		at = VERTEX * length(MODEL_MATRIX[0].xyz);
		side = NORMAL;
	}
}

void fragment() {
	if (wy > cut_y) discard;
	vec3 c = pow(COLOR.rgb * tint, vec3(1.0 / 1.8));
	if (palette) {
		c *= texture(atlas, UV).rgb;
		vec3 n = abs(side);
		vec2 uv = n.y > n.x && n.y > n.z ? at.xz : n.x > n.z ? at.zy : at.xy;
		c = surface(c, uv, c.r > c.b * 1.6 ? 1 : c.r > c.b * 1.12 ? 4 : 2); // wood, cloth, metal
	} else {
		c = surface(c, UV, tile);
	}
	ALBEDO = c;
	EMISSION = glow;
	ROUGHNESS = 0.95;
}
