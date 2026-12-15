shader_type sky;
render_mode use_debanding;

// Open Illinois sky and a distant, low wooded horizon.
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
	vec3 colour=mix(vec3(.83,.86,.84),vec3(.16,.405,.69),pow(clamp(h/1.3,0.,1.),.43));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	colour = mix(colour, vec3(1.,.98,.93), layers.z * .16);
	float cloud = layers.x;
	vec3 lit=mix(vec3(.7,.74,.78),vec3(1.,.98,.93),smoothstep(.48,.75,cloud));
	colour=mix(colour,lit,layers.y*smoothstep(.025,.19,h)*.79);
	colour+=vec3(.06,.046,.025)*pow(max(0.,dot(d,normalize(vec3(.5,.62,.6)))),5.);
	float trees=0.002+noise(d.xz*60.0)*0.006+noise(d.xz*210.0)*0.002;
	float edge=max(fwidth(h),0.0003);
	vec3 foliage=mix(vec3(0.29,0.38,0.30),vec3(0.40,0.48,0.39),noise(d.xz*95.0));
	colour=mix(colour,foliage,1.0-smoothstep(trees-edge,trees+edge,h));
	COLOR=mix(colour,vec3(0.25,0.31,0.21),1.0-smoothstep(-0.008,-0.002,h));
}
