shader_type sky;
render_mode use_debanding;
#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

uniform vec3 coastal_blue : source_color = vec3(.302, .525, .690);
uniform vec3 sea_haze : source_color = vec3(.753, .843, .859);
uniform vec3 ground : source_color = vec3(.518, .580, .522);

void sky() {
	float h = EYEDIR.y;
	vec3 air = mix(sea_haze, h < 0.0 ? ground : coastal_blue, pow(abs(h), .42));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	if (LIGHT0_ENABLED && h > 0.0) {
		float alignment = max(0.0, dot(EYEDIR, LIGHT0_DIRECTION));
		air += LIGHT0_COLOR * LIGHT0_ENERGY * (.32 * pow(alignment, 48.0)
			+ smoothstep(.99988, .99996, alignment));
	}
	air = mix(air, vec3(.87,.96,1.0), layers.z * .14);
	vec3 cloud = mix(vec3(.69,.80,.85), vec3(.99,.99,.96), smoothstep(.5,.8,layers.x));
	COLOR = mix(air, cloud, layers.y * smoothstep(.045,.23,h) * .72);
}
