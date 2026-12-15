shader_type spatial;

uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D number : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 ivory : source_color = vec3(.910, .922, .910);
uniform vec3 racing_red : source_color = vec3(.878, .098, .133);

varying vec3 panel_position;

void vertex() {
	panel_position = VERTEX;
}

void fragment() {
	vec3 paint = texture(skin, UV).rgb;
	// Continue the diagonal colour break across the cheeks and the left cover.
	// This also masks the original number before the badge is projected.
	if (panel_position.z < -1.30 && abs(panel_position.x) < .22) {
		float edge = -panel_position.z - (1.76 - .545 * panel_position.y);
		float width = max(fwidth(edge) * .5, .0002);
		paint = mix(racing_red, ivory, smoothstep(-width, width, edge));
	}
	// The smaller copy faces rearward on the flat end of the attenuator.
	bool rear = panel_position.z > 2.562;
	vec2 badge_uv = rear
		? vec2(.5 + (panel_position.x + .0055) / .076, .5 - (panel_position.y - .224) / .066)
		: vec2(.5 - (panel_position.x + .0055) / .172, .5 - (panel_position.z + 1.66) / .215);
	if ((rear || panel_position.y > .28) && all(greaterThanEqual(badge_uv, vec2(0.0))) && all(lessThanEqual(badge_uv, vec2(1.0)))) {
		vec4 badge = texture(number, badge_uv);
		paint = mix(paint, badge.rgb, badge.a);
	}
	ALBEDO = paint;
	// Match the adjacent livery panels in apply_livery.gd.
	ROUGHNESS = .33;
	CLEARCOAT = .38;
	CLEARCOAT_ROUGHNESS = .24;
}
