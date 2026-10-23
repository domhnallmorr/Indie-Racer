shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float soil = noise(UV * 0.09) * 0.6 + noise(UV * 0.47) * 0.3 + noise(UV * 2.7) * 0.1;
	ALBEDO = mix(vec3(0.25, 0.205, 0.14), vec3(0.39, 0.33, 0.23), soil);
	ROUGHNESS = 1.0;
}
