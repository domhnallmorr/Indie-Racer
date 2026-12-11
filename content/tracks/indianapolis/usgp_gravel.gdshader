shader_type spatial;

uniform vec3 gravel_tone = vec3(0.54, 0.474, 0.375);
varying vec2 surface_position;

float gravel_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	surface_position = VERTEX.xz;
}

void fragment() {
	vec2 p = surface_position;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	vec2 cell = p * 37.0;
	float layer = gravel_hash(floor(cell));
	float sizes = mix(0.25, 0.58, layer);
	float grain = 1.0 - smoothstep(sizes - 0.16, sizes, length(fract(cell) - vec2(0.5)));
	float detail = 1.0 - smoothstep(0.013, 0.061, footprint);
	float beds = sin(p.x * 0.31 + sin(p.y * 0.29)) * cos(p.y * 0.18);
	ALBEDO = gravel_tone * (1.0 + 0.026 * beds
		+ detail * (grain * 0.16 - 0.05 + (layer - 0.5) * 0.12));
	ROUGHNESS = 0.99;
	SPECULAR = 0.09;
}
