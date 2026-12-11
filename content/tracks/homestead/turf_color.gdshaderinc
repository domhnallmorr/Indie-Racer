float turf_hash(vec2 p) {
	vec3 value = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float turf_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(turf_hash(cell), turf_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(turf_hash(cell + vec2(0.0, 1.0)), turf_hash(cell + vec2(1.0)), f.x),
		f.y
	);
}

vec2 turf_rotate(vec2 p) {
	return vec2(dot(p, vec2(0.8, 0.6)), dot(p, vec2(-0.6, 0.8)));
}

vec3 turf_color(vec2 p, vec3 base, vec3 dry, float footprint) {
	vec2 rotated = turf_rotate(p);
	float drainage = turf_noise(rotated * 0.022);
	float mottling = turf_noise(p * 0.16 + 17.0);
	float thatch = mix(turf_noise(rotated * 1.1 + 3.0), 0.5, smoothstep(0.15, 0.85, footprint));
	float dry_mix = smoothstep(0.24, 0.80, drainage * 0.46 + mottling * 0.34 + thatch * 0.20);
	float infield = (1.0 - smoothstep(132.0, 200.0, abs(p.y)))
		* (1.0 - smoothstep(290.0, 390.0, abs(p.x)));
	float mowing = sin((p.x + p.y * 0.12) * 0.34);
	return mix(base, dry, dry_mix) * (0.72 + (thatch - 0.5) * 0.16 + mowing * 0.022 * infield);
}
