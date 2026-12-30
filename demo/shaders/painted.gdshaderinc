// The painted textures of what is built, and grass (tools/gen-painted.py).
uniform sampler2DArray painted : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;

// Layers: planks, dark planks, stone, brick, plaster, thatch, marble, iron, grass, slates,
// clay tiles. By tile of BuilderCatalog.TILES; those never seen on a building make do with
// plaster. Copper wears iron's plates in its own colour.
const int LAYER[35] = int[35](2, 2, 2, 2, 0, 1, 1, 2, 8, 8, 4, 10, 3, 7, 7, 7,
		4, 2, 4, 4, 4, 4, 4, 4, 4, 4, 4, 6, 1, 5, 2, 6, 9, 7, 4);

// What to multiply a colour by. A repeat is 3.3 m.
vec3 strokes(int layer, vec2 p) {
	return texture(painted, vec3(p * 0.3, float(layer))).rgb * 1.99;
}

// Where a point lies on its face: along it, and down it, so straw and planks follow a
// roof's slope.
vec2 on_face(vec3 wp, vec3 n) {
	vec3 across = abs(n.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : normalize(vec3(n.z, 0.0, -n.x));
	return vec2(dot(wp, across), -dot(wp, cross(n, across)));
}
