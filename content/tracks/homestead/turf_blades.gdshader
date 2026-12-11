shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://content/tracks/homestead/turf_color.gdshaderinc"

uniform vec4 base_color : source_color;
uniform vec4 secondary_color : source_color;
uniform float fade_end;
varying vec3 blade_tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float fade = 1.0 - smoothstep(fade_end * 0.45, fade_end, distance(root, CAMERA_POSITION_WORLD));
	VERTEX *= fade;
	float tint = turf_hash(root.xz * 16.0);
	blade_tint = turf_color(root.xz, base_color.rgb, secondary_color.rgb, 0.0);
	blade_tint *= mix(0.89, 1.13, tint);
}

void fragment() {
	// Use a turf-facing normal on both sides so every blade picks up the ground light.
	NORMAL = normalize(VIEW_MATRIX[1].xyz);
	ALBEDO = blade_tint * mix(0.85, 1.13, UV.y);
	ROUGHNESS = 0.98;
}
