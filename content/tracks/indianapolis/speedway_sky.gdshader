shader_type sky;
render_mode use_debanding;

uniform vec4 horizon_haze : source_color = vec4(.73, .81, .86, 1.0);
uniform vec4 zenith : source_color = vec4(.29, .52, .75, 1.0);
uniform vec4 distant_ground : source_color = vec4(.50, .58, .55, 1.0);

float hash(vec2 p) {
	vec3 value = fract(vec3(p.xyx) * .1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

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
	vec2 p = direction.xz / (elevation + .21);
	p = vec2(p.x + p.y * .38, p.y * 1.28) * 2.45;
	float cloud = noise(p) * .58 + noise(p * 2.18) * .29 + noise(p * 5.1) * .13;
	float clouds = smoothstep(.56, .76, cloud) * smoothstep(.032, .23, elevation);
	vec3 color = mix(air, vec3(.87, .89, .91), clouds * .64);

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
	float canopy = .0015 + noise(direction.xz * 35.0) * .006
		+ noise(direction.xz * 128.0) * .0028;
	vec3 treeline = mix(horizon_haze.rgb, distant_ground.rgb, .78);
	float soft_edge = max(edge, .0013);
	color = mix(color, treeline, 1.0 - smoothstep(canopy - soft_edge, canopy + soft_edge, h));
	COLOR = mix(color, distant_ground.rgb, 1.0 - smoothstep(-.018, .003, h));
}
