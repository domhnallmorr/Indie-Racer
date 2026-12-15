shader_type sky;
render_mode use_debanding;

uniform vec4 horizon_haze : source_color = vec4(.74, .82, .84, 1.0);
uniform vec4 zenith : source_color = vec4(.34, .60, .82, 1.0);
uniform vec4 distant_land : source_color = vec4(.59, .64, .60, 1.0);

#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	vec3 color = mix(horizon_haze.rgb, zenith.rgb, pow(elevation, .46));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	color = mix(color, vec3(.91,.92,.91), layers.z * .14);
	float cover = layers.y * smoothstep(.025, .24, elevation);
	color = mix(color, vec3(.91, .92, .91), cover * .62);
	COLOR = mix(color, distant_land.rgb, 1.0 - smoothstep(-.046, .001, EYEDIR.y));
}
