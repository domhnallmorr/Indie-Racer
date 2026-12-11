uniform float floodlight_intensity : hint_range(0.0, 1.0) = 0.0;

vec3 gateway_floodlight(vec2 coverage) {
	vec3 oval = vec3(0.80, 0.88, 1.0) * coverage.r;
	vec3 pit = vec3(1.0, 0.84, 0.63) * coverage.g;
	return max(oval, pit) * floodlight_intensity;
}
