shader_type spatial;
render_mode cull_disabled;

// UVs are metres along the wall and up the fence. Fade subpixel wire to
// avoid a solid grey curtain and crawling moire at cockpit speeds.
void fragment() {
	vec2 grid = vec2(UV.x + UV.y, UV.x - UV.y) / 0.14;
	vec2 footprint = max(fwidth(grid), vec2(0.0001));
	vec2 edge = abs(fract(grid + 0.5) - 0.5);
	vec2 wire = vec2(1.0) - smoothstep(vec2(0.018), vec2(0.018) + footprint, edge);
	float visibility = 1.0 - smoothstep(0.45, 2.2, max(footprint.x, footprint.y));
	ALBEDO = vec3(0.40, 0.44, 0.45);
	ROUGHNESS = 0.82;
	ALPHA = max(wire.x, wire.y) * visibility * 0.85;
}
