shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dry_colour : source_color = vec4(0.40, 0.38, 0.25, 1.0);
uniform vec4 grass_colour : source_color = vec4(0.34, 0.37, 0.22, 1.0);
uniform bool use_layout = true;
uniform bool backstretch = false;
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 world_position;
varying vec3 local_position;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_position = VERTEX;
}
void fragment() {
	vec2 p = world_position.xz;
	float patches = smoothstep(0.25, 0.8, noise(p * 0.028) * 0.7 + noise(p * 0.12) * 0.3);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float grain = mix(noise(p * 42.0), .5, smoothstep(.015,.18,footprint)) - 0.5;
	float tufts = mix(noise(p*1.8),.5,smoothstep(.12,.6,footprint))*.65;
	tufts += mix(noise(p*7.0),.5,smoothstep(.035,.18,footprint))*.35;
	vec3 grass = mix(dry_colour.rgb, grass_colour.rgb, 0.30 + 0.40 * patches);
	grass *= (0.92 + 0.068 * turf_stripes(p)) * turf_fibres(turf_detail,p);
	if (backstretch) {
		vec2 site = local_position.xz;
		float exterior = (1.0 - smoothstep(-225.0, -181.0, site.y)) *
			(1.0 - smoothstep(840.0, 1300.0, abs(site.x)));
		float swales = noise(site * vec2(0.006, 0.013)) * 0.70 + noise(site * 0.038) * 0.30;
		float dust = smoothstep(0.30, 0.74, swales);
		vec3 dry_prairie = mix(vec3(0.31, 0.32, 0.23), vec3(0.50, 0.43, 0.30), dust);
		dry_prairie *= 0.86 + patches * 0.17 + tufts * 0.14 + grain * 0.14;
		grass = mix(grass, dry_prairie, exterior);
		// Two unpaved service routes leave the oval's maintained verge intact.
		float access = site.y + 238.0 + 0.10 * site.x + sin(site.x * 0.022) * 7.0;
		float spur = site.y + 362.0 - 0.43 * site.x + sin(site.x * 0.016) * 9.0;
		float main_run = smoothstep(-625.0, -490.0, site.x) * (1.0 - smoothstep(430.0, 580.0, site.x));
		float spur_run = smoothstep(-425.0, -335.0, site.x) * (1.0 - smoothstep(170.0, 308.0, site.x));
		float shoulder = max(main_run * (1.0 - smoothstep(1.8, 3.8, abs(access))),
			spur_run * (1.0 - smoothstep(1.3, 3.0, abs(spur))));
		float ruts = main_run * (1.0 - smoothstep(0.30, 0.85 + footprint, abs(abs(access) - 0.90)));
		vec3 service_dirt = vec3(0.51, 0.435, 0.32) * (0.90 + patches * 0.14 + grain * 0.18);
		grass = mix(grass, service_dirt, exterior * clamp(shoulder * 0.63 + ruts * 0.22, 0.0, 1.0));
	}
	vec2 layout_uv = (local_position.xz + vec2(300.0, 170.0)) / vec2(600.0, 340.0);
	vec3 layout = texture(infield_layout, layout_uv).rgb;
	float inside = step(0.0, layout_uv.x) * step(layout_uv.x, 1.0) * step(0.0, layout_uv.y) * step(layout_uv.y, 1.0);
	layout *= inside * float(use_layout);
	float paving = clamp(layout.r + layout.g + layout.b, 0.0, 1.0);
	vec3 asphalt = vec3(0.24, 0.245, 0.23) + grain * 0.10 + (noise(p*.4)-.5)*.035;
	// Faint concrete pad seams and parking bays, filtered at distance.
	vec2 joint_grid = p / 20.0;
	vec2 joint_width = max(fwidth(joint_grid), vec2(0.0001));
	vec2 joint_edge = abs(fract(joint_grid + 0.5) - 0.5);
	float joint = 1.0 - min(smoothstep(0.002, 0.002 + joint_width.x, joint_edge.x), smoothstep(0.002, 0.002 + joint_width.y, joint_edge.y));
	asphalt -= joint * layout.g * 0.018;
	float stripe_grid = (p.x + 155.0) / 9.0;
	float stripe = 1.0 - smoothstep(0.008, 0.008 + fwidth(stripe_grid), abs(fract(stripe_grid + 0.5) - 0.5));
	stripe *= min(1.0, 0.016 / max(fwidth(stripe_grid), 0.016));
	float bay = max(1.0 - step(6.5, abs(p.y + 30.0)), 1.0 - step(6.5, abs(p.y - 9.0)));
	asphalt = mix(asphalt, vec3(0.48,0.39,0.20), stripe * bay * layout.g);
	asphalt = mix(asphalt, vec3(0.60,0.59,0.51), layout.b);
	ALBEDO = mix(grass, asphalt, paving);
	ROUGHNESS = 1.0;
}
