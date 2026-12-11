shader_type spatial;

uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lap_length = 1.0;

varying vec2 world_xz;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float station = UV.x;
	float lateral = UV.y;
	float footprint = fwidth(lateral);
	float weather = surface_noise(world_xz * 0.075);
	vec3 asphalt = texture(asphalt_texture, world_xz / 3.0, 1.15).rgb;
	asphalt *= 0.93 + 0.16 * weather;

	float wander = (surface_lap_noise(station, lap_length, 0.09, 3.1) - 0.5) * 0.14;
	float seam = surface_line(abs(mod(lateral + wander + 2.2, 4.4) - 2.2), 0.026, footprint);
	float repair = station / lap_length * round(lap_length / 30.0);
	float repair_offset = mix(2.0, 14.5, surface_hash(vec2(floor(repair), 5.3)));
	float jagged = (surface_noise(vec2(station * 0.8, repair_offset)) - 0.5) * 0.5;
	float crack = surface_line(abs(lateral - repair_offset - jagged), 0.021, footprint);
	crack *= smoothstep(0.12, 0.27, fract(repair)) * (1.0 - smoothstep(0.61, 0.84, fract(repair)));

	// UV2 holds the projected race-line offset and the imported road banking.
	float banked_turn = smoothstep(7.0, 17.0, UV2.y);
	float groove_distance = abs(lateral - UV2.x + (weather - 0.5) * 0.45);
	float groove = 1.0 - smoothstep(0.55, mix(3.0, 4.6, banked_turn) + footprint, groove_distance);
	float rubber = groove * mix(0.12, 0.25, banked_turn);
	ALBEDO = asphalt * (1.0 - rubber - max(0.22 * seam, 0.24 * crack));
	NORMAL = surface_bump(VERTEX, NORMAL, dot(asphalt, vec3(0.333333)), 0.005);
	ROUGHNESS = 0.96 - 0.13 * rubber;
	SPECULAR = 0.14;
}
