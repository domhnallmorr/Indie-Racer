shader_type spatial;
render_mode cull_disabled;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
uniform sampler2D concrete : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
 float height=UV.y;
 float grain=texture(concrete,UV/2.6).g;
 float joint=1.0-smoothstep(.014,.014+max(fwidth(UV.x),.01),abs(mod(UV.x+3.0,6.0)-3.0));
 float dirt=(1.0-smoothstep(.05,.5,height))*.19;
 float streak=sin(UV.x*9.7)*sin(UV.x*1.3)*.012;
 vec3 turquoise=mix(vec3(.33,.50,.50),vec3(.42,.59,.58),smoothstep(.8,1.18,height));
 vec3 paint=turquoise*(1.0-dirt-joint*.13+streak+(grain-.62)*.68);
 paint*=1.-.94*wall_rubber(UV,UV2,grain);
 float mottling=surface_noise(UV*vec2(2.8,8.0));
 float runoff=surface_noise(vec2(UV.x*14.0,0.0))*(1.0-smoothstep(.06,.55,height));
 vec3 bare=mix(vec3(.37,.36,.32),vec3(.60,.59,.54),mottling);
 bare*=1.0-joint*.22-runoff*.24+(grain-.5)*.14;
 ALBEDO=mix(paint,bare,step(.5,UV2.x)*(1.-step(.5,UV2.y)));
 ROUGHNESS=.93;
 SPECULAR=.12;
}
