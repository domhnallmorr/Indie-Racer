shader_type spatial;
render_mode cull_disabled;

uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D event_paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 concrete_tint : source_color;
uniform vec4 panel_blue : source_color = vec4(0.105, 0.243, 0.435, 1.0);
uniform vec4 panel_gold : source_color = vec4(0.72, 0.55, 0.25, 1.0);
uniform float lap_length = 0.0;

varying vec3 world_position;
#include "res://shared/materials/track/wall_wear.gdshaderinc"

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float station = UV.x;
	float height = UV.y;
	vec2 footprint = fwidth(UV);
	float grain_scale = lap_length > 0.0 ? round(lap_length / 2.0) / lap_length : 0.5;
	vec2 grain_uv = height >= 0.0 ? vec2(station * grain_scale, height * 0.5) : world_position.xz * 0.5;
	vec3 grain = texture(concrete_texture, grain_uv, 1.0).rgb;
	vec3 colour = concrete_tint.rgb;
	if (height >= 0.0) {
		float period = lap_length > 0.0 ? lap_length : 5.5;
		float panels = round(period / 5.5);
		float panel_station = station * panels / period;
		float joint_distance = abs(fract(panel_station) - 0.5) * period / panels;
		float joint = surface_line(joint_distance, 0.024, footprint.x);
		float panel_cell = floor(panel_station + 0.5);
		if (lap_length > 0.0) {
			panel_cell = mod(panel_cell, panels);
			float finish_distance = min(station, lap_length - station);
			float band = (1.0 - smoothstep(12.5, 12.57 + footprint.x, finish_distance))
				* smoothstep(0.08, 0.10 + footprint.y, height)
				* (1.0 - smoothstep(1.05, 1.08 + footprint.y, height)) * step(.5,UV2.y);
			colour = mix(colour, mix(panel_gold.rgb, panel_blue.rgb, smoothstep(0.19, 0.22, height)), band);
			// A small number of painted panels follow the wall curvature. Keep
			// seams, weathering and tyre deposits on top of the lettering.
			float centre = station < 300. ? 169. : (station < 680. ? 470. :
				(station < 1090. ? 895. : (station < 1430. ? 1255. :
				(station < 1820. ? 1630. : (station < 2130. ? 1965. : 2260.)))));
			vec2 logo_uv = vec2(.5+(centre-station)/19., .5+(.63-height)/.93);
			vec4 paint = texture(event_paint,logo_uv);
			float mask = step(max(abs(logo_uv.x-.5),abs(logo_uv.y-.5)),.5)*step(.5,UV2.y);
			colour = mix(colour,paint.rgb,paint.a*mask);
		}
		float panel = surface_hash(vec2(panel_cell, 1.0));
		float grime = 1.0 - smoothstep(0.035, 0.26, height);
		colour *= 0.97 + 0.09 * panel - 0.24 * joint - 0.16 * grime;
	}
	float rubber = wall_rubber(UV,UV2,grain.g+.25) * smoothstep(13.,15.,min(station,lap_length-station));
	ALBEDO = colour * mix(vec3(0.8), grain, 0.34) * (1.-.94*rubber);
	ROUGHNESS = 0.97;
	SPECULAR = 0.12;
}
