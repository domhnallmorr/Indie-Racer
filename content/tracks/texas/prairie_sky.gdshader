shader_type sky;
render_mode use_debanding;

uniform vec4 horizon_haze : source_color = vec4(.74, .82, .84, 1.0);
uniform vec4 zenith : source_color = vec4(.34, .60, .82, 1.0);
uniform vec4 distant_land : source_color = vec4(.59, .64, .60, 1.0);

float hash(vec2 p) {
	vec3 value = fract(vec3(p.xyx) * .1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(hash(cell), hash(cell + vec2(1, 0)), blend.x);
	float b = mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), blend.x);
	return mix(a, b, blend.y);
}

void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	vec3 color = mix(horizon_haze.rgb, zenith.rgb, pow(elevation, .46));
	vec2 p = EYEDIR.xz / (elevation + .20) * 2.8;
	p = vec2(p.x + p.y * .26, p.y * 1.2);
	float clouds = noise(p) * .62 + noise(p * 2.2) * .26 + noise(p * 4.7) * .12;
	float cover = smoothstep(.58, .78, clouds) * smoothstep(.025, .24, elevation);
	color = mix(color, vec3(.91, .92, .91), cover * .62);
	COLOR = mix(color, distant_land.rgb, 1.0 - smoothstep(-.046, .001, EYEDIR.y));
}
