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

float resurfacing(vec2 track_position, vec2 world_position, float road_width) {
	// Sparse paving repairs in station space follow the bank through each turn.
	float section=floor(track_position.x/109.0);
	float seed=surface_hash(vec2(section,7.1));
	float offset=track_position.x-(section*109.0+mix(32.0,77.0,seed));
	float half_length=mix(7.0,19.0,surface_hash(vec2(section,3.8)));
	float center=road_width*mix(0.28,0.65,surface_hash(vec2(section,12.7)));
	float half_width=mix(2.1,4.7,surface_hash(vec2(section,5.6)));
	float side=track_position.y-center-offset*0.047;
	float edge=max(abs(offset)-half_length,abs(side)-half_width);
	edge+=(surface_noise(world_position*1.1)-0.5)*0.34;
	float footprint=max(fwidth(track_position.x),fwidth(track_position.y));
	float repair=1.0-smoothstep(-0.15,0.12+footprint,edge);
	float repair_tone=mix(-0.24,0.10,step(0.77,seed));
	return step(0.17,seed)*repair*repair_tone;
}

void fragment() {
	vec2 p=surface_position;
	vec2 asphalt_uv=p/3.0;
	vec3 aggregate=texture(asphalt_texture,asphalt_uv).rgb;
	vec3 blended_aggregate=texture(asphalt_texture,asphalt_uv,2.4).rgb;
	vec3 base=mix(blended_aggregate,aggregate,0.46);
	float asphalt_height=dot(base,vec3(0.333333));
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
		base*=1.0-max(seam*0.17,crack*0.26);
		base*=1.0+resurfacing(UV,p,UV2.y);

		// Entry and exit rubber fans out from the low groove at each apex.
		float first_turn=smoothstep(182.0,236.0,s)*(1.0-smoothstep(535.0,585.0,s));
		float second_turn=smoothstep(758.0,816.0,s)*(1.0-smoothstep(1110.0,1164.0,s));
		float first_line=mix(0.69,0.12,smoothstep(206.0,358.0,s))+0.55*smoothstep(466.0,569.0,s);
		float second_line=mix(0.58,0.12,smoothstep(760.0,885.0,s))+0.54*smoothstep(1008.0,1140.0,s);
		float curve_coverage=first_turn+second_turn;
		float groove_fraction=0.46*(1.0-curve_coverage)+first_turn*first_line+second_turn*second_line;
		float meander=(surface_noise(vec2(s*0.031,9.3))-0.5)*0.66;
		float groove_distance=abs(lateral-UV2.y*groove_fraction+meander);
		float feather=mix(2.9,4.6,curve_coverage*(1.0-UV2.x*0.5));
		float buildup=1.0-smoothstep(0.7,feather+aa,groove_distance);
		float tire_lines=1.0-smoothstep(0.14,0.55+aa,abs(groove_distance-0.82));
		float variation=surface_noise(vec2(s*0.09,lateral*2.7));
		rubber=(0.79*buildup+0.21*tire_lines)*(0.10+0.90*curve_coverage)*(0.74+0.26*variation);
		// Paint is in the road material, so it follows every bank and cannot z-fight.
		float divider=min(abs(lateral-UV2.y*0.25),min(abs(lateral-UV2.y*0.5),abs(lateral-UV2.y*0.75)));
		vec2 chips=vec2(s*7.0,lateral*18.0);
		vec2 chip_footprint=fwidth(chips);
		float filter=smoothstep(0.35,1.35,max(chip_footprint.x,chip_footprint.y));
		float erosion=mix(surface_noise(chips),0.5,filter);
		float ragged_edge=0.032*smoothstep(0.24,0.78,erosion);
		float stripe=surface_line(divider,max(0.01,lane_line_width_m*0.5-ragged_edge),aa);
		float phase=mod(s,dash_period_m);
		float along_aa=max(fwidth(s),0.01);
		float tip_wear=erosion*0.14;
		float dash=smoothstep(tip_wear,tip_wear+along_aa,phase)
			*(1.0-smoothstep(dash_length_m-tip_wear-along_aa,dash_length_m-tip_wear+along_aa,phase));
		float turns=smoothstep(200.0,208.0,s)*(1.0-smoothstep(552.0,560.0,s));
		turns+=smoothstep(790.0,798.0,s)*(1.0-smoothstep(1132.0,1140.0,s));
		float wear=(0.98-0.23*erosion)*(1.0-0.13*rubber);
		paint=stripe*dash*clamp(turns,0.0,1.0)*wear;
	}
	base*=1.0-0.43*rubber;
	ALBEDO=mix(base,vec3(0.73,0.72,0.66),paint);
	EMISSION=ALBEDO*richmond_floodlight(COLOR.rgb)*0.82;
	NORMAL=surface_bump(VERTEX,NORMAL,asphalt_height,0.008);
	ROUGHNESS=0.97-0.11*rubber;
	SPECULAR=0.12;
}
