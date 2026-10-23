shader_type spatial;
render_mode cull_disabled;

uniform sampler2D seat_pattern : filter_linear_mipmap, repeat_disable;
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
	vec3 blue=vec3(0.075,0.25,0.38), gold=vec3(0.78,0.55,0.09);
	vec3 seat_colour=blue;
	vec2 pattern_uv=vec2((local_position.x+160.0)/320.0,1.0-UV.x/66.0);
	float inside=step(0.0,pattern_uv.x)*step(pattern_uv.x,1.0)*step(0.0,pattern_uv.y)*step(pattern_uv.y,1.0);
	vec3 pattern=texture(seat_pattern,pattern_uv).rgb*inside;
	seat_colour=mix(seat_colour,gold,pattern.r);
	seat_colour=mix(seat_colour,vec3(0.77,0.78,0.73),pattern.g);
	seat_colour=mix(seat_colour,vec3(0.035,0.045,0.045),pattern.b);
	float red_band=step(145.0,abs(local_position.x))*step(33.0,UV.x)*(1.0-step(38.0,UV.x));
	seat_colour=mix(seat_colour,vec3(0.32,0.07,0.08),red_band);
	vec3 concrete=vec3(0.28,0.30,0.28);
	ALBEDO=mix(concrete,seat_colour,seat*bay)-lip*0.025;
	ROUGHNESS=1.0;
	SPECULAR=0.05;
}
