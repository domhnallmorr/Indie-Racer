shader_type sky;

float lattice_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float smooth_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 t = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(lattice_hash(cell), lattice_hash(cell + vec2(1.0, 0.0)), t.x),
		mix(lattice_hash(cell + vec2(0.0, 1.0)), lattice_hash(cell + vec2(1.0)), t.x), t.y);
}

#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float altitude = pow(max(h, 0.0), 0.47);
	vec3 colour = mix(vec3(0.74, 0.82, 0.87), vec3(0.25, 0.48, 0.69), altitude);
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	colour = mix(colour, vec3(.96,.94,.88), layers.z * .16);
	float bank = layers.x;
	float cloud = layers.y * smoothstep(.035,.24,h);
	vec3 cloud_colour = mix(vec3(0.75, 0.79, 0.82), vec3(0.96, 0.94, 0.88), smoothstep(0.54, 0.78, bank));
	colour = mix(colour, cloud_colour, cloud * 0.83);

	float trees = 0.002 + smooth_noise(d.xz * 61.0) * 0.004 + smooth_noise(d.xz * 163.0) * 0.0015;
	float edge = max(fwidth(h) * 1.4, 0.001);
	vec3 foliage = mix(vec3(0.39, 0.47, 0.41), vec3(0.53, 0.60, 0.55), smooth_noise(d.xz * 46.0));
	colour = mix(colour, foliage, 1.0 - smoothstep(trees - edge, trees + edge, h));
	COLOR = mix(colour, vec3(0.27, 0.33, 0.24), 1.0 - smoothstep(-0.024, -0.004, h));
}
