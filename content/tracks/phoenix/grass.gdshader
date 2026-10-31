shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float detail=1.0-smoothstep(0.003,0.025,length(fwidth(UV)));
	float patch=noise(UV*0.32)*0.65+noise(UV*1.7)*0.35;
	vec3 turf=mix(vec3(0.16,0.215,0.065),vec3(0.30,0.36,0.12),patch);
	float blades=noise(UV*vec2(65.0,24.0));
	turf+=(blades-0.5)*0.10*detail;
	float dry=smoothstep(0.65,0.85,noise(UV*0.7));
	ALBEDO=mix(turf,vec3(0.37,0.33,0.17),dry*0.25);
	ROUGHNESS=1.0;
}
