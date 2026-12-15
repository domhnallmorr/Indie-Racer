shader_type sky;
render_mode use_debanding;

uniform float twilight : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform bool linearize_race_sky = false;

// Low, wooded Virginia horizon. An authored sky, with no mountains or city.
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
	float cloud_cover = max(layers.y * smoothstep(.04,.35,h), layers.z * .24);
	colour=mix(colour,vec3(0.88,0.89,0.86),cloud_cover*0.5);
	float west=pow(max(0.0,dot(d,normalize(vec3(-0.88,0.0,-0.48)))),3.0);
	vec3 dusk=mix(vec3(0.25,0.33,0.52),vec3(0.74,0.40,0.28),west);
	dusk=mix(dusk,vec3(0.085,0.16,0.34),vertical);
	dusk=mix(dusk,vec3(0.28,0.30,0.43),cloud_cover*0.35);
	vec3 late=mix(vec3(0.085,0.12,0.22),vec3(0.017,0.030,0.072),vertical);
	late=mix(late,vec3(0.10,0.12,0.18),cloud_cover*0.20);
	colour=mix(mix(colour,dusk,twilight),late,night);
	float trees=0.002+noise(d.xz*60.0)*0.006+noise(d.xz*210.0)*0.002;
	float edge=max(fwidth(h),0.0003);
	vec3 foliage=mix(vec3(0.29,0.38,0.30),vec3(0.40,0.48,0.39),noise(d.xz*95.0));
	foliage=mix(foliage,vec3(0.082,0.115,0.14),twilight);
	foliage=mix(foliage,vec3(0.027,0.037,0.060),night);
	colour=mix(colour,foliage,1.0-smoothstep(trees-edge,trees+edge,h));
	vec3 ground=mix(vec3(0.25,0.31,0.21),foliage,twilight);
	colour=mix(colour,ground,1.0-smoothstep(-0.008,-0.002,h));
	// Compatibility takes the authored display colours directly; Vulkan's
	// sky pass expects linear light. Preserve the existing daylight palette.
	if (linearize_race_sky && twilight > 0.0) {
		colour=mix(colour/12.92,pow((colour+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),colour));
	}
	COLOR=colour;
}
