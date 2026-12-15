shader_type spatial;

uniform vec3 centre;
uniform vec3 radius;
uniform vec3 shell : source_color;
uniform vec3 panel : source_color;
uniform vec3 stripe : source_color;
uniform vec3 trim : source_color;
uniform int pattern;
varying vec3 p;

void vertex() {
	// The imported helmet shares the car origin. Front is -Z.
	p = (VERTEX - centre) / radius;
}

float band(float distance_to_line, float half_width) {
	float aa = max(fwidth(distance_to_line) * 0.55, 0.001);
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(distance_to_line));
}

vec3 ribbon(vec3 base, float d, float width, vec3 ink) {
	base = mix(base, trim, band(d, width + 0.047));
	return mix(base, ink, band(d, width));
}

float star_edge(vec2 uv) {
	// Fold five points onto one outer tip and its neighbouring valley.
	float a = mod(atan(uv.x, uv.y + 0.0001) + PI / 5.0, TAU / 5.0) - PI / 5.0;
	return length(uv) * (cos(a) + 2.12 * abs(sin(a)));
}

void fragment() {
	float x = abs(p.x);
	float y = p.y;
	float z = p.z;
	vec3 paint = shell;
	if (pattern == 0) {
		// Rising side panels with a second, narrow speed line.
		float arc = y - 0.31 - 0.38 * z - 0.12 * z * z;
		paint = ribbon(paint, arc, 0.155, panel);
		paint = ribbon(paint, arc + 0.31, 0.04, stripe);
		paint = ribbon(paint, x, 0.13, stripe);
	} else if (pattern == 1) {
		paint = ribbon(paint, y - 0.39, 0.115, panel);
		paint = ribbon(paint, y - 0.09, 0.09, stripe);
		paint = ribbon(paint, x - 0.29, 0.085, panel);
	} else if (pattern == 2) {
		float bolt = y - 0.22 - 0.55 * z + 0.38 * clamp(4.0 * z, 0.0, 1.0);
		paint = ribbon(paint, bolt, 0.19, panel);
		paint = mix(paint, stripe, band(bolt - 0.09, 0.048));
		paint = ribbon(paint, x - 0.48 + 0.35 * z, 0.085, stripe);
	} else if (pattern == 3) {
		paint = ribbon(paint, y - 0.31 - 0.18 * z, 0.15, panel);
		paint = ribbon(paint, x, 0.18, stripe);
		float star = star_edge(vec2(z - 0.21, y - 0.22));
		paint = ribbon(paint, star, 0.53, stripe);
		paint = mix(paint, shell, band(star, 0.31));
	} else if (pattern == 4) {
		paint = ribbon(paint, x, 0.16, panel);
		float wave = y - 0.32 - 0.12 * sin(z * 4.0);
		float checks = sin(z * 24.0) * sin(wave * 24.0);
		float fade = 1.0 - smoothstep(0.08, 0.22, max(fwidth(z), fwidth(wave)));
		vec3 flag = mix(stripe, vec3(0.009), 0.5 + 0.5 * sign(checks) * fade);
		paint = ribbon(paint, wave, 0.193, flag);
	} else if (pattern == 5) {
		float orbit = length(vec2(z - 0.12, y * 1.35 - 0.16));
		paint = ribbon(paint, orbit - 0.69, 0.14, panel);
		paint = ribbon(paint, orbit - 0.43, 0.055, stripe);
		paint = ribbon(paint, x, 0.26, panel);
		paint = mix(paint, stripe, band(x, 0.064));
	} else {
		float sweep = y - 0.37 + 0.24 * z;
		paint = mix(panel, paint, smoothstep(-0.02, 0.02, sweep));
		paint = ribbon(paint, sweep, 0.08, stripe);
		paint = ribbon(paint, x - 0.38 - 0.28 * z, 0.13, panel);
	}
	paint = ribbon(paint, y + 0.49, 0.065, stripe);
	ALBEDO = mix(vec3(0.012), paint, smoothstep(-0.88, -0.83, y));
	ROUGHNESS = 0.29;
	CLEARCOAT = 0.55;
	CLEARCOAT_ROUGHNESS = 0.2;
}
