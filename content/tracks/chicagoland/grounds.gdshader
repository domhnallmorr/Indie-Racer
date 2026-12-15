shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D event_paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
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
	if (!use_infield_layout) {
		// Paint directly into the sloping grass between the apron and pit road.
		vec2 logo_uv=(p-vec2(0.,219.))/vec2(168.,27.)+.5;
		vec4 decal=texture(event_paint,logo_uv);
		float inside=step(max(abs(logo_uv.x-.5),abs(logo_uv.y-.5)),.5);
		grass=mix(grass,decal.rgb*(.84+.12*patch+.04*mowing),inside*decal.a*.92);
	}
	vec2 uv=(p+vec2(1100.0,1000.0))/vec2(2200.0,2000.0);
	vec3 layout=vec3(0.0);
	if (use_infield_layout) { layout=texture(infield_layout,uv).rgb; }
	layout*=step(0.0,uv.x)*step(uv.x,1.0)*step(0.0,uv.y)*step(uv.y,1.0);
	float paved=clamp(layout.r+layout.g+layout.b,0.0,1.0);
	vec3 asphalt=vec3(0.133,0.137,0.138)*(.86+.24*patch)+grain*0.019;
	vec2 grid=p/17.0;
	vec2 edge=abs(fract(grid+0.5)-0.5);
	vec2 width=max(fwidth(grid),vec2(0.0001));
	vec2 joint=vec2(1.0)-smoothstep(vec2(0.002),vec2(0.002)+width,edge);
	asphalt-=max(joint.x,joint.y)*0.014;
	float stripe_grid=(abs(p.x)-55.0)/14.0;
	float stripe=1.0-smoothstep(0.008,0.008+fwidth(stripe_grid),abs(fract(stripe_grid+0.5)-0.5));
	stripe*=min(1.0,0.016/max(fwidth(stripe_grid),0.016));
	asphalt=mix(asphalt,vec3(0.48,0.44,0.24),stripe*layout.g);
	asphalt=mix(asphalt,vec3(0.34,0.35,0.33)*(.88+.21*patch)+grain*.02,layout.b);
	// White apron markings and paired yellow lanes along the garage access roads.
	vec2 road=abs(vec2(abs(p.x)-158.,p.y-105.));
	float lanes=max((1.-smoothstep(.085,.085+width.x*16.,abs(road.x-2.95)))*step(abs(p.y),131.),
					(1.-smoothstep(.085,.085+width.y*16.,abs(road.y-2.95)))*step(abs(p.x),281.));
	lanes*=1.-smoothstep(.017,.13,max(width.x,width.y));
	float apron=step(58.,abs(p.x))*step(abs(p.x),149.);
	float bays=1.-smoothstep(.07,.07+width.x*16.,abs(mod(abs(p.x)-58.,6.)-3.));
	bays*=1.-smoothstep(.01,.08,width.x);
	float zone=step(9.,abs(mod(p.y+135.,140.)-70.))*step(abs(mod(p.y+135.,140.)-70.),18.);
	asphalt=mix(asphalt,vec3(.62,.54,.27),lanes*layout.r*.68);
	asphalt=mix(asphalt,vec3(.54,.55,.49),bays*zone*apron*layout.r*.58);
	ALBEDO=mix(grass,asphalt,paved);
	ROUGHNESS=1.0;
}
