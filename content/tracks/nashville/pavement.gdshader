shader_type spatial;
#include "res://shared/materials/track/road_wear.gdshaderinc"
render_mode cull_disabled;

uniform sampler2D finish_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform int finish = 0; // Racing concrete, pit concrete, asphalt, wall, paint.
uniform float lap_length = 2139.39054;
uniform float floodlight_intensity = 0.0;
varying vec3 track_position;

#include "res://shared/materials/track/wall_wear.gdshaderinc"

void vertex() {
	track_position = VERTEX;
}

void fragment() {
	vec2 p = track_position.xz;
	vec2 footprint = fwidth(UV);
	vec2 detail_uv = finish == 3 ? UV : p;
	vec3 grain = texture(finish_texture, detail_uv / 3.0, 0.65).rgb;
	if (finish == 2) grain = service_asphalt(grain);
	float weather = surface_noise(p * 0.10) * 0.7 + surface_noise(p * 0.53) * 0.3;
	vec3 base = grain * tint.rgb * (0.91 + 0.18 * weather);
	float rubber = 0.0;
	if (finish == 0) {
		// Track-aligned slabs with staggered transverse joints and a closed lap.
		float slab_count = round(lap_length / 5.2);
		float lane = floor(UV.y / 3.66);
		float slab = UV.x * slab_count / lap_length + 0.5 * mod(lane, 2.0);
		float transverse = abs(fract(slab + 0.5) - 0.5) * lap_length / slab_count;
		float longitudinal = abs(fract(UV.y / 3.66 + 0.5) - 0.5) * 3.66;
		float joints = max(surface_line(transverse, 0.023, footprint.x),
			surface_line(longitudinal, 0.023, footprint.y));
		float panel = surface_hash(vec2(mod(floor(slab + 0.5), slab_count), lane));
		base *= (0.95 + 0.10 * panel) * (1.0 - 0.44 * joints);

		// UV2 carries the imported groove's lateral position and local turn weight.
		float wander = (weather - 0.5) * 0.8;
		float distance_to_groove = abs(UV.y - UV2.x + wander);
		rubber = (1.0 - smoothstep(0.65, 4.1, distance_to_groove))
			* mix(0.45, 0.95, UV2.y) * (0.8 + 0.2 * weather);
		rubber = mix(rubber,racing_groove(UV,UV.y-UV2.x,UV2.y,weather),.46);
		base *= 1.0 - loose_rubber(p,UV.y-UV2.x,UV2.y);
		base *= 1.0 - 0.48 * rubber;
	} else if (finish == 1) {
		base *= 1.0 - 0.36 * concrete_joints(p);
	} else if (finish == 3) {
		float panel_width = lap_length / round(lap_length / 5.5);
		float joint = abs(fract(UV.x / panel_width + 0.5) - 0.5) * panel_width;
		float panel = surface_hash(vec2(floor(UV.x / panel_width + 0.5), 1.0));
		float grime = 1.0 - smoothstep(0.02, 0.35, UV.y);
		float scuffs = wall_rubber(UV,UV2,grain.g+.25);
		base *= (0.95 + 0.10 * panel) * (1.0 - 0.33 * surface_line(joint, 0.027, footprint.x)
			- 0.19 * grime - 0.88 * scuffs);
	} else if (finish == 4) {
		base = tint.rgb * (0.89 + 0.16 * weather);
	}
	ALBEDO = base;
	if (finish != 4) {
		NORMAL = surface_bump(VERTEX, NORMAL, dot(grain, vec3(0.333333)), 0.012);
	}
	ROUGHNESS = 0.96 - 0.18 * rubber;
	SPECULAR = 0.15;
	// Broad coverage keeps distant strips lit when the renderer culls the spotlights.
	float wall_scale = finish == 3 ? 0.62 : 1.0;
	vec3 fill = vec3(0.91, 0.96, 1.0) * COLOR.r * 0.61 + vec3(1.0, 0.93, 0.80) * COLOR.g * 0.76;
	EMISSION = base * fill * floodlight_intensity * wall_scale;
}
