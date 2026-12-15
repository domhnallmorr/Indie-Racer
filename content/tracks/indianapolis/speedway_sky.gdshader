shader_type sky;
render_mode use_debanding;

uniform vec4 horizon_haze : source_color = vec4(.73, .81, .86, 1.0);
uniform vec4 zenith : source_color = vec4(.29, .52, .75, 1.0);
uniform vec4 distant_ground : source_color = vec4(.50, .58, .55, 1.0);
#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

float roof(float azimuth, float center, float width, float height, float edge) {
	return height * (1.0 - smoothstep(width - edge, width + edge, abs(azimuth - center)));
}

float downtown_height(float azimuth, float edge) {
	float blocks = roof(azimuth, -.041, .014, .012, edge);
	blocks = max(blocks, roof(azimuth, -.027, .009, .021, edge));
	blocks = max(blocks, roof(azimuth, -.012, .012, .017, edge));
	// Bank One Tower's 2001 profile. Its two mast tips reach about 2 degrees.
	blocks = max(blocks, roof(azimuth, .002, .0054, .029, edge));
	blocks = max(blocks, roof(azimuth, -.0009, .00065, .034, edge));
	blocks = max(blocks, roof(azimuth, .0045, .00065, .034, edge));
	blocks = max(blocks, roof(azimuth, .015, .006, .022, edge));
	blocks = max(blocks, roof(azimuth, .025, .008, .016, edge));
	blocks = max(blocks, roof(azimuth, .039, .012, .010, edge));
	return blocks;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float h = direction.y;
	float elevation = max(h, 0.0);
	vec3 air = mix(horizon_haze.rgb, zenith.rgb, pow(elevation, .46));
	vec3 color = air;
	if (h > .015) {
		vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
		float body = layers.x;
		color = mix(color, vec3(.91, .94, 1.0), layers.z * .18);
		float cover = layers.y * smoothstep(.015, .18, h);
		vec3 billow = mix(vec3(.56, .63, .73), vec3(1.0, .98, .93), smoothstep(.54, .77, body));
		color = mix(color, billow, cover * .88);
	}

	float edge = max(fwidth(h) * .75, .00028);
	// Local +X is south and -Z is east. Downtown is about 23 degrees south of east.
	float azimuth = atan(direction.x, -direction.z) - .40;
	if (abs(azimuth) < .07 && h < .038) {
		float profile = downtown_height(azimuth, max(fwidth(azimuth) * .40, .00032));
		float buildings = (1.0 - smoothstep(profile - edge, profile + edge, h))
			* smoothstep(.003, .008, profile);
		color = mix(color, vec3(.39, .48, .54), buildings * .55);
	}

	// The far canopy stays low. The closer trees and roofs are track scenery.
	float canopy = .0015 + cloud_noise(direction.xz * 35.0) * .006
		+ cloud_noise(direction.xz * 128.0) * .0028;
	vec3 treeline = mix(horizon_haze.rgb, distant_ground.rgb, .78);
	float soft_edge = max(edge, .0013);
	color = mix(color, treeline, 1.0 - smoothstep(canopy - soft_edge, canopy + soft_edge, h));
	COLOR = mix(color, distant_ground.rgb, 1.0 - smoothstep(-.018, .003, h));
}
