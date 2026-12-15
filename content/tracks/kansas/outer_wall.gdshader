shader_type spatial;
render_mode cull_disabled;

uniform sampler2D wall_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 concrete : source_color;
uniform vec4 blue : source_color = vec4(0.145, 0.278, 0.467, 1.0);
uniform vec4 gold : source_color = vec4(0.80, 0.65, 0.36, 1.0);
uniform float lap_length;

#include "res://shared/materials/track/wall_wear.gdshaderinc"

void fragment() {
	float stone = texture(wall_grain,UV/2.6).g;
	float rubber = wall_rubber(UV,UV2,stone);
	float station = UV.x;
	float height = UV.y;
	vec2 footprint = fwidth(UV);
	vec3 colour = concrete.rgb;
	if (height >= 0.0) {
		// Fit whole panels around the lap and put the timing stripe mid-panel.
		float panels = round(lap_length / 5.5);
		float panel_station = station * panels / lap_length;
		float joint_distance = abs(fract(panel_station) - 0.5) * lap_length / panels;
		float joint = surface_line(joint_distance, 0.023, footprint.x);
		float panel = surface_hash(vec2(mod(floor(panel_station + 0.5), panels), 1.0));
		float mottling = surface_lap_noise(station, lap_length, 0.85, height * 3.6);
		float grime = 1.0 - smoothstep(0.04, 0.36, height);
		float distance_to_finish = min(station, lap_length - station);
		float sign_panel = (1.0 - smoothstep(12.0, 12.06 + footprint.x, distance_to_finish))
			* smoothstep(0.08, 0.10 + footprint.y, height)
			* (1.0 - smoothstep(1.05, 1.07 + footprint.y, height));
		colour = mix(colour, mix(gold.rgb, blue.rgb, smoothstep(0.19, 0.21 + footprint.y, height)), sign_panel);
		colour *= 0.96 + 0.07 * panel + 0.07 * (mottling - 0.5);
		colour *= 1.0 - 0.15 * joint - 0.16 * grime - .91 * rubber * (1.-sign_panel);
	}
	ALBEDO = colour * (1.+.62*(stone-.62));
	ROUGHNESS = 0.95;
}
