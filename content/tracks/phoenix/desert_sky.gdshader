shader_type sky;
uniform float mountain_height_scale : hint_range(0.0, 1.0) = 0.3;
uniform vec3 horizon_colour : source_color = vec3(0.70, 0.83, 0.95);
uniform vec3 zenith_colour : source_color = vec3(0.20, 0.48, 0.83);
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.32;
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
float cloud_noise(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.03 + vec2(7.1, 13.7)) * 0.27
		+ noise(p * 4.11 + vec2(19.2, 3.4)) * 0.13 + noise(p * 8.21) * 0.05;
}
void sky() {
	vec3 direction = normalize(EYEDIR);
	vec2 circle = normalize(direction.xz + vec2(0.000001));
	float elevation = direction.y;
	vec3 haze = horizon_colour;
	vec3 colour = mix(haze, zenith_colour, pow(max(elevation, 0.0), 0.45));
	// A stationary horizontal cloud layer gives a few rounded midday clouds.
	// World-direction projection is continuous around the panorama and zenith.
	vec2 cloud_position = direction.xz * 1.8 / max(0.08, elevation) + vec2(8.4, 17.2);
	float density = cloud_noise(cloud_position);
	float threshold = mix(0.78, 0.40, cloud_amount);
	float cloud = smoothstep(threshold, threshold + 0.13, density);
	cloud *= smoothstep(0.08, 0.20, elevation) * step(0.001, cloud_amount);
	vec3 cloud_colour = mix(vec3(0.83, 0.89, 0.96), vec3(1.0, 0.99, 0.97), smoothstep(threshold, threshold + 0.18, density));
	colour = mix(colour, cloud_colour, cloud);
	for (int layer = 0; layer < 3; layer++) {
		float index = float(layer);
		float seed = 13.0 + index * 19.7;
		float profile = ridge(circle, seed);
		// Broad ranges, broken foothills and intervening low saddles.
		float height = (0.035 + profile * (0.18 + index * 0.035) - index * 0.024) * mountain_height_scale;
		float mask = 1.0 - smoothstep(height - 0.0007, height + 0.0007, elevation);
		float rock_elevation = elevation / max(mountain_height_scale, 0.01);
		float folds = noise(circle * 95.0 + vec2(rock_elevation * 180.0, -rock_elevation * 95.0));
		float facets = noise(circle * 28.0 + vec2(rock_elevation * 52.0, rock_elevation * 84.0));
		float scree = noise(circle * 390.0 + rock_elevation * 700.0);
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
