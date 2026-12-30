shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 colour : source_color = vec3(0.035, 0.038, 0.05);
// Walls-down cut plane, as in the building shader: the cover sinks to it.
global uniform float cut_y;
#include "res://demo/shaders/cutaway.gdshaderinc"
instance uniform float shown = 1.0;
varying vec3 wp;

void vertex() {
	VERTEX.y = min(VERTEX.y, cut_y - 0.002);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (cut_away(wp)) discard;
	// Dissolves in a dither, so it stays opaque and needs no sorting.
	if (shown < fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) discard;
	ALBEDO = colour;
}
