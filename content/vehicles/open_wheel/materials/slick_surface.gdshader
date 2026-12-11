shader_type spatial;
// Match the imported slick's two-sided rubber surface around the open rim.
render_mode cull_disabled;

uniform sampler2D rubber_grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 compound : source_color = vec4(0.095, 0.091, 0.087, 1.0);
varying vec3 wheel_point;
varying float tread;

void vertex() {
	wheel_point = VERTEX;
	tread = 1.0 - smoothstep(0.2, 0.9, abs(NORMAL.x));
}

void fragment() {
	// Wheel-local coordinates keep the circumferential scuffing on the rotating slick.
	float turn = atan(wheel_point.y, wheel_point.z) / TAU;
	float strip = texture(rubber_grain, vec2(wheel_point.x * 11.0, turn * 4.0)).r;
	float grain = texture(rubber_grain, vec2(wheel_point.x * 18.0, turn * 36.0)).r;
	float scrub = tread * (strip - 0.5);
	ALBEDO = compound.rgb * (0.90 + tread * 0.22 + scrub * 0.33 + (grain - 0.5) * 0.12);
	ROUGHNESS = 0.78 - tread * 0.17 + scrub * 0.13;
	SPECULAR = 0.21;
}
