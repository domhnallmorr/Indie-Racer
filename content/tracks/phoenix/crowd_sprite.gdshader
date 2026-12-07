shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float light_level : hint_range(0.0, 1.0) = 1.0;

varying vec4 spectator;
varying vec3 shirt;

void vertex() {
	spectator = INSTANCE_CUSTOM;
	shirt = COLOR.rgb;
}

bool box(vec2 p, vec2 lo, vec2 hi) {
	return all(greaterThanEqual(p, lo)) && all(lessThanEqual(p, hi));
}

void fragment() {
	// A small, transparent seated-person sprite drawn directly on a quad.
	// Quantized UVs keep the silhouettes readable in the game's retro style.
	vec2 p = (floor(UV * vec2(32.0, 48.0)) + 0.5) / vec2(32.0, 48.0);
	p.x += (spectator.y - 0.5) * 0.06;
	vec3 skin = mix(vec3(0.31, 0.18, 0.12), vec3(0.91, 0.68, 0.49), spectator.x);
	vec3 colour = shirt;
	bool filled = false;
	// Head, ears, hair and optional cap.
	vec2 head = (p - vec2(0.5, 0.18)) / vec2(0.14, 0.105);
	if (dot(head, head) < 1.0 || box(p, vec2(0.33, 0.16), vec2(0.67, 0.21))) {
		filled = true;
		colour = skin;
		if (p.y < 0.135) colour = mix(vec3(0.09, 0.065, 0.045), shirt * 0.7, step(0.45, spectator.z));
	}
	if (spectator.z > 0.45 && box(p, vec2(0.32, 0.10), vec2(0.71, 0.145))) {
		filled = true;
		colour = shirt * 0.72;
	}
	if (box(p, vec2(0.45, 0.26), vec2(0.56, 0.32))) { filled = true; colour = skin; }
	// Shirt tapers at the waist; sleeves and forearms rest toward the knees.
	if (p.y >= 0.31 && p.y <= 0.63 && abs(p.x - 0.5) < mix(0.23, 0.17, (p.y - 0.31) / 0.32)) {
		filled = true;
		colour = shirt * (p.x < 0.37 ? 0.72 : 1.0);
	}
	if (box(p, vec2(0.20, 0.34), vec2(0.31, 0.49)) || box(p, vec2(0.69, 0.34), vec2(0.80, 0.49))) {
		filled = true; colour = shirt * 0.85;
	}
	if (box(p, vec2(0.23, 0.48), vec2(0.34, 0.65)) || box(p, vec2(0.66, 0.48), vec2(0.77, 0.65))) {
		filled = true; colour = skin;
	}
	// Seated lap and separated trouser legs, with dark shoes at deck level.
	if (box(p, vec2(0.30, 0.62), vec2(0.70, 0.74)) ||
		box(p, vec2(0.31, 0.72), vec2(0.45, 0.92)) || box(p, vec2(0.55, 0.72), vec2(0.69, 0.92))) {
		filled = true;
		colour = mix(vec3(0.12, 0.17, 0.23), vec3(0.48, 0.43, 0.33), spectator.w);
	}
	if (box(p, vec2(0.26, 0.92), vec2(0.46, 0.98)) || box(p, vec2(0.54, 0.92), vec2(0.74, 0.98))) {
		filled = true; colour = vec3(0.075, 0.07, 0.065);
	}
	if (!filled) discard;
	ALBEDO = colour * (0.87 * light_level);
}
