shader_type spatial;
render_mode cull_disabled;

uniform bool upper_tower = false;
varying vec3 local_position;
float integral(float x, float low, float high) {
	return floor(x)*(high-low)+clamp(fract(x)-low,0.0,high-low);
}
float stripe(float x, float width, float low, float high) {
	return (integral(x+width*0.5,low,high)-integral(x-width*0.5,low,high))/width;
}
void vertex() { local_position=VERTEX; }
void fragment() {
	float pixel=max(fwidth(UV.x),0.0001);
	float seat=stripe(UV.x,pixel,0.15,0.79);
	float lip=stripe(UV.x,pixel,0.08,0.15);
	float edge=max(fwidth(UV.y),0.0001);
	float bay=smoothstep(0.055-edge,0.055+edge,UV.y)*(1.0-smoothstep(0.945-edge,0.945+edge,UV.y));
	vec3 blue=vec3(0.035,0.12,0.31), yellow=vec3(0.63,0.43,0.055);
	float band=step(10.6,UV.x)*(1.0-step(21.5,UV.x));
	vec3 seat_colour=mix(yellow,blue,upper_tower ? 1.0 : band);
	vec3 concrete=vec3(0.28,0.30,0.28);
	ALBEDO=mix(concrete,seat_colour,seat*bay)-lip*0.025;
	ROUGHNESS=1.0;
	SPECULAR=0.05;
}
