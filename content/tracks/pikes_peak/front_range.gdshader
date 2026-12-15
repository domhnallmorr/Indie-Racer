shader_type sky;
render_mode use_debanding;

// Authored angular silhouette, not DEM data. +Z is the grandstand/west side;
// -X points north in this track's local frame. A sky silhouette remains visible
// in cockpit mirrors without extending every camera's far clipping plane.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x),
		mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
float dome(float a, float centre, float width) {
	float d = (a - centre) / width;
	return exp(-d * d);
}
#include "res://shared/materials/weather/sky_clouds.gdshaderinc"

void sky() {
	vec3 direction = normalize(EYEDIR);
	float elevation = asin(clamp(direction.y, -1.0, 1.0));
	float bearing = atan(direction.x, direction.z);
	vec3 haze = vec3(0.73, 0.79, 0.80);
	vec3 blue = vec3(0.25, 0.48, 0.70);
	vec3 colour = mix(haze, blue, pow(clamp(elevation / 1.25, 0.0, 1.0), 0.48));
	vec3 layers = sky_clouds(EYEDIR, POSITION, AT_CUBEMAP_PASS);
	colour = mix(colour, vec3(.88,.90,.88), layers.z * .11);
	float cloud_alpha = layers.y * smoothstep(.09,.3,elevation) * .52;
	colour = mix(colour, vec3(0.88, 0.90, 0.88), cloud_alpha);
	float range_mask = smoothstep(-1.65, -1.2, bearing) * (1.0 - smoothstep(1.05, 1.65, bearing));
	float peak = dome(bearing, -0.49, 0.24);
	float ridge = (0.021 + 0.035 * dome(bearing, 0.28, 0.62) + 0.092 * peak
		+ 0.016 * dome(bearing, -0.95, 0.24) + 0.016 * dome(bearing, -0.17, 0.13)
		+ 0.007 * noise(vec2(bearing * 28.0, 2.0))
		+ 0.004 * noise(vec2(bearing * 57.0, 4.0))) * range_mask;
	float edge = max(fwidth(elevation) * 1.3, 0.00025);
	float mountain = 1.0 - smoothstep(ridge - edge, ridge + edge, elevation);
	float facets = noise(vec2(bearing * 48.0 + elevation * 140.0, elevation * 90.0));
	vec3 distant = mix(vec3(0.42, 0.51, 0.59), vec3(0.54, 0.61, 0.66), facets);
	float snowline = 0.110 + noise(vec2(bearing * 62.0, 3.0)) * 0.020;
	distant = mix(distant, vec3(0.73, 0.76, 0.76), smoothstep(snowline, snowline + 0.009, elevation) * peak * facets * 0.60);
	colour = mix(colour, distant, mountain);
	float middle_ridge = (0.018 + 0.027 * dome(bearing, -0.16, 0.67)
		+ 0.014 * noise(vec2(bearing * 12.0, 3.4)) + 0.006 * noise(vec2(bearing * 35.0, 2.1))) * range_mask;
	vec3 middle_colour = mix(vec3(0.43, 0.52, 0.58), vec3(0.53, 0.61, 0.64), facets);
	colour = mix(colour, middle_colour, 1.0 - smoothstep(middle_ridge - edge, middle_ridge + edge, elevation));
	float foothill = (0.010 + 0.013 * noise(vec2(bearing * 13.0, 6.0))
		+ 0.009 * dome(bearing, 0.5, 0.8)) * range_mask;
	colour = mix(colour, vec3(0.48, 0.55, 0.55), 1.0 - smoothstep(foothill - edge, foothill + edge, elevation));
	colour = mix(colour, vec3(0.57, 0.56, 0.44), 1.0 - smoothstep(-0.025, 0.002, elevation));
	COLOR = colour;
}
