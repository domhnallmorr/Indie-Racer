shader_type spatial;
render_mode cull_disabled;

uniform sampler2D crew_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 overall_colour : source_color = vec4(0.0);
uniform float wave_angle;

void vertex() {
	// Keep the figures upright and use the same facing in the main view and shadows.
	vec3 right = normalize(MAIN_CAM_INV_VIEW_MATRIX[0].xyz);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 forward = normalize(cross(right, up));
	right = cross(up, forward);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0),
		vec4(forward, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 sample_uv = UV;
	if (wave_angle != 0.0) {
		// Move the raised glove and forearm, with the deformation fading into the sleeve.
		vec2 atlas_size = vec2(textureSize(crew_texture, 0));
		vec2 atlas_pixel = UV * atlas_size;
		vec2 elbow = vec2(165.0, 209.0);
		float arm_weight = (1.0 - smoothstep(180.0, 231.0, atlas_pixel.x))
			* (1.0 - smoothstep(204.0, 260.0, atlas_pixel.y));
		float angle = -wave_angle * arm_weight;
		float c = cos(angle);
		float s = sin(angle);
		vec2 sample_pixel = elbow + mat2(vec2(c, s), vec2(-s, c)) * (atlas_pixel - elbow);
		sample_uv = sample_pixel / atlas_size;
	}
	vec4 colour = texture(crew_texture, sample_uv);
	vec3 rgb = colour.rgb;
	if (overall_colour.a > 0.0) {
		// The atlas uses warm red for the fabric and neutral colours for equipment and trim.
		float redness = rgb.r - max(rgb.g, rgb.b);
		float fabric = smoothstep(0.015, 0.05, redness)
			* smoothstep(0.12, 0.32, redness / max(0.045, rgb.r));
		float shade = rgb.r / 0.62;
		vec3 dyed = overall_colour.rgb * min(shade, 1.0);
		dyed = mix(dyed, vec3(1.0), clamp((shade - 1.0) * 0.38, 0.0, 1.0));
		rgb = mix(rgb, dyed, fabric * overall_colour.a);
	}
	ALBEDO = rgb;
	ALPHA = colour.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
