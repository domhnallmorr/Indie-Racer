shader_type spatial;
render_mode cull_disabled;
// Metre-scaled UVs keep paint wear consistent around the wall and pit barrier.
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float detail=1.0-smoothstep(0.003,0.025,length(fwidth(UV)));
	float pores=(noise(UV*65.0)-0.5)*0.035*detail;
	float weather=noise(UV*vec2(1.2,3.7));
	vec3 paint=vec3(0.72,0.71,0.67)+pores+(weather-0.5)*0.055;
	float joint=1.0-smoothstep(0.008,0.025,min(mod(UV.x,4.0),4.0-mod(UV.x,4.0)));
	float grime=(1.0-smoothstep(0.02,0.52,UV.y))*(0.12+0.15*weather);
	float streak=smoothstep(0.65,0.85,noise(UV*vec2(3.0,0.4)))*0.06;
	float scuff=(1.0-smoothstep(0.05,0.17,abs(UV.y-0.43)))*smoothstep(0.6,0.83,noise(UV*vec2(0.4,9.0)));
	ALBEDO=paint*(1.0-grime-streak-joint*0.12-scuff*0.22);
	ROUGHNESS=0.97;
}
