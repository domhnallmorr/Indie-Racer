// Ground coordinates in metres. Rotate one sample of each pair to break up tiling.
vec2 turf_rotate(vec2 p) {
	return vec2(dot(p, vec2(0.8, 0.6)), dot(p, vec2(-0.6, 0.8)));
}

const float TURF_BLADE_SCALE = 1.55;

vec3 turf_fine(sampler2D image, vec2 p, out float blade_height) {
	vec3 blades = texture(image, p / TURF_BLADE_SCALE).rgb;
	blade_height = blades.g;
	return mix(blades, texture(image, turf_rotate(p) / 3.25 + vec2(0.31, 0.67)).rgb, 0.42);
}

// Keep structure at TV distances, where the fine blades average out in the mipmaps.
vec3 turf_field(sampler2D image, vec2 p) {
	return mix(texture(image, p / 6.7).rgb,
		texture(image, turf_rotate(p) / 10.7 + vec2(0.33, 0.79)).rgb, 0.98 / 1.70);
}

float turf_field_weight(vec2 p) {
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	return mix(0.25, 1.0, smoothstep(0.003, 0.025, footprint));
}

// Full-colour grass textures already include the local hue.
vec3 turf_sample(sampler2D image, vec2 p) {
	float blade_height;
	return mix(turf_fine(image, p, blade_height), turf_field(image, p), 0.70 * turf_field_weight(p));
}

// Tinted materials use the raw green channel, centred on the mean of grass.png.
float turf_grain(sampler2D image, vec2 p) {
	// A linear albedo needs more contrast to give the same visible grain after gamma correction.
	float contrast = OUTPUT_IS_SRGB ? 1.70 : 3.0;
	return (turf_field(image, p).g - 0.414) * contrast * turf_field_weight(p);
}

float turf_blades(sampler2D image, vec2 p, out float blade_height) {
	return 1.0 + (turf_fine(image, p, blade_height).g - 0.414) * 1.16;
}

float turf_fibres(sampler2D image, vec2 p) {
	float blade_height;
	return turf_blades(image, p, blade_height) * (1.0 + turf_grain(image, p));
}

float turf_stripes(vec2 p) {
	float phase = (p.x + p.y * 0.33) * 0.94;
	return smoothstep(-0.4, 0.4, sin(phase)) - 0.5;
}
