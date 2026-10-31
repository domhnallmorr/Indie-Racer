shader_type spatial;
render_mode cull_disabled;
// UV: distance along wall / height above its foot, both in metres.
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float detail=1.0-smoothstep(0.02,0.16,length(fwidth(UV)));
	float pores=(noise(UV*75.0)-0.5)*0.045*detail;
	float weather=noise(UV*vec2(1.7,3.0));
	vec3 paint=vec3(0.38,0.63,0.76)+pores+(weather-0.5)*0.055;
	float joint=1.0-smoothstep(0.008,0.026,min(mod(UV.x,4.0),4.0-mod(UV.x,4.0)));
	float grime=(1.0-smoothstep(0.05,0.5,UV.y))*(0.13+0.12*weather);
	float scuff=(1.0-smoothstep(0.08,0.19,abs(UV.y-0.42)))*smoothstep(0.55,0.79,noise(UV*vec2(0.35,8.0)));
	ALBEDO=paint*(1.0-grime-joint*0.15-scuff*0.30);
	ROUGHNESS=0.95;
}
