shader_type spatial;
render_mode cull_disabled;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
// UV.x is lap distance; UV.y is height on the track-facing wall, or negative elsewhere.
uniform float lap_length = 2414.016;
uniform sampler2D wall_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 concrete : source_color;
uniform vec4 navy : source_color = vec4(.125, .243, .396, 1.0);
uniform vec4 red : source_color = vec4(.722, .196, .212, 1.0);
uniform vec4 ivory : source_color = vec4(.925, .906, .851, 1.0);

void fragment() {
	float stone = texture(wall_grain,UV/2.6).g;
	float rubber = wall_rubber(UV,UV2,stone);
	float station = mod(UV.x + .5 * lap_length, lap_length) - .5 * lap_length;
	float height = UV.y;
	vec3 paint = concrete.rgb;
	if (abs(station) < 24.0 && height >= .14 && height < 1.12) {
		paint = height < .30 ? red.rgb : navy.rgb;
		float checker_x = abs(station) - 11.15;
		float checker_y = height - .38;
		if (checker_x >= 0.0 && checker_x < 2.70 && checker_y >= 0.0 && checker_y < .66) {
			float square = floor(checker_x / .54) + floor(checker_y / .33);
			paint = mod(square, 2.0) < 1.0 ? ivory.rgb : paint;
		}
	}
	float joint = surface_line(abs(mod(station+3.,6.)-3.),.012,fwidth(station));
	float dirt = (1.-smoothstep(.02,.42,height))*(.12+.19*surface_noise(UV*vec2(4.5,.9)));
	float fade = smoothstep(24.,26.,abs(station))*step(.5,UV2.y);
	ALBEDO = paint * (1.+.62*(stone-.62)) * (1.-fade*(.22*joint+dirt)) * (1.-.94*rubber*fade);
	ROUGHNESS = .95;
}
