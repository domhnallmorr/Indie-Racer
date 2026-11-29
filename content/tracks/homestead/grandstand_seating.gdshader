shader_type spatial;

uniform vec4 seat_color : source_color;

void fragment() {
	// UV.y follows the rake of the stand, including across vertical risers.
	float detail = 1.0 - smoothstep(0.10, 0.30, fwidth(UV.y));
	detail *= 1.0 - smoothstep(65.0, 140.0, length(VERTEX));
	float row = cos(TAU * (UV.y - 0.5));
	ALBEDO = seat_color.rgb * (1.0 + 0.11 * row * detail);
	ROUGHNESS = 0.88;
	SPECULAR = 0.16;
}
