#include "res://shared/materials/track/turf.gdshaderinc"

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

vec3 turf_color(vec2 p, vec3 base, vec3 dry, float grain) {
	float variation = turf_noise(turf_rotate(p) * 0.058) - 0.5;
	vec3 color = mix(base, dry, 0.22 + variation * 0.21) * vec3(0.73, 0.67, 0.85);
	return color * (1.0 + turf_stripes(p) * 0.068 + grain);
}
