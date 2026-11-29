shader_type spatial;
render_mode cull_disabled;

uniform vec4 dry_colour : source_color = vec4(0.40, 0.38, 0.25, 1.0);
uniform vec4 grass_colour : source_color = vec4(0.34, 0.37, 0.22, 1.0);
uniform bool use_layout = true;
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
	float blades = mix(noise(p*vec2(95.0,18.0)),.5,smoothstep(.008,.08,footprint));
	vec3 grass = mix(dry_colour.rgb, grass_colour.rgb, patches);
	grass *= .78+tufts*.28+grain*.16+(blades-.5)*.12;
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
