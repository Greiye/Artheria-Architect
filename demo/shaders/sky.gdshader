shader_type sky;
uniform vec3 zenith : source_color = vec3(0.4, 0.6, 0.8);
uniform vec3 horizon : source_color = vec3(0.8, 0.85, 0.87);
uniform vec3 disc : source_color = vec3(1.0);
uniform vec3 to_light = vec3(0.0, 1.0, 0.0);
uniform float night = 0.0;

float star(vec3 d) {
	vec3 cell = floor(d * 90.0);
	float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	return step(0.997, h) * smoothstep(0.5, 0.1, length(fract(d * 90.0) - 0.5));
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	COLOR = mix(horizon, zenith, pow(up, 0.45));
	float c = dot(EYEDIR, to_light);
	COLOR += disc * (smoothstep(0.9994, 0.9997, c) + 0.18 * pow(max(c, 0.0), 24.0) * (1.0 - night));
	COLOR += vec3(0.8, 0.87, 1.0) * star(EYEDIR) * smoothstep(0.35, 0.9, night) * smoothstep(0.0, 0.2, up);
}
