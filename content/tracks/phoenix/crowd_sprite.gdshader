shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D fans : source_color, filter_linear_mipmap, repeat_disable;
uniform float light_level : hint_range(0.0, 1.0) = 1.0;
uniform float distance_softening : hint_range(0.0, 1.0) = 0.5;
uniform bool shade_from_instance_alpha = false;
uniform bool standing_only = false;
uniform float standing_fraction = 0.055;
uniform float cheering = 0.0;

varying flat vec2 cell;
varying flat float exposure;

void vertex() {
	// Seven seated rows, then two standing rows. The seed belongs to the seat.
	vec4 seed = INSTANCE_CUSTOM;
	float id = min(floor(seed.x * 56.0),55.0);
	bool up = standing_only || seed.y < standing_fraction + cheering;
	if (up) {
		id = 56.0 + min(floor(seed.x * 16.0),15.0);
	}
	cell = vec2(mod(id,8.0),floor(id / 8.0));
	if (seed.z < 0.5) { UV.x = 1.0 - UV.x; }
	// Resize about the shoes so a standing fan stays on the same step.
	float height = standing_only ? 1.0 : (up ? 1.44 : 1.0);
	VERTEX.y *= height;
	VERTEX.y += (height - 1.0) * 0.61;
	VERTEX.x *= up ? 1.47 : 1.09;
	if (seed.w < 0.19) {
		float movement = sin(TIME * (1.3 + seed.z) + seed.x * 27.0);
		VERTEX.y += movement * (up ? 0.035 : 0.012) * (1.0 - UV.y);
	}
	exposure = mix(0.91,1.09,seed.w) * (shade_from_instance_alpha ? COLOR.a : 1.0);
}

void fragment() {
	vec2 at = (cell + UV) / vec2(8.0,9.0);
	// Cap the mip level before neighbouring atlas cells merge in the distance.
	vec2 footprint = fwidth(UV) * vec2(128.0,192.0);
	float lod = clamp(log2(max(1.0,max(footprint.x,footprint.y))) + distance_softening * 0.35,0.0,4.0);
	vec4 fan = textureLod(fans,at,lod);
	if (fan.a < mix(0.52,0.39,lod * 0.25)) { discard; }
	ALBEDO = fan.rgb * light_level * exposure;
}
