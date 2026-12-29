// The ghost of a whole building needs some shading to read as a shape.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.2, 1.0, 0.6, 0.6);
varying vec3 n;

void vertex() {
	n = NORMAL;
}

void fragment() {
	ALBEDO = tint.rgb * (0.55 + 0.35 * n.y + 0.12 * n.x + 0.06 * n.z);
	ALPHA = tint.a;
}
