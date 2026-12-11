shader_type spatial;
uniform vec4 paint_color : source_color = vec4(1.0);
#include "res://content/tracks/richmond/floodlight_fill.gdshaderinc"

void fragment() {
	ALBEDO = paint_color.rgb;
	EMISSION = ALBEDO * richmond_floodlight(COLOR.rgb) * 0.62;
	ROUGHNESS = 0.96;
	SPECULAR = 0.07;
}
