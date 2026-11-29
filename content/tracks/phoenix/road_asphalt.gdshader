shader_type spatial;
uniform bool racing_surface = false;
uniform float lap_length = 1610.0;
// Use scan luminance as aggregate contrast in the track's existing asphalt palette.
uniform sampler2D aggregate_scan : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D aggregate_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D aggregate_roughness : repeat_enable, filter_linear_mipmap_anisotropic;
// UV is world metres; UV2 is lap station in metres and fraction across road.
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
// Blend the last metres into the start of the next lap so tire marks and joints close.
float lap_noise(vec2 coords, vec2 per_metre, float station) {
	float value = noise(coords);
	float blend = smoothstep(lap_length - 20.0, lap_length, station);
	if (blend > 0.0) {
		value = mix(value, noise(coords - per_metre * lap_length), blend);
	}
	return value;
}
void fragment() {
	float detail = 1.0-smoothstep(0.003,0.02,length(fwidth(UV)));
	float aggregate = (noise(UV*55.0)-0.5)*0.065*detail;
	float patches = (noise(UV*0.23)-0.5)*0.026 + (noise(UV*2.4)-0.5)*0.014;
	vec3 asphalt = vec3(0.245,0.25,0.255)+aggregate+patches;
	float rubber = 0.0;
	float surface_roughness = 0.96;
	if (racing_surface) {
		float s = UV2.x;
		float corner12 = smoothstep(155.0,235.0,s)*(1.0-smoothstep(480.0,610.0,s));
		float corner34 = smoothstep(965.0,1060.0,s)*(1.0-smoothstep(1395.0,1515.0,s));
		float corner = max(corner12,corner34);
		float dogleg = smoothstep(610.0, 690.0, s) * (1.0 - smoothstep(850.0, 950.0, s));
		float load_weight = max(corner, 0.55 * dogleg);
		float streaks = lap_noise(vec2(UV2.y * 260.0, s * 0.045), vec2(0.0, 0.045), s);
		float lateral = (UV2.y - COLOR.r) * 18.288;
		// Overlapping tire paths wander slightly about the recorded racing line.
		float drift = 0.65 * (lap_noise(vec2(s * 0.027, 3.0), vec2(0.027, 0.0), s) - 0.5);
		float offset = lateral - drift;
		float worn = exp(-offset * offset / 10.5);
		float tire_offset = abs(offset) - 0.8;
		float tire_paths = exp(-tire_offset * tire_offset / 0.65);
		float wear = lap_noise(vec2(offset * 4.0, s * 0.10), vec2(0.0, 0.10), s);
		float rubbered_lane = worn * (0.42 + 0.25 * wear + 0.14 * streaks) + 0.11 * tire_paths;
		rubber = rubbered_lane * mix(0.48, 1.0, load_weight);
		vec2 scan_uv = UV * 0.5; // Two metres per scan tile.
		float grain = dot(texture(aggregate_scan, scan_uv).rgb, vec3(0.299, 0.587, 0.114));
		vec3 pavement = vec3(0.095, 0.096, 0.098) + grain * 1.16 + patches;
		// Subtle paving joints stay aligned with the lanes around the lap.
		float outer_m = UV2.y * 18.288;
		float joint = abs(mod(outer_m + 0.035 * lap_noise(vec2(s * 0.4, 8.0), vec2(0.4, 0.0), s), 6.096) - 3.048);
		float footprint = max(fwidth(outer_m), 0.008);
		float seam = (1.0 - smoothstep(0.012, 0.022 + footprint, joint)) * min(1.0, 0.035 / footprint);
		pavement *= 1.0 - seam * 0.23;
		asphalt = pavement;
		NORMAL_MAP = texture(aggregate_normal, scan_uv).rgb;
		NORMAL_MAP_DEPTH = mix(0.44, 0.16, rubber);
		surface_roughness = clamp(texture(aggregate_roughness, scan_uv).r + 0.08, 0.0, 1.0);
		asphalt = mix(asphalt,vec3(0.085,0.087,0.09),rubber);
		// Fine parallel rubber streaks and scattered marbles above the groove.
		float marbles = step(0.975,hash(floor(UV*15.0)))*detail*load_weight;
		asphalt *= 1.0-marbles*0.25*(1.0-smoothstep(0.15,0.5,UV2.y));
	}
	ALBEDO = asphalt;
	ROUGHNESS = surface_roughness-rubber*0.15;
}
