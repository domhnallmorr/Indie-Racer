shader_type sky;
float hash(ivec2 cell) {
	// Shared corners need the same value no matter which noise cell samples them.
	uint value = uint(cell.x) * 1597334677u ^ uint(cell.y) * 3812015801u;
	value ^= value >> 16u;
	value *= 0x7feb352du;
	value ^= value >> 15u;
	value *= 0x846ca68bu;
	value ^= value >> 16u;
	return float(value >> 8u) / 16777216.0;
}

float noise(vec2 p) {
	ivec2 cell = ivec2(floor(p));
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float lower = mix(hash(cell), hash(cell + ivec2(1, 0)), blend.x);
	float upper = mix(hash(cell + ivec2(0, 1)), hash(cell + ivec2(1, 1)), blend.x);
	return mix(lower, upper, blend.y);
}
void sky() {
 float h=max(EYEDIR.y,0.0);
 vec3 sky=mix(vec3(.65,.77,.82),vec3(.23,.48,.70),pow(h,.45));
 vec2 p=EYEDIR.xz/max(h+.16,.1)*2.5;
 float clouds=noise(p)*.55+noise(p*2.1)*.28+noise(p*4.5)*.17;
 float mask=smoothstep(.57,.76,clouds)*smoothstep(.015,.15,h);
 sky=mix(sky,vec3(.91,.92,.88),mask*.85);
 COLOR=sky;
}
