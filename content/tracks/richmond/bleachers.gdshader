shader_type spatial;
render_mode cull_disabled;

uniform vec4 concrete_colour : source_color = vec4(0.41,0.42,0.40,1.0);
uniform vec4 aluminium_colour : source_color = vec4(0.55,0.56,0.55,1.0);
uniform float race_light = 0.0;

// Integrate each stripe over a pixel footprint: distant rows become their
// average colour instead of flickering as subpixel geometry in the mirrors.
float stripe_integral(float x, float low, float high) {
	return floor(x)*(high-low)+clamp(fract(x)-low,0.0,high-low);
}
float filtered_stripe(float x, float width, float low, float high) {
	return (stripe_integral(x+width*0.5,low,high)-stripe_integral(x-width*0.5,low,high))/width;
}
void fragment() {
	float footprint=max(fwidth(UV.x),0.0001);
	float bench=filtered_stripe(UV.x,footprint,0.18,0.73);
	float lip=filtered_stripe(UV.x,footprint,0.10,0.18);
	float edge=max(fwidth(UV.y),0.0001);
	float seating=smoothstep(0.065-edge,0.065+edge,UV.y)*(1.0-smoothstep(0.935-edge,0.935+edge,UV.y));
	vec3 rows=mix(concrete_colour.rgb,aluminium_colour.rgb,bench)-lip*0.035;
	ALBEDO=mix(concrete_colour.rgb,rows,seating);
	EMISSION=ALBEDO*vec3(0.86,0.90,1.0)*race_light;
	ROUGHNESS=1.0;
	SPECULAR=0.05;
}
