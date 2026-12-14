shader_type spatial;
render_mode specular_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 near_grass : source_color = vec4(.314, .392, .227, 1.0);
uniform vec4 dry_field : source_color = vec4(.49, .49, .34, 1.0);
uniform vec4 horizon_haze : source_color = vec4(.74, .82, .84, 1.0);
uniform vec4 distant_land : source_color = vec4(.59, .64, .60, 1.0);

varying vec3 world_position;

float hash(vec2 p) {
	vec3 value = fract(vec3(p.xyx) * .1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(hash(cell), hash(cell + vec2(1, 0)), blend.x);
	float b = mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), blend.x);
	return mix(a, b, blend.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float distance_m = distance(world_position, CAMERA_POSITION_WORLD);
	float field = noise(p * .009) * .75 + noise(p * .027) * .25;
	float outside = smoothstep(270.0, 640.0, length(p));
	vec3 color = mix(near_grass.rgb, dry_field.rgb, smoothstep(.15, .78, field) * .85 * outside);
	float grain = noise(p * .19) - .5;
	color *= 1.0 + grain * .10 * outside * (1.0 - smoothstep(150.0, 800.0, distance_m));
	color *= turf_fibres(turf_detail,p);
	color *= 1.0 + 0.068 * turf_stripes(p) * (1.0 - outside);
	float haze = smoothstep(480.0, 2300.0, distance_m);
	float elevation = (world_position.y - CAMERA_POSITION_WORLD.y) / max(distance_m, .001);
	vec3 haze_color = mix(horizon_haze.rgb, distant_land.rgb, 1.0 - smoothstep(-.046, .001, elevation));
	ALBEDO = color * (1.0 - haze);
	EMISSION = haze_color * haze;
	ROUGHNESS = 1.0;
}
