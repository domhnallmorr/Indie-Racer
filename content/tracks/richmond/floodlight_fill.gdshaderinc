uniform float floodlight_intensity : hint_range(0.0, 1.0) = 0.0;

vec3 richmond_floodlight(vec2 coverage) {
	vec3 oval = vec3(0.84, 0.89, 1.0) * coverage.r;
	vec3 pit = vec3(1.0, 0.85, 0.64) * coverage.g;
	return max(oval, pit) * floodlight_intensity;
}
