// Integrated wind displacement in metres (world XZ), then elapsed seconds.
uniform vec3 cloud_motion = vec3(0.0);

float cloud_hash(vec2 p) {
	vec3 value = fract(vec3(p.xyx) * .1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(cloud_hash(cell), cloud_hash(cell + vec2(1, 0)), f.x),
		mix(cloud_hash(cell + vec2(0, 1)), cloud_hash(cell + vec2(1, 1)), f.x), f.y);
}

// Each layer has a seeded origin, density bias and horizontal scale.
uniform vec4 low_clouds = vec4(0.0, 0.0, 0.0, 2.45);
uniform vec4 high_clouds = vec4(0.0, 0.0, 0.0, 1.4);
uniform vec2 cloud_stretch = vec2(1.28, 5.0);
uniform vec2 cloud_edges = vec2(.525, .615);
uniform bool prairie_banks = false;
const float LOW_HEIGHT = 1350.0;
const float HIGH_HEIGHT = 5500.0;

float cloud_body(vec2 world_xz, bool detailed) {
	vec2 p = (world_xz - cloud_motion.xy) * (low_clouds.w / LOW_HEIGHT);
	if (prairie_banks) {
		p = mat2(vec2(.78, -.63), vec2(.63, .78)) * p;
		p = p * vec2(1.0, cloud_stretch.x) + low_clouds.xy;
		p += (vec2(cloud_noise(p * .73), cloud_noise(p * .68 + 12.0)) - .5) * 1.1;
	} else {
		p = vec2(p.x + p.y * .38, p.y * cloud_stretch.x) + low_clouds.xy;
	}
	float body = cloud_noise(p) * .58 + cloud_noise(p * 2.18 + cloud_motion.z * vec2(.003, -.002)) * .29;
	if (detailed) {
		body += cloud_noise(p * 5.1 + cloud_motion.z * vec2(-.006, .004)) * .09;
		body += cloud_noise(p * 14.3 + cloud_motion.z * vec2(.009, .006)) * .04;
	} else {
		body += .065;
	}
	return body + low_clouds.z;
}
