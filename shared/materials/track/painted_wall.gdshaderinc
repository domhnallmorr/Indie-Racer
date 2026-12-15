render_mode cull_disabled;
uniform float floodlight_intensity = 0.0;
uniform sampler2D concrete : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
uniform vec4 wall_paint : source_color = vec4(.936,.931,.911,1.);
uniform float contact_strength = 1.0;
void fragment() {
 vec2 footprint = fwidth(UV);
 float grain = texture(concrete,UV/2.6).g;
 float seam = abs(mod(UV.x+3.,6.)-3.);
 float joint = surface_line(seam,.012,footprint.x);
 float panel = surface_noise(vec2(floor((UV.x+3.)/6.),1.));
 float rain = surface_noise(UV*vec2(4.5,.9));
 float grime = (1.-smoothstep(.02,.42,UV.y))*(.12+.19*rain);
 float streak = smoothstep(.7,1.2,UV.y)*smoothstep(.55,.92,rain);
 float wear = 1.-.26*joint-.13*streak-grime+.1*(panel-.5)+.72*(grain-.62);
 float rubber = wall_rubber(UV,UV2,grain)*contact_strength;
 ALBEDO = mix(wall_paint.rgb*wear,vec3(.024,.022,.021),rubber);
 EMISSION = ALBEDO*vec3(1.,.95,.84)*COLOR.r*floodlight_intensity*.36;
 ROUGHNESS = .95-.21*rubber;
 SPECULAR = .12;
}
