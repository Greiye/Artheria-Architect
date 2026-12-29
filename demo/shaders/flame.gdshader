// A flipbook of 8 x 8 flames on a quad that turns to the camera about y.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform sampler2D sheet : filter_linear, repeat_disable;
uniform float fps = 24.0;
global uniform float cut_y; // walls-down plane, as in building.gdshader
varying vec2 fuv;
varying float wy;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 right = normalize(vec3(VIEW_MATRIX[0][0], 0.0, VIEW_MATRIX[2][0]));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 world = centre + right * VERTEX.x * size.x + vec3(0.0, VERTEX.y * size.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	wy = world.y;
	float phase = fract(sin(dot(centre.xz, vec2(12.9898, 78.233))) * 43758.5453) * 64.0;
	float frame = mod(floor(TIME * fps + phase), 64.0);
	vec2 cell = vec2(mod(frame, 8.0), floor(frame / 8.0));
	fuv = (cell + clamp(UV, 0.01, 0.99)) / 8.0; // no bleed from the next frame
}

void fragment() {
	if (wy > cut_y) discard;
	vec4 c = texture(sheet, fuv);
	ALBEDO = c.rgb * 1.6;
	ALPHA = c.a;
}
