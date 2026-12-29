// Boxes that show where something will go.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.2, 1.0, 0.6, 0.45);

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
