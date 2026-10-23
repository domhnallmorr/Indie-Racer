shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float wave = sin(TIME * 3.8 + UV.x * 9.0 + VERTEX.x * 0.1);
	VERTEX.z += wave * 0.22 * UV.x;
	VERTEX.y += sin(TIME * 2.7 + UV.x * 6.0) * 0.06 * UV.x;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
}
