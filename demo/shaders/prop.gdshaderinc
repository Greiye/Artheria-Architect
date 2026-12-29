// Furniture. The building's shader feeds its hex colours to ALBEDO unconverted, so
// painted models are lifted to match, or a wood table looks far darker than a wood
// wall. The atlas kits are drawn light already.
uniform sampler2D atlas : source_color, hint_default_white, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform vec3 glow = vec3(0.0);
global uniform float cut_y; // walls-down plane, as in building.gdshader
varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (wy > cut_y) discard;
	ALBEDO = pow(COLOR.rgb * tint, vec3(1.0 / 1.8)) * texture(atlas, UV).rgb;
	EMISSION = glow;
	ROUGHNESS = 0.95;
}
