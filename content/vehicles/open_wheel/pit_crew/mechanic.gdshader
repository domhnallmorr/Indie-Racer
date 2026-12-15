shader_type spatial;

uniform vec4 team_colour : source_color;
uniform vec4 trim_colour : source_color;

void fragment() {
	// The suit, patches, shell and visor share a single skinned surface.
	vec3 tint = UV.x > 1.5 ? trim_colour.rgb : (UV.x > 0.5 ? team_colour.rgb : vec3(1.0));
	vec3 cloth = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		cloth = pow(cloth, vec3(0.4545));
	}
	ALBEDO = cloth * tint;
	ROUGHNESS = UV.y;
	METALLIC = UV.y < 0.2 ? 0.45 : 0.0;
}
