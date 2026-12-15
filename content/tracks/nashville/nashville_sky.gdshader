shader_type sky;
render_mode use_debanding;

uniform float twilight : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform bool linearize_twilight = false;

// Middle Tennessee sky and a distant, low wooded horizon.
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	vec3 d=normalize(EYEDIR);
	float h=asin(clamp(d.y,-1.0,1.0));
	float vertical=pow(clamp(h/1.4,0.0,1.0),0.5);
	vec3 colour=mix(vec3(0.73,0.79,0.80),vec3(0.25,0.45,0.66),vertical);
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	float cloud_cover = max(layers.y * smoothstep(.10,.35,h), layers.z * .24);
	colour=mix(colour,vec3(0.88,0.89,0.86),cloud_cover*0.5);
	float sunset_direction=pow(max(0.0,dot(d,vec3(-0.875,0.0,-0.485))),3.0);
	vec3 dusk=mix(vec3(0.36,0.42,0.56),vec3(0.88,0.50,0.31),sunset_direction);
	dusk=mix(dusk,vec3(0.17,0.24,0.43),vertical);
	dusk=mix(dusk,vec3(0.45,0.42,0.48),cloud_cover*0.34);
	vec3 dark_sky=mix(vec3(0.095,0.128,0.205),vec3(0.023,0.037,0.084),vertical);
	dark_sky=mix(dark_sky,vec3(0.12,0.14,0.20),cloud_cover*0.20);
	float trees=0.007+noise(d.xz*5.0)*0.012+noise(d.xz*60.0)*0.006+noise(d.xz*210.0)*0.002;
	float edge=max(fwidth(h),0.0003);
	vec3 foliage=mix(vec3(0.29,0.38,0.30),vec3(0.40,0.48,0.39),noise(d.xz*95.0));
	float treeline=1.0-smoothstep(trees-edge,trees+edge,h);
	float ground=1.0-smoothstep(-0.008,-0.002,h);
	colour=mix(mix(colour,foliage,treeline),vec3(0.25,0.31,0.21),ground);
	dusk=mix(dusk,vec3(0.14,0.16,0.19),max(treeline,ground));
	dark_sky=mix(dark_sky,vec3(0.032,0.042,0.059),max(treeline,ground));
	// The Vulkan sky pass expects linear light. Blend toward it smoothly from the authored daylight.
	vec3 evening=mix(dusk,dark_sky,night);
	if (linearize_twilight) {
		evening=mix(evening/12.92,pow((evening+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),evening));
	}
	COLOR=mix(colour,evening,twilight);
}
