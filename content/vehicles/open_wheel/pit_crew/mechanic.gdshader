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
	// Smoke visors use the smoothest finish in the crew meshes.
	if (UV.y < 0.15) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float sky = smoothstep(-0.02, 0.1, ray.y);
		float horizon = 1.0 - smoothstep(0.0, 0.055, abs(ray.y - 0.025));
		vec3 reflection = mix(vec3(0.065,0.055,0.05), vec3(0.22,0.36,0.48), sky);
		EMISSION = reflection * (0.38 + 0.4 * (1.0 - abs(dot(VIEW,NORMAL)))) + 0.1 * horizon;
	}
}
