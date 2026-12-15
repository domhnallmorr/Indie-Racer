shader_type sky;
render_mode use_debanding;

uniform vec4 zenith : source_color;
uniform vec4 horizon : source_color;
uniform vec4 cloud_base : source_color;
uniform vec4 cloud_top : source_color;
uniform vec4 ground : source_color;

#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	float h = max(0., EYEDIR.y);
	vec3 colour = mix(horizon.rgb, zenith.rgb, pow(h, .42));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	colour = mix(colour, cloud_top.rgb, layers.z * .16);
	float cover = layers.y * smoothstep(.015, .18, h);
	vec3 cloud = mix(cloud_base.rgb, cloud_top.rgb, smoothstep(.43, .73, layers.x));
	colour = mix(colour, cloud, cover * .87);
	if (LIGHT0_ENABLED) {
		float alignment = max(0., dot(EYEDIR, LIGHT0_DIRECTION));
		float glow = pow(alignment, 16.) * .34 + pow(alignment, 320.) * .6;
		colour += LIGHT0_COLOR * LIGHT0_ENERGY * (glow + 3. * smoothstep(.99993, .99999, alignment)) * (1. - .82 * cover);
	}
	COLOR = mix(ground.rgb, colour, smoothstep(-.09, .0, EYEDIR.y));
}
