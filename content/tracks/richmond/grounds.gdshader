shader_type spatial;
render_mode cull_disabled;

uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_infield_layout = true;
uniform bool all_concrete = false;
varying vec2 surface_position;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void vertex() { surface_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz; }
void fragment() {
	vec2 p=surface_position;
	float patch=surface_noise(p*0.04)*0.7+surface_noise(p*0.15)*0.3;
	vec3 grass=texture(grass_texture,p/2.0).rgb;
	float luminance=dot(grass,vec3(0.2126,0.7152,0.0722));
	grass=mix(vec3(luminance),grass,0.82)*vec3(0.64,0.78,0.65);
	grass*=0.88+0.24*patch;
	// Subtle mown bands distinguish Richmond's maintained infield grass.
	float lawn=(1.0-smoothstep(200.0,245.0,abs(p.x)))*(1.0-smoothstep(112.0,140.0,abs(p.y)));
	float mowing=0.96+0.04*smoothstep(0.45,0.55,fract((p.x+p.y*0.13)/13.0));
	grass*=mix(1.0,mowing,lawn);
	vec2 uv=(p+vec2(270.0,160.0))/vec2(540.0,320.0);
	vec3 layout=vec3(0.0);
	if (all_concrete) {
		layout.b=1.0;
	} else if (use_infield_layout) {
		layout=texture(infield_layout,uv).rgb;
		layout*=step(0.0,uv.x)*step(0.0,uv.y)*step(uv.x,1.0)*step(uv.y,1.0);
	}
	float paved=clamp(layout.r+layout.g+layout.b,0.0,1.0);
	vec3 asphalt=texture(asphalt_texture,p/3.0).rgb*(0.92+0.16*patch);
	vec2 grid=p/17.0;
	vec2 edge=abs(fract(grid+0.5)-0.5);
	vec2 width=max(fwidth(grid),vec2(0.0001));
	vec2 joint=vec2(1.0)-smoothstep(vec2(0.002),vec2(0.002)+width,edge);
	asphalt-=max(joint.x,joint.y)*0.014;
	float stripe_grid=(p.x+73.0)/8.0;
	float stripe=1.0-smoothstep(0.008,0.008+fwidth(stripe_grid),abs(fract(stripe_grid+0.5)-0.5));
	stripe*=min(1.0,0.016/max(fwidth(stripe_grid),0.016));
	asphalt=mix(asphalt,vec3(0.48,0.44,0.24),stripe*layout.g);
	vec3 concrete=texture(concrete_texture,p/3.0).rgb;
	concrete*=1.0-0.35*concrete_joints(p);
	asphalt=mix(asphalt,concrete,layout.b);
	float service_paint=smoothstep(0.51,0.92,min(layout.r,layout.g));
	asphalt=mix(asphalt,vec3(0.52,0.47,0.30),service_paint*0.82);
	vec3 base=mix(grass,asphalt,paved);
	ALBEDO=base;
	NORMAL=surface_bump(VERTEX,NORMAL,dot(base,vec3(0.333333)),mix(0.025,0.012,paved));
	ROUGHNESS=1.0;
	SPECULAR=0.08;
}
