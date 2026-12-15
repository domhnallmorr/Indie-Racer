shader_type spatial;
#include "res://shared/materials/track/road_wear.gdshaderinc"

uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool racing_surface = false;
uniform bool concrete_surface = false;
uniform float brightness = 1.0;
uniform float lap_length = 1.0;

varying vec2 world_xz;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"
#include "res://content/tracks/gateway/floodlight_fill.gdshaderinc"

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float station = UV.x;
	float across = UV.y; // Metres from the inside edge. UV2.x gives the groove.
	float footprint = fwidth(across);
	float weather = 0.65 * surface_noise(world_xz * 0.075) + 0.35 * surface_noise(world_xz * 0.43);
	vec3 surface;
	float rubber = 0.0;
	if (concrete_surface) {
		surface = texture(concrete_texture, world_xz / 3.0).rgb;
		surface *= 1.0 - 0.42 * concrete_joints(world_xz);
	} else {
		surface = texture(asphalt_texture, world_xz / 3.0, racing_surface ? 0.8 : 0.0).rgb;
		if (!racing_surface) surface = service_asphalt(surface);
	}
	if (racing_surface) {
		float seam = surface_line(abs(mod(across + 2.4, 4.8) - 2.4), 0.018, footprint);
		float repair = station / lap_length * round(lap_length / 32.0);
		float repair_offset = mix(2.4, 15.6, surface_hash(vec2(floor(repair), 5.3)));
		float jagged = (surface_noise(vec2(station * 0.80, repair_offset)) - 0.5) * 0.45;
		float crack = surface_line(abs(across - repair_offset - jagged), 0.022, footprint);
		crack *= smoothstep(0.10, 0.25, fract(repair)) * (1.0 - smoothstep(0.60, 0.82, fract(repair)));
		float turn_one_two = smoothstep(230.0, 330.0, station) * (1.0 - smoothstep(660.0, 770.0, station));
		float turn_three_four = smoothstep(1310.0, 1420.0, station) * (1.0 - smoothstep(1700.0, 1830.0, station));
		float turn = max(turn_one_two,turn_three_four);
		rubber = racing_groove(UV,across-UV2.x,turn,weather);
		surface = mix(vec3(.205,.208,.20),surface,.32);
		surface *= 1.0-loose_rubber(world_xz,across-UV2.x,turn);
		surface *= 1.0-.43*rubber-max(.14*seam,.21*crack);
	}
	surface *= brightness * (0.92 + 0.18 * weather);
	ALBEDO = surface;
	EMISSION = surface * gateway_floodlight(COLOR.rg) * 0.56;
	NORMAL = surface_bump(VERTEX, NORMAL, dot(surface, vec3(0.333333)), racing_surface ? 0.007 : 0.014);
	ROUGHNESS = 0.96 - 0.22 * rubber;
	SPECULAR = 0.15;
}
