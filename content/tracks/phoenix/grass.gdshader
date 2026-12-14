shader_type spatial;
#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float patch=noise(turf_rotate(UV)*0.058);
	vec3 turf=mix(vec3(0.16,0.215,0.065),vec3(0.30,0.36,0.12),0.28+0.21*patch);
	float dry=smoothstep(0.65,0.85,noise(UV*0.12));
	turf=mix(turf,vec3(0.37,0.33,0.17),dry*0.12);
	ALBEDO=turf*turf_fibres(turf_detail,UV)*(1.0+0.068*turf_stripes(UV));
	ROUGHNESS=1.0;
}
