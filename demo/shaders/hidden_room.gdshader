shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 colour : source_color = vec3(0.035, 0.038, 0.05);
// Walls-down cut plane, as in the building shader: the cover sinks to it.
uniform float cut_y = 1000000.0;
instance uniform float shown = 1.0;

void vertex() {
	VERTEX.y = min(VERTEX.y, cut_y - 0.01);
}

void fragment() {
	// Dissolves in a dither, so it stays opaque and needs no sorting.
	if (shown < fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) discard;
	ALBEDO = colour;
}
