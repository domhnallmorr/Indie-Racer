shader_type spatial;

uniform sampler2D sand_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying float steepness;

void vertex() {
	steepness = length(NORMAL.xz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float patches(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), f.x), f.y);
}

void fragment() {
	// UVs are in metres. Vary the gravel coverage across each graded face.
	float broad = patches(UV / 16.0);
	float detail = patches(UV / 4.3);
	float gravel = smoothstep(0.28, 0.79, steepness * 0.52 + broad * 0.51 + detail * 0.22);
	vec2 offset = vec2(broad, detail) * 0.25;
	vec2 sand_uv = UV / 2.6 + offset;
	vec2 gravel_uv = UV / 3.9 - offset;
	vec3 soil = mix(texture(sand_color, sand_uv).rgb, texture(gravel_color, gravel_uv).rgb, gravel);
	// Weathered outcrops break through the loose fill in irregular patches on the face.
	float exposure = smoothstep(0.58, 0.92, steepness * 0.65 + detail * 0.4 + broad * 0.22);
	vec2 rock_uv = UV / 7.5 + offset;
	soil = mix(soil, texture(rock_color, rock_uv).rgb, exposure * 0.82);
	ALBEDO = soil * vec3(0.99, 0.84, 0.71) * mix(0.86, 1.14, broad);
	NORMAL_MAP = mix(texture(sand_normal, sand_uv).rgb, texture(gravel_normal, gravel_uv).rgb, gravel);
	NORMAL_MAP = mix(NORMAL_MAP, texture(rock_normal, rock_uv).rgb, exposure * 0.82);
	NORMAL_MAP_DEPTH = mix(0.30, 0.70, max(gravel, exposure));
	ROUGHNESS = 0.97;
}
