shader_type spatial;
render_mode cull_disabled;

uniform bool outer_fence = false;

// Integral of a repeating wire strip, for area coverage over a screen pixel.
vec2 wire_integral(vec2 p) {
	const float thickness = 0.065;
	return floor(p) * thickness + min(fract(p), vec2(thickness));
}

void fragment() {
	vec2 grid = vec2(UV.x + UV.y, UV.x - UV.y) / 0.14;
	vec2 width = max(fwidth(grid), vec2(0.0001));
	ALBEDO = vec3(0.34, 0.38, 0.40);
	ROUGHNESS = 0.75;
	METALLIC = 0.35;
	if (outer_fence) {
		vec2 center = grid + 0.0325;
		vec2 coverage = clamp((wire_integral(center + 0.5 * width) -
			wire_integral(center - 0.5 * width)) / width, vec2(0.0), vec2(1.0));
		float filtered = coverage.x + coverage.y - coverage.x * coverage.y;
		float fade = 1.0 - smoothstep(1.5, 6.0, max(width.x, width.y));
		ALPHA = filtered * fade;
	} else {
		vec2 edge = abs(fract(grid + 0.5) - 0.5);
		vec2 wire = vec2(1.0) - smoothstep(vec2(0.025), vec2(0.025) + width, edge);
		float visibility = 1.0 - smoothstep(0.5, 2.5, max(width.x, width.y));
		ALPHA = max(wire.x, wire.y) * visibility;
	}
}
