shader_type spatial;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float ripple = sin(p.x*3.1 + p.y*1.1 + TIME*.8 + sin(p.y*.93)*.8);
	float cross_ripple = sin(p.x*.9 - p.y*2.7 + TIME*.55);
	float water_tone = sin(p.x*.066 + p.y*.103)*.5 + .5;
	float tilt = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float reflection = pow(1.0 - tilt, 3.0);
	float detail = 1.0 - smoothstep(.1, .6, max(length(dFdx(p)),length(dFdy(p))));
	ALBEDO = mix(vec3(.053,.108,.103), vec3(.128,.219,.268), reflection);
	ALBEDO *= .92 + water_tone*.16 + (ripple + cross_ripple)*detail*.026;
	ROUGHNESS = .53 + ripple*detail*.045;
	SPECULAR = .18;
}
