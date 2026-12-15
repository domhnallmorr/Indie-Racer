shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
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
	float concourse=min(layout.r,layout.g)*step(130.0,p.x);
	float garage_slabs=max(layout.g+layout.b-1.0,0.0);
	float service_lot=max(layout.r+layout.b-1.0,0.0);
	float garage_lot=clamp(garage_slabs+service_lot,0.0,1.0);
	float access_road=max(layout.g-layout.r-layout.b,0.0);
	float paved=clamp(layout.r+layout.g+layout.b-concourse,0.0,1.0);
	vec3 asphalt=vec3(0.115,0.12,0.115)+grain*0.008;
	vec2 grid=p/17.0;
	vec2 edge=abs(fract(grid+0.5)-0.5);
	vec2 width=max(fwidth(grid),vec2(0.0001));
	vec2 joint=vec2(1.0)-smoothstep(vec2(0.002),vec2(0.002)+width,edge);
	vec3 tarmac=texture(asphalt_texture,p/3.0).rgb*(0.96+0.22*patch);
	float paddock=step(-135.0,p.x)*step(p.x,130.0)*step(abs(p.y),283.0);
	asphalt-=max(joint.x,joint.y)*0.014*(1.0-paddock);
	asphalt=mix(asphalt,tarmac,0.36*paddock);
	asphalt=mix(asphalt,vec3(0.44,0.45,0.42),max(layout.b-garage_lot,0.0));
	float slab_coord=(abs(p.y)-71.0)/6.0;
	float slab_joint=1.0-smoothstep(0.003,0.003+fwidth(slab_coord),abs(fract(slab_coord+0.5)-0.5));
	vec3 service_asphalt=mix(vec3(0.105,0.11,0.107),tarmac,0.48);
	vec3 garage_concrete=vec3(0.29,0.285,0.265)*(0.89+0.19*patch)+grain*0.017-slab_joint*0.045;
	// Blue marks both materials in the new lot. Blend across its two-channel boundary.
	asphalt=mix(asphalt,mix(service_asphalt,garage_concrete,garage_slabs/max(garage_lot,0.001)),garage_lot);
	vec3 access_asphalt=mix(vec3(0.17,0.175,0.165),tarmac,0.32);
	float access_join=smoothstep(199.0,220.0,abs(p.y))*(1.0-smoothstep(-193.0,-185.0,p.x));
	access_asphalt=mix(access_asphalt,mix(vec3(0.28,0.285,0.275),tarmac,0.2),access_join);
	asphalt=mix(asphalt,access_asphalt,access_road);
	asphalt=mix(asphalt,tarmac,concourse/max(paved,0.001));
	ALBEDO=mix(grass,asphalt,paved);
	float surface_detail=mix(luminance,dot(tarmac,vec3(0.333333)),concourse);
	NORMAL=surface_bump(VERTEX,NORMAL,surface_detail,0.024*(1.0-paved)+0.012*concourse);
	ROUGHNESS=1.0;
	SPECULAR=0.08;
}
