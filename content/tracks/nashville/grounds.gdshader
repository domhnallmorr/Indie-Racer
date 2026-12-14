shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_infield_layout = true;
varying vec3 local_position;

#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void vertex() { local_position=VERTEX; }
void fragment() {
	vec2 p=local_position.xz;
	float patch=surface_noise(p*0.04)*0.7+surface_noise(p*0.15)*0.3;
	float grain=surface_noise(p*3.0)-0.5;
	vec3 grass=turf_sample(grass_texture,p);
	float luminance=dot(grass,vec3(0.2126,0.7152,0.0722));
	grass=mix(vec3(luminance),grass,0.85)*vec3(0.63,0.72,0.63);
	grass*=0.95+0.10*patch;
	float front_lawn=smoothstep(120.0,145.0,p.x)*(1.0-smoothstep(192.0,205.0,p.x))*(1.0-smoothstep(130.0,230.0,abs(p.y)));
	grass*=1.0+mix(0.02,0.068,front_lawn)*turf_stripes(p.yx);
	vec3 layout=vec3(0.0);
	if (use_infield_layout) {
		vec2 uv=(p+vec2(600.0,700.0))/vec2(1200.0,1400.0);
		layout=texture(infield_layout,uv).rgb;
		layout*=step(0.0,uv.x)*step(uv.x,1.0)*step(0.0,uv.y)*step(uv.y,1.0);
	}
	float paved=clamp(layout.r+layout.g+layout.b,0.0,1.0);
	vec3 asphalt=vec3(0.115,0.12,0.115)+grain*0.008;
	vec2 grid=p/17.0;
	vec2 edge=abs(fract(grid+0.5)-0.5);
	vec2 width=max(fwidth(grid),vec2(0.0001));
	vec2 joint=vec2(1.0)-smoothstep(vec2(0.002),vec2(0.002)+width,edge);
	asphalt-=max(joint.x,joint.y)*0.014;
	float stripe_grid=(p.y-77.0)/12.0;
	float stripe=1.0-smoothstep(0.008,0.008+fwidth(stripe_grid),abs(fract(stripe_grid+0.5)-0.5));
	stripe*=min(1.0,0.016/max(fwidth(stripe_grid),0.016));
	asphalt=mix(asphalt,vec3(0.48,0.44,0.24),stripe*layout.g);
	asphalt=mix(asphalt,vec3(0.44,0.45,0.42),layout.b);
	ALBEDO=mix(grass,asphalt,paved);
	ROUGHNESS=1.0;
}
