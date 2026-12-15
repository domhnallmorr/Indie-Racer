#include "res://shared/materials/weather/cloud_field.gdshaderinc"

// Return low density, low opacity and high wisps separately so each circuit
// can light its clouds with its own palette, including dusk and night.
vec3 sky_clouds(vec3 direction, vec3 origin, bool cubemap) {
	float h = direction.y;
	if (h <= 0.0) { return vec3(0.0); }
	vec2 slope = direction.xz / (h + .13 * (1.0 - smoothstep(0.0, .45, h)));
	vec2 low = origin.xz + slope * (LOW_HEIGHT - origin.y);
	float body = cloud_body(low, !cubemap);
	float wisps = 0.0;
	if (!cubemap) {
		vec2 high = (origin.xz + slope * (HIGH_HEIGHT - origin.y) - cloud_motion.xy) / HIGH_HEIGHT;
		vec2 q = vec2(high.x + high.y * .42, high.y - high.x * .42);
		q = q * high_clouds.w * vec2(1.0, cloud_stretch.y) + high_clouds.xy;
		float veil = cloud_noise(q) * .7 + cloud_noise(q * 2.7 + cloud_motion.z * vec2(-.002, .004)) * .3;
		wisps = smoothstep(.48, .79, veil + high_clouds.z) * smoothstep(.045, .32, h);
	}
	return vec3(body, smoothstep(cloud_edges.x, cloud_edges.y, body), wisps);
}
