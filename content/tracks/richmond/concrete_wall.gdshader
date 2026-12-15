shader_type spatial;
render_mode cull_disabled;

uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
#include "res://content/tracks/richmond/floodlight_fill.gdshaderinc"

void fragment() {
	float station = UV.x;
	float height = UV.y;
	float footprint = max(fwidth(station), 0.002);
	float joint = surface_line(abs(mod(station + 2.8, 5.6) - 2.8), 0.019, footprint);
	float panel = surface_hash(vec2(floor((station + 2.8) / 5.6), 4.0));
	float dirt = 1.0 - smoothstep(0.08, 0.54, height);
	vec3 pores = texture(concrete_texture, UV * vec2(0.22, 0.55)).rgb;
	ALBEDO = mix(vec3(0.59, 0.57, 0.52), pores, 0.24);
	ALBEDO *= 0.96 + 0.08 * panel - 0.21 * joint - 0.20 * dirt;
	ALBEDO *= 1.-.94*wall_rubber(UV,UV2,pores.g+.25);
	EMISSION = ALBEDO * richmond_floodlight(COLOR.rgb) * 0.60;
	ROUGHNESS = 0.96;
	SPECULAR = 0.09;
}
