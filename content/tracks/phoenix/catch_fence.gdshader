shader_type spatial;
render_mode cull_disabled;

void fragment() {
	vec2 grid = vec2(UV.x + UV.y, UV.x - UV.y) / 0.14;
	vec2 width = max(fwidth(grid), vec2(0.0001));
	vec2 edge = abs(fract(grid + 0.5) - 0.5);
	vec2 wire = vec2(1.0) - smoothstep(vec2(0.025), vec2(0.025) + width, edge);
	float visibility = 1.0 - smoothstep(0.5, 2.5, max(width.x, width.y));
	ALBEDO = vec3(0.34, 0.38, 0.40);
	ROUGHNESS = 0.75;
	METALLIC = 0.35;
	ALPHA = max(wire.x, wire.y) * visibility;
}
