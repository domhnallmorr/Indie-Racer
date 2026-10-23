shader_type spatial;
render_mode cull_disabled;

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
	vec3 silver=vec3(0.48,0.51,0.52), red=vec3(0.31,0.025,0.050);
	float premium=step(43.0,UV.x)*step(abs(local_position.z-5.79),70.0);
	vec3 seat_colour=mix(silver,red,premium);
	vec3 concrete=vec3(0.28,0.30,0.28);
	ALBEDO=mix(concrete,seat_colour,seat*bay)-lip*0.025;
	ROUGHNESS=1.0;
	SPECULAR=0.05;
}
