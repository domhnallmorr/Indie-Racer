// Metres along/across the road; UV2.x measures plan curvature.
uniform bool racing_surface = true;
uniform float floodlight_intensity = 0.0;
// Sample as height data. The pavement palette below supplies the colour.
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"
varying vec2 position_xz;
#include "res://shared/materials/track/road_wear.gdshaderinc"
uniform vec3 apron_tone = vec3(.305,.294,.272);
uniform vec3 road_tone = vec3(.245,.241,.232);
void vertex() { position_xz=VERTEX.xz; }
void fragment() {
 vec2 p=position_xz;
 float stone=road_stone(aggregate,p);
 float weather=racing_surface ? mix(wear_noise(p*.12),wear_noise(p*1.7),.4) : mix(wear_noise(p*.09),wear_noise(p*.55),.25);
 vec3 asphalt=racing_surface ? road_tone : apron_tone;
 asphalt*=1.0+(stone-.30)*1.12+(weather-.5)*.25;
 float rubber=0.0;
 float repairs=0.0;
 if(racing_surface) {
  float s=UV.x,lateral=UV.y,aa=max(fwidth(lateral),.012);
  float wander=(wear_noise(vec2(s*.18,3.1))-.5)*.18+(wear_noise(vec2(s*.9,7.2))-.5)*.06;
  float paving_lane=lateral+wander+2.4;
  float seam_distance=abs(mod(paving_lane,4.8)-2.4);
  float seam=1.0-smoothstep(.035,.035+aa,seam_distance);
  seam*=mix(.45,1.0,wear_noise(vec2(s*.065,floor(paving_lane/4.8))));
  // Branching tar repairs wander independently in each 18 m patch of paving.
  float cell=floor(s/18.0);
  float crack_at=wear_hash(vec2(cell,4.7))*UV2.y;
  float jagged=(wear_noise(vec2(s*1.3,cell))-.5)*.65;
  float crack=1.0-smoothstep(.025,.025+aa,abs(lateral-crack_at-jagged));
  crack*=smoothstep(0.0,1.0,mod(s,18.0))*(1.0-smoothstep(15.0,18.0,mod(s,18.0)));
  float cross_distance=abs(mod(s+wear_noise(vec2(lateral*.6,cell))*1.1+12.5,25.0)-12.5);
  float cross_crack=(1.0-smoothstep(.012,.012+max(fwidth(s),.01),cross_distance))*.12;
  cross_crack*=smoothstep(.45,.75,wear_noise(vec2(lateral*.35,cell)));
  float repair_visibility=1.0-smoothstep(.04,.32,aa);
  repairs=repair_visibility*max(seam*.28,max(crack*.35,cross_crack));
  // Paving runs age independently, with occasional darker resurfaced sections.
  float patch=wear_noise(vec2(s*.026,floor(paving_lane/4.8)));
  asphalt*=1.0-.12*smoothstep(.62,.78,patch)*repair_visibility;
  float turn=smoothstep(.12,.8,UV2.x);
  float offset=lateral-COLOR.g*UV2.y;
  rubber=racing_groove(UV,offset,turn,weather);
  asphalt*=1.0-loose_rubber(p,offset,turn);
 }
 ALBEDO=asphalt*(1.0-repairs)*(1.0-.43*rubber);
 NORMAL=surface_bump(VERTEX,NORMAL,stone,.005*(1.0-.55*rubber));
 EMISSION=ALBEDO*vec3(1.0,.95,.84)*COLOR.r*floodlight_intensity*.78;
 ROUGHNESS=.93-.23*rubber-.16*repairs;
 SPECULAR=.16+.10*rubber;
}
