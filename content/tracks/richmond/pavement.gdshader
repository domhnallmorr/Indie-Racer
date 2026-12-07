shader_type spatial;

uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool racing_surface = false;
uniform float brightness = 1.0;
// Authored paint dimensions; three dividers split the road into four lanes.
uniform float lane_line_width_m = 0.15;
uniform float dash_length_m = 3.0;
uniform float dash_period_m = 9.0;
varying vec2 surface_position;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"
#include "res://content/tracks/richmond/floodlight_fill.gdshaderinc"

void vertex() { surface_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz; }

void fragment() {
	vec2 p=surface_position;
	vec3 base=texture(asphalt_texture,p/3.0).rgb;
	float weather=surface_noise(p*0.065)*0.65+surface_noise(p*0.4)*0.35;
	base*=brightness*(0.91+0.18*weather);
	float rubber=0.0;
	float paint=0.0;
	if (racing_surface) {
		// UV: source station, metres from inside edge. UV2: corner weight, width.
		float s=UV.x,lateral=UV.y,aa=max(fwidth(lateral),0.004);
		float wander=(surface_noise(vec2(s*0.09,3.1))-0.5)*0.12;
		float seam=surface_line(abs(mod(lateral+wander+2.1,4.2)-2.1),0.02,aa);
		float cell=floor(s/27.0);
		float crack_at=surface_hash(vec2(cell,4.7))*UV2.y;
		float jagged=(surface_noise(vec2(s*0.85,cell))-0.5)*0.45;
		float crack=surface_line(abs(lateral-crack_at-jagged),0.015,aa);
		crack*=smoothstep(0.0,2.0,mod(s,27.0))*(1.0-smoothstep(22.0,27.0,mod(s,27.0)));
		base*=1.0-max(seam*0.25,crack*0.3);
		float groove=1.0-smoothstep(1.1,4.7,abs(lateral-UV2.y*0.36)+(weather-0.5)*0.4);
		rubber=groove*(0.12+0.88*UV2.x)*(0.8+0.2*surface_noise(vec2(s*0.065,lateral*6.0)));
		// Paint is in the road material, so it follows every bank and cannot z-fight.
		float divider=min(abs(lateral-UV2.y*0.25),min(abs(lateral-UV2.y*0.5),abs(lateral-UV2.y*0.75)));
		float stripe=surface_line(divider,lane_line_width_m*0.5,aa);
		float phase=mod(s,dash_period_m);
		float along_aa=max(fwidth(s),0.01);
		float dash=smoothstep(0.0,along_aa,phase)*(1.0-smoothstep(dash_length_m-along_aa,dash_length_m+along_aa,phase));
		float turns=smoothstep(200.0,208.0,s)*(1.0-smoothstep(552.0,560.0,s));
		turns+=smoothstep(790.0,798.0,s)*(1.0-smoothstep(1132.0,1140.0,s));
		float wear=0.88+0.12*surface_noise(p*16.0);
		paint=stripe*dash*clamp(turns,0.0,1.0)*wear;
	}
	base*=1.0-0.30*rubber;
	ALBEDO=mix(base,vec3(0.73,0.72,0.66),paint);
	EMISSION=ALBEDO*richmond_floodlight(COLOR.rg)*0.82;
	NORMAL=surface_bump(VERTEX,NORMAL,dot(base,vec3(0.333333)),0.016);
	ROUGHNESS=0.97-0.08*rubber;
	SPECULAR=0.12;
}
