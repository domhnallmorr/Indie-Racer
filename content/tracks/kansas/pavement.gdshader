shader_type spatial;

uniform sampler2D asphalt_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool racing_surface = false;
uniform bool concrete_surface = false;
uniform float brightness = 1.0;
uniform float lap_length = 2415.885;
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
		// UV: station and distance from the inside edge. UV2.x: road width.
		float station=UV.x,lateral=UV.y,aa=max(fwidth(lateral),0.005);
		vec3 fine_grain=texture(asphalt_texture,p/3.0,2.4).rgb;
		fine_grain*=brightness*(0.91+0.18*weather);
		base=mix(base,fine_grain,0.68);
		float wander=(surface_lap_noise(station,lap_length,0.09,3.1)-0.5)*0.12;
		float seam=surface_line(abs(mod(lateral+wander+2.1,4.2)-2.1),0.025,aa);
		float repair=station/lap_length*round(lap_length/24.0);
		float cell=floor(repair);
		float along=fract(repair);
		float crack_at=surface_hash(vec2(cell,4.7))*UV2.x;
		float jagged=(surface_noise(vec2(station*0.85,cell))-0.5)*0.45;
		float crack=surface_line(abs(lateral-crack_at-jagged),0.018,aa);
		crack*=smoothstep(0.0,0.08,along)*(1.0-smoothstep(0.79,1.0,along));
		base*=1.0-max(seam*0.24,crack*0.20);

		float exit_two=smoothstep(790.0,1040.0,station);
		float turns_three_four=smoothstep(1410.0,1640.0,station)*(1.0-smoothstep(1930.0,2250.0,station));
		float frontstretch=smoothstep(2150.0,2310.0,station);
		float groove_fraction=mix(0.61,0.37,smoothstep(220.0,425.0,station))+0.23*exit_two
			-0.22*turns_three_four+0.01*frontstretch;
		float groove_center=UV2.x*groove_fraction;
		float line_band=1.0-smoothstep(0.75,4.7,abs(lateral-groove_center)+(weather-0.5)*0.45);
		float groove_strength=mix(0.42,0.80,smoothstep(30.0,340.0,station))-0.46*exit_two
			+0.42*turns_three_four+0.08*frontstretch;
		rubber=line_band*groove_strength*(0.84+0.16*weather);
	}
	ALBEDO=base*(1.0-0.35*rubber);
	float grain=dot(base,vec3(0.333333));
	float bump_strength=racing_surface ? 0.006 : 0.02;
	NORMAL=surface_bump(VERTEX,NORMAL,grain,concrete_surface ? 0.012 : bump_strength);
	ROUGHNESS=0.96-0.10*rubber;
	SPECULAR=0.15;
}
