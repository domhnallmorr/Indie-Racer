shader_type spatial;
render_mode cull_disabled;
uniform bool checks;
uniform vec4 dye : source_color;
void vertex() {
	// Pin the near edge to the sloping staff and ripple the free edge.
	float u = UV.x;
	VERTEX.z = -1.09*u;
	VERTEX.x = u*(.15*sin(9.*u-9.*TIME)+.06*sin(17.*u+4.*UV.y-12.*TIME));
	VERTEX.y -= .18*u*u;
}
void fragment() {
	float cell = mod(floor(UV.x*8.)+floor(UV.y*6.),2.);
	ALBEDO = checks ? mix(vec3(.015),vec3(.95),cell) : dye.rgb;
	EMISSION = ALBEDO*.18;
}
