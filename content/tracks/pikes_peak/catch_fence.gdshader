shader_type spatial;
render_mode cull_disabled;

// Integrate a periodic wire strip over the projected pixel width.
const float WIRE_WIDTH = 0.052;

vec2 wire_integral(vec2 x) {
	x += 0.5 * WIRE_WIDTH;
	return floor(x) * WIRE_WIDTH + clamp(fract(x), vec2(0.0), vec2(WIRE_WIDTH));
}

void fragment() {
	// UVs are metres along the wall and up the fence.
	vec2 grid = vec2(UV.x + UV.y, UV.x - UV.y) / 0.14;
	vec2 footprint = max(fwidth(grid), vec2(0.0001));
	vec2 wire = (wire_integral(grid + 0.5 * footprint) -
		wire_integral(grid - 0.5 * footprint)) / footprint;
	// Once several wires fit inside a pixel, keep their average coverage.
	wire = mix(wire, vec2(WIRE_WIDTH), smoothstep(vec2(0.70), vec2(1.8), footprint));
	float coverage = 1.0 - (1.0 - wire.x) * (1.0 - wire.y);
	float visibility = 1.0 - smoothstep(1.0, 3.2, max(footprint.x, footprint.y));
	ALBEDO = vec3(0.40, 0.44, 0.45);
	ROUGHNESS = 0.82;
	ALPHA = coverage * visibility * 0.85;
}
