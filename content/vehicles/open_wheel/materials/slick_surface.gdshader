shader_type spatial;
// Match the imported slick's two-sided rubber surface around the open rim.
render_mode cull_disabled;

uniform sampler2D rubber_grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 compound : source_color = vec4(0.095, 0.091, 0.087, 1.0);
varying vec3 wheel_point;
varying float tread;

void vertex() {
	wheel_point = VERTEX;
	// Blend across the shoulder rings of the 348 mm section slick.
	float shoulder = smoothstep(0.115, 0.174, abs(VERTEX.x));
	tread = 1.0 - shoulder;
	if (length(VERTEX.yz) > 0.275) {
		vec3 radial = vec3(0.0, normalize(VERTEX.yz));
		NORMAL = normalize(mix(radial, vec3(sign(VERTEX.x), 0.0, 0.0), shoulder));
	}
}

void fragment() {
	// Wheel-local coordinates keep the circumferential scuffing on the rotating slick.
	float turn = atan(wheel_point.y, wheel_point.z) / TAU;
	float strip = texture(rubber_grain, vec2(wheel_point.x * 11.0, turn * 4.0)).r;
	float grain = texture(rubber_grain, vec2(wheel_point.x * 18.0, turn * 36.0)).r;
	float scrub = tread * (strip - 0.5);
	float wear = texture(rubber_grain, vec2(wheel_point.x * 2.8, turn)).r;
	float polish = tread * smoothstep(0.24, 0.78, wear);
	ALBEDO = compound.rgb * (0.88 + tread * 0.25 + scrub * 0.48 + (grain - 0.5) * 0.21 + polish * 0.15);
	ROUGHNESS = 0.82 - tread * 0.19 + scrub * 0.07 - polish * 0.055;
	SPECULAR = 0.17 + 0.10 * tread;
}
