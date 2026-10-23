shader_type spatial;
varying vec2 ground_position;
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
void vertex() { ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float mottling = noise(ground_position * 0.023) * 0.025 + noise(ground_position * 0.17) * 0.015;
	ALBEDO = vec3(0.29, 0.23, 0.17) + mottling;
	ROUGHNESS = 1.0;
}
