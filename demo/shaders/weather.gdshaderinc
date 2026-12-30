// Decay and overgrowth over a finished surface colour. Levels come from
// WeatherView; see core/weathering.gd for how they are stored.
uniform sampler2DArray weather_map : filter_linear, repeat_disable;
uniform sampler2D weather_noise : filter_nearest, repeat_enable;
uniform vec3 weather_origin = vec3(0.0); // cells
uniform vec3 weather_size = vec3(0.0);   // cells; zero = nothing painted

// Include painted.gdshaderinc first.
// wp, wn: world position and normal. tile: the surface's tile, -1 = none.
vec3 weather(vec3 col, vec3 wp, vec3 wn, float tile) {
	if (weather_size.x < 0.5) return col;
	// Half a cell out from the surface: the air this side of the wall.
	vec3 at = (wp + wn * 0.25) * 2.0 - weather_origin;
	if (any(lessThan(at, vec3(0.0))) || any(greaterThan(at, weather_size))) return col;
	float level = at.y - 0.5, low = floor(level);
	vec2 uv = at.xz / weather_size.xz;
	vec2 age = mix(textureLod(weather_map, vec3(uv, max(low, 0.0)), 0.0).rg,
			textureLod(weather_map, vec3(uv, min(low + 1.0, weather_size.y - 1.0)), 0.0).rg,
			level - low);
	if (age.x + age.y < 0.01) return col;

	vec3 an = abs(wn);
	bool flat_face = an.y > an.x && an.y > an.z;
	vec2 p = flat_face ? wp.xz : (an.x > an.z ? wp.zy : wp.xy);
	vec3 n = textureLod(weather_noise, p / 8.0, 0.0).rgb;

	float decay = age.x;
	if (decay > 0.01) {
		// Worn patches show what is under the finish: brick behind plaster,
		// rust on iron, rot in wood, broken stone.
		int under = -1;
		vec3 bare = vec3(0.0);
		if (tile == 10.0) { under = 3; bare = vec3(0.66, 0.35, 0.25); }
		else if (tile == 13.0 || tile == 15.0) { under = 7; bare = vec3(0.45, 0.26, 0.15); }
		else if (tile == 33.0) { under = 7; bare = vec3(0.33, 0.62, 0.52); } // copper goes green
		else if (tile == 4.0) { under = 1; bare = vec3(0.30, 0.20, 0.12); }
		else if (tile == 0.0 || tile == 31.0) { under = 2; bare = vec3(0.38, 0.37, 0.34); }
		float worn = decay * 0.75 - n.r - 0.05 + (n.b - 0.5) * 0.12;
		if (under >= 0 && worn > 0.0) {
			// A dark lip makes the patch look sunk in.
			col = bare * strokes(under, p) * (worn < 0.03 ? 0.45 : 0.95);
		}
		// Grime in the patches' surroundings, running down walls.
		float run = flat_face ? n.r : textureLod(weather_noise, vec2(p.x / 2.0, p.y / 24.0), 0.0).r;
		col *= 1.0 - decay * (0.12 + 0.4 * smoothstep(0.4, 0.75, run)) * (0.75 + 0.5 * n.b);
		// Cracks, widening with age.
		float crack = n.g - (decay - 0.25) * 0.05 * smoothstep(0.7, 0.4, n.r);
		if (crack < 0.0) col *= 0.45;
	}

	float growth = age.y;
	if (growth > 0.01) {
		// Moss likes tops and sheds from undersides.
		float cover = growth * (0.72 + 0.14 * wn.y) - (1.0 - n.r) - 0.06 + (n.b - 0.5) * 0.22;
		if (cover > 0.0) {
			vec3 moss = strokes(8, p + 0.5) * vec3(0.24, 0.34, 0.13);
			moss *= 0.8 + 0.5 * n.b;
			// Thick in the middle, thin and dark at the rim.
			col = cover < 0.045 ? mix(col, moss, 0.5) * 0.6 : moss * (0.85 + min(cover, 0.4) * 0.6);
		} else {
			col = mix(col, col * vec3(0.72, 0.86, 0.6), growth * 0.7); // green stain
		}
	}
	return col;
}
