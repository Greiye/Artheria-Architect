// The tiles of Surfaces (surfaces.gd). code: the vertex colour's alpha.
uniform sampler2DArray surfaces : filter_nearest_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float textured = 1.0;
uniform sampler2DArray surfaces_fine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool fine = false;

int surface_tile(float code) {
	return int(code * 255.0 + 0.5) / 2;
}

// Mid grey leaves the colour as it is. Colours without a tile have full alpha.
vec3 surface(vec3 colour, vec2 uv, int layer) {
	if (layer > 19 || textured < 0.5) return colour;
	if (fine) return colour * texture(surfaces_fine, vec3(uv, float(layer))).r * 1.992;
	return colour * texture(surfaces, vec3(uv, float(layer))).r * 1.992;
}
