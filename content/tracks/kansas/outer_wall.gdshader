shader_type spatial;
render_mode cull_disabled;

uniform vec4 concrete : source_color;
uniform vec4 blue : source_color = vec4(0.145, 0.278, 0.467, 1.0);
uniform vec4 gold : source_color = vec4(0.80, 0.65, 0.36, 1.0);
uniform float lap_length;

#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void fragment() {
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
		float contact_height = 0.37 + 0.13 * surface_lap_noise(station, lap_length, 0.055, 9.0);
		float wear_one_two = smoothstep(180.0, 330.0, station) * (1.0 - smoothstep(810.0, 1080.0, station));
		float wear_three_four = smoothstep(1410.0, 1660.0, station) * (1.0 - smoothstep(1940.0, 2180.0, station));
		float scuffs = (1.0 - smoothstep(0.035, 0.22, abs(height - contact_height)))
			* smoothstep(0.4, 0.82, surface_lap_noise(station, lap_length, 0.21, height * 10.0))
			* mix(0.42, 1.0, wear_one_two + wear_three_four);
		float distance_to_finish = min(station, lap_length - station);
		float sign_panel = (1.0 - smoothstep(12.0, 12.06 + footprint.x, distance_to_finish))
			* smoothstep(0.08, 0.10 + footprint.y, height)
			* (1.0 - smoothstep(1.05, 1.07 + footprint.y, height));
		colour = mix(colour, mix(gold.rgb, blue.rgb, smoothstep(0.19, 0.21 + footprint.y, height)), sign_panel);
		colour *= 0.96 + 0.07 * panel + 0.07 * (mottling - 0.5);
		colour *= 1.0 - 0.15 * joint - 0.16 * grime - 0.31 * scuffs;
	}
	ALBEDO = colour;
	ROUGHNESS = 0.95;
}
