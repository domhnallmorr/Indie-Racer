shader_type spatial;

uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool racing_surface = false;
uniform bool concrete_surface = false;
uniform float brightness = 1.0;
varying vec2 surface_position;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

void vertex() { surface_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz; }

void fragment() {
	vec2 p=surface_position;
	vec3 base=texture(asphalt_texture,p/3.0).rgb;
	if (concrete_surface) { base=texture(concrete_texture,p/3.0).rgb; }
	float weather=surface_noise(p*0.075)*0.65+surface_noise(p*0.43)*0.35;
	base*=brightness*(0.91+0.18*weather);
	float rubber=0.0;
	if (concrete_surface) {
		base*=1.0-0.42*concrete_joints(p);
	} else if (racing_surface) {
		// UV: station and distance from the inside edge. UV2: curvature, width.
		float s=UV.x,lateral=UV.y,aa=max(fwidth(lateral),0.005);
		float wander=(surface_noise(vec2(s*0.09,3.1))-0.5)*0.12;
		float seam=surface_line(abs(mod(lateral+wander+2.1,4.2)-2.1),0.025,aa);
		float cell=floor(s/24.0);
		float crack_at=surface_hash(vec2(cell,4.7))*UV2.y;
		float jagged=(surface_noise(vec2(s*0.85,cell))-0.5)*0.45;
		float crack=surface_line(abs(lateral-crack_at-jagged),0.018,aa);
		crack*=smoothstep(0.0,2.0,mod(s,24.0))*(1.0-smoothstep(19.0,24.0,mod(s,24.0)));
		base*=1.0-max(seam*0.32,crack*0.36);
		float groove=1.0-smoothstep(1.2,4.0,abs(lateral-UV2.y*0.40)+(weather-0.5)*0.4);
		rubber=groove*(0.12+0.88*smoothstep(0.15,0.85,UV2.x));
		rubber*=0.8+0.2*surface_noise(vec2(s*0.065,lateral*6.0));
	}
	ALBEDO=base*(1.0-0.35*rubber);
	float grain=dot(base,vec3(0.333333));
	NORMAL=surface_bump(VERTEX,NORMAL,grain,concrete_surface ? 0.012 : 0.02);
	ROUGHNESS=0.96-0.10*rubber;
	SPECULAR=0.15;
}
