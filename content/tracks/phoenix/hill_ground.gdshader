shader_type spatial;
uniform bool scanned_surface = false;
uniform sampler2D rock_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dust_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dust_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying float slope;
void vertex() {
	slope = length(NORMAL.xz);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	if (scanned_surface) {
		float wash = noise(UV * vec2(0.075, 0.024));
		float exposure = slope + 0.3 * (noise(UV * 0.061) - 0.5);
		float rock = smoothstep(0.24, 0.52, exposure);
		float gravel = smoothstep(0.08, 0.29, exposure + wash * 0.07);
		// Broad broken faces remain legible at speed. Loose grains use smaller repeats.
		vec2 rock_uv = UV / 14.0 + vec2(0.17, 0.12) * noise(UV * 0.031);
		vec2 gravel_uv = UV / 3.5;
		vec2 dust_uv = UV / 2.1;
		vec3 loose = mix(texture(dust_color, dust_uv).rgb, texture(gravel_color, gravel_uv).rgb, gravel);
		vec3 scanned = mix(loose, texture(rock_color, rock_uv).rgb, rock);
		ALBEDO = scanned * vec3(0.88, 0.77, 0.70) * (0.87 + 0.25 * wash);
		vec3 loose_normal = mix(texture(dust_normal, dust_uv).rgb, texture(gravel_normal, gravel_uv).rgb, gravel);
		NORMAL_MAP = mix(loose_normal, texture(rock_normal, rock_uv).rgb, rock);
		NORMAL_MAP_DEPTH = mix(0.25, 0.62, rock);
	} else {
		float soil = noise(UV * 0.09) * 0.6 + noise(UV * 0.47) * 0.3 + noise(UV * 2.7) * 0.1;
		ALBEDO = mix(vec3(0.25, 0.205, 0.14), vec3(0.39, 0.33, 0.23), soil);
	}
	ROUGHNESS = 1.0;
}
