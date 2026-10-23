shader_type spatial;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float near_grain = grain(floor(UV * 24.0)) - 0.5;
	float fade = 1.0 - smoothstep(0.015, 0.15, length(fwidth(UV)));
	float wear = sin(UV.x * 0.08) * sin(UV.y * 0.065) * 0.012;
	ALBEDO = vec3(0.235, 0.245, 0.25) + vec3(near_grain * 0.045 * fade + wear);
	ROUGHNESS = 0.96;
}
