shader_type spatial;
render_mode cull_disabled;

uniform sampler2D lettering : filter_linear_mipmap, repeat_disable;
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
	vec3 green=vec3(0.075,0.23,0.15), blue=vec3(0.065,0.13,0.33), gold=vec3(0.57,0.43,0.10);
	vec3 seat_colour=mix(green,blue,smoothstep(32.0,33.0,UV.x));
	vec2 text_uv=vec2(1.0-(local_position.x+335.0)/670.0,1.0-(UV.x-7.0)/18.0);
	float in_text=step(0.0,text_uv.x)*step(text_uv.x,1.0)*step(0.0,text_uv.y)*step(text_uv.y,1.0);
	float letters=texture(lettering,text_uv).r*in_text;
	seat_colour=mix(seat_colour,gold,letters);
	vec3 concrete=vec3(0.28,0.30,0.28);
	ALBEDO=mix(concrete,seat_colour,seat*bay)-lip*0.025;
	ROUGHNESS=1.0;
	SPECULAR=0.05;
}
