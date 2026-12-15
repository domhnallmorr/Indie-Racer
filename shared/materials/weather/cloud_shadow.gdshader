shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
#include "res://shared/materials/weather/cloud_field.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 sun_slope;
uniform float shadow_strength;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth <= 0.0) { discard; }
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth));
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 at_cloud = world.xz + sun_slope * (LOW_HEIGHT - world.y);
	// Broaden the transition for a soft penumbra and retain diffuse skylight.
	float shade = smoothstep(cloud_edges.x - .06, cloud_edges.y + .06, cloud_body(at_cloud, true));
	ALBEDO = vec3(0.0);
	ALPHA = shadow_strength * shade;
}
