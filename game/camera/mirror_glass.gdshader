shader_type canvas_item;

uniform vec2 glass_size = vec2(480.0, 90.0);

void fragment() {
	// Round the reflected image inside the mirror bezel.
	float radius = 9.0;
	vec2 edge = abs(UV - 0.5) * glass_size - glass_size * 0.5 + radius;
	float distance_to_edge = length(max(edge, 0.0)) + min(max(edge.x, edge.y), 0.0) - radius;
	COLOR.a *= 1.0 - smoothstep(-1.0, 0.0, distance_to_edge);
}
