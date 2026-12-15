shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

// One soft footprint for the undertray and four contact patches. The plane
// is centred between the axles in the road-aligned wheel frame.
varying vec2 metres;
void vertex() {
	metres = VERTEX.xz;
}

void fragment() {
	vec2 p = abs(metres);
	float floor_shade = 1.0 - smoothstep(.34, 1.0, length(p / vec2(.93, 2.12)));
	float tyre_shade = 1.0 - smoothstep(.24, 1.0, length((p - vec2(.824, 1.55)) / vec2(.36, .44)));
	float fade = 1.0 - smoothstep(32.0, 60.0, length(VERTEX));
	ALBEDO = vec3(.006, .007, .01);
	ALPHA = max(.44 * floor_shade, .65 * tyre_shade) * fade;
}
