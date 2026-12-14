shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool use_infield_layout = true;
varying vec3 local_position;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { local_position=VERTEX; }
void fragment() {
	vec2 p=local_position.xz;
	float patch=noise(p*0.04)*0.7+noise(p*0.15)*0.3;
	float grain=noise(p*3.0)-0.5;
	vec3 grass=mix(vec3(0.09,0.17,0.046),vec3(0.23,0.30,0.095),0.32+0.30*patch);
	grass*=.92+.15*noise(p*.008);
	grass*=turf_fibres(turf_detail,p);
	float front_lawn=smoothstep(125.0,155.0,p.y)*(1.0-smoothstep(235.0,265.0,p.y))*(1.0-smoothstep(305.0,360.0,abs(p.x)));
	float mowing=turf_stripes(p);
	grass*=1.0+mix(0.025,0.068,front_lawn)*mowing;
	vec2 uv=(p+vec2(1100.0,1000.0))/vec2(2200.0,2000.0);
	vec3 layout=vec3(0.0);
	if (use_infield_layout) { layout=texture(infield_layout,uv).rgb; }
	layout*=step(0.0,uv.x)*step(uv.x,1.0)*step(0.0,uv.y)*step(uv.y,1.0);
	float paved=clamp(layout.r+layout.g+layout.b,0.0,1.0);
	vec3 asphalt=vec3(0.115,0.12,0.115)+grain*0.008;
	vec2 grid=p/17.0;
	vec2 edge=abs(fract(grid+0.5)-0.5);
	vec2 width=max(fwidth(grid),vec2(0.0001));
	vec2 joint=vec2(1.0)-smoothstep(vec2(0.002),vec2(0.002)+width,edge);
	asphalt-=max(joint.x,joint.y)*0.014;
	float stripe_grid=(p.x+310.0)/14.0;
	float stripe=1.0-smoothstep(0.008,0.008+fwidth(stripe_grid),abs(fract(stripe_grid+0.5)-0.5));
	stripe*=min(1.0,0.016/max(fwidth(stripe_grid),0.016));
	asphalt=mix(asphalt,vec3(0.48,0.44,0.24),stripe*layout.g);
	asphalt=mix(asphalt,vec3(0.44,0.45,0.42),layout.b);
	ALBEDO=mix(grass,asphalt,paved);
	ROUGHNESS=1.0;
}
