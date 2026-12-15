shader_type sky;
#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 sky = mix(vec3(.65,.77,.82), vec3(.23,.48,.70), pow(h,.45));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	sky = mix(sky, vec3(.95,.96,.93), layers.z * .19);
	float mask = layers.y * smoothstep(.015,.15,h);
	COLOR = mix(sky, vec3(.91,.92,.88), mask * .85);
}
