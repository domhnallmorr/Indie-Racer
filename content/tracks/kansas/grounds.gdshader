shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D infield_layout : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_infield_layout = true;
varying vec2 surface_position;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void vertex() { surface_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz; }

void fragment() {
	vec2 p=surface_position;
	vec3 grass=turf_sample(grass_texture,p);
	// Keep the sunlit turf a restrained green rather than fluorescent yellow.
	float grass_luminance=dot(grass,vec3(0.2126,0.7152,0.0722));
	grass=mix(vec3(grass_luminance),grass,0.82)*vec3(0.56,0.66,0.60);
	float patch=surface_noise(p*0.027)*0.7+surface_noise(p*0.13)*0.3;
	grass*=0.95+0.10*patch;
	float outer_field=smoothstep(365.0,620.0,length(p*vec2(0.75,1.0)));
	float field_tone=surface_noise(p*vec2(0.0025,0.0040));
	grass*=mix(vec3(1.0),mix(vec3(0.82,0.88,0.87),vec3(1.12,1.12,0.99),field_tone),outer_field);
	float front_lawn=smoothstep(125.0,155.0,p.y)*(1.0-smoothstep(235.0,265.0,p.y))*(1.0-smoothstep(305.0,360.0,abs(p.x)));
	grass*=1.0+0.068*turf_stripes(p)*front_lawn;
	vec3 layout=vec3(0.0);
	if (use_infield_layout) {
		vec2 uv=(p+vec2(540.0,340.0))/vec2(1080.0,680.0);
		layout=texture(infield_layout,uv).rgb;
		layout*=step(0.0,uv.x)*step(uv.x,1.0)*step(0.0,uv.y)*step(uv.y,1.0);
	}
	float paved=clamp(layout.r+layout.g+layout.b,0.0,1.0);
	vec3 asphalt=texture(asphalt_texture,p/3.0).rgb;
	asphalt*=0.91+0.18*patch;
	float stripe_grid=(p.x+310.0)/14.0;
	float stripe=surface_line(abs(fract(stripe_grid+0.5)-0.5),0.008,fwidth(stripe_grid));
	asphalt=mix(asphalt,vec3(0.48,0.44,0.24),stripe*layout.g);
	vec3 concrete=texture(concrete_texture,p/3.0).rgb;
	concrete*=1.0-0.42*concrete_joints(p);
	vec3 paving=mix(asphalt,concrete,layout.b);
	vec3 base=mix(grass,paving,paved);
	ALBEDO=base;
	NORMAL=surface_bump(VERTEX,NORMAL,dot(base,vec3(0.333333)),mix(0.035,0.015,paved));
	ROUGHNESS=1.0;
	SPECULAR=0.08;
}
