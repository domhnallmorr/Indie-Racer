shader_type spatial;
render_mode cull_disabled;

uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 concrete_tint : source_color;
uniform float lap_length;

varying vec3 world_position;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
#include "res://content/tracks/gateway/floodlight_fill.gdshaderinc"

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 face_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 texture_position = vec2(abs(face_normal.x) > abs(face_normal.z) ? world_position.z : world_position.x,
		world_position.y);
	if (abs(face_normal.y) > 0.65) {
		texture_position = world_position.xz;
	}
	vec3 concrete = texture(concrete_texture, texture_position / 2.0, 1.0).rgb;
	vec3 colour = concrete_tint.rgb * mix(vec3(0.75), concrete, 0.38);
	if (lap_length > 0.0) {
		float station = UV.x;
		float height = UV.y;
		float panels = round(lap_length / 5.5);
		float panel_station = station * panels / lap_length;
		float joint_distance = abs(fract(panel_station) - 0.5) * lap_length / panels;
		float joint = surface_line(joint_distance, 0.026, fwidth(station));
		float panel = surface_hash(vec2(mod(floor(panel_station + 0.5), panels), 1.0));
		float dirt = (1.0 - smoothstep(0.05, 0.38, height)) * (1.0 - smoothstep(0.65, 0.92, abs(face_normal.y)));
		colour *= 0.96 + 0.08 * panel - 0.22 * joint - 0.21 * dirt;
	}
	colour *= 1.-.94*wall_rubber(UV,UV2,concrete.g+.25);
	ALBEDO = colour;
	EMISSION = colour * gateway_floodlight(COLOR.rg) * 0.46;
	ROUGHNESS = 0.97;
}
