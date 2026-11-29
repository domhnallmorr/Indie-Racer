shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D scrub_atlas : source_color, filter_linear_mipmap, repeat_disable;
varying flat float atlas_column;

void vertex() {
	// Use the scene camera in shadow passes too, so the cutout casts the same silhouette.
	vec3 right = normalize(vec3(MAIN_CAM_INV_VIEW_MATRIX[0].x, 0.0, MAIN_CAM_INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 forward = cross(right, up);
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * size.x, 0.0),
		vec4(up * size.y, 0.0), vec4(forward, 0.0), MODEL_MATRIX[3]);
	atlas_column = float(INSTANCE_ID % 3);
	if ((INSTANCE_ID / 3) % 2 == 1) { UV.x = 1.0 - UV.x; }
}

void fragment() {
	vec4 foliage = texture(scrub_atlas, vec2((atlas_column + UV.x) / 3.0, UV.y));
	ALPHA = foliage.a;
	ALPHA_SCISSOR_THRESHOLD = 0.28;
	ALBEDO = foliage.rgb * mix(0.74, 0.95, COLOR.r);
	// Upward light response avoids a brightness change when the card rotates.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
