shader_type sky;
render_mode use_debanding;

// Gateway: flat floodplain horizon with a light summer haze.
uniform float night : hint_range(0.0, 1.0) = 0.0;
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
	vec3 colour=mix(vec3(0.73,0.79,0.80),vec3(0.25,0.45,0.66),pow(clamp(h/1.4,0.0,1.0),0.5));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	float cloud_cover = max(layers.y * smoothstep(.10,.35,h), layers.z * .24);
	colour=mix(colour,vec3(0.88,0.89,0.86),cloud_cover*0.5);
	vec3 night_sky = mix(vec3(0.19, 0.23, 0.32), vec3(0.018, 0.029, 0.065), smoothstep(0.0, 0.65, h));
	night_sky += (layers.x + layers.z * .16) * 0.044 * smoothstep(0.1, 0.35, h);
	colour = mix(colour, night_sky, night);
	float dusk = sin(night * PI) * (1.0 - smoothstep(0.0, 0.38, h));
	colour = mix(colour, vec3(0.85, 0.47, 0.29), dusk * smoothstep(-0.2, 0.9, -d.x) * 0.68);
	float trees=0.002+noise(d.xz*4.0)*0.004+noise(d.xz*60.0)*0.003+noise(d.xz*210.0)*0.001;
	float edge=max(fwidth(h),0.0003);
	vec3 foliage=mix(vec3(0.29,0.38,0.30),vec3(0.40,0.48,0.39),noise(d.xz*95.0));
	foliage *= mix(1.0, 0.20, night);
	colour=mix(colour,foliage,1.0-smoothstep(trees-edge,trees+edge,h));
	COLOR=mix(colour,vec3(0.25,0.31,0.21)*mix(1.0, 0.18, night),1.0-smoothstep(-0.008,-0.002,h));
}
