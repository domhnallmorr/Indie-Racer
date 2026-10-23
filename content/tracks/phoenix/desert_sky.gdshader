shader_type sky;
// Continuous 360-degree authored Sonoran-style mountain backdrop. Circular
// sampling avoids a panorama seam; no photographs or city texture are used.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}
float ridge(vec2 circle, float seed) {
	vec2 p = circle * 5.0 + vec2(seed, seed * 0.47);
	return noise(p) * 0.58 + noise(p * 2.7) * 0.25
		+ noise(p * 7.3) * 0.12 + noise(p * 19.0) * 0.05;
}
void sky() {
	vec3 direction = normalize(EYEDIR);
	vec2 circle = normalize(direction.xz + vec2(0.000001));
	float elevation = direction.y;
	vec3 haze = vec3(0.72, 0.69, 0.65);
	vec3 colour = mix(haze, vec3(0.29, 0.48, 0.67), smoothstep(0.0, 0.55, elevation));
	// Sparse high, pale wisps leave the arid horizon unobscured.
	float cloud = smoothstep(0.68, 0.84, noise(direction.xz * 8.0 / max(0.15, elevation)));
	colour = mix(colour, vec3(0.80, 0.82, 0.81), cloud * 0.16 * smoothstep(0.18, 0.5, elevation));
	for (int layer = 0; layer < 3; layer++) {
		float index = float(layer);
		float seed = 13.0 + index * 19.7;
		float profile = ridge(circle, seed);
		// Broad ranges, broken foothills and intervening low saddles.
		float height = 0.035 + profile * (0.18 + index * 0.035) - index * 0.024;
		float mask = 1.0 - smoothstep(height - 0.0007, height + 0.0007, elevation);
		float folds = noise(circle * 95.0 + vec2(elevation * 180.0, -elevation * 95.0));
		float facets = noise(circle * 28.0 + vec2(elevation * 52.0, elevation * 84.0));
		float scree = noise(circle * 390.0 + elevation * 700.0);
		vec3 rock = mix(vec3(0.57, 0.54, 0.55), vec3(0.38, 0.31, 0.26), index * 0.5);
		rock += (facets - 0.5) * 0.07;
		rock += (folds - 0.5) * (0.025 + index * 0.027);
		rock += (scree - 0.5) * 0.018 * index;
		float foot_haze = (1.0 - smoothstep(-0.01, height, elevation)) * 0.4;
		rock = mix(rock, haze, foot_haze + (2.0 - index) * 0.1);
		colour = mix(colour, rock, mask);
	}
	COLOR = colour;
}
