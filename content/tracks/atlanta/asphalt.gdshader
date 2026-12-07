shader_type spatial;
// Metres along/across the road; UV2.x measures plan curvature.
uniform bool racing_surface = true;
uniform float floodlight_intensity = 0.0;
varying vec2 position_xz;
float hash(vec2 p) {
 vec3 cell=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 cell+=dot(cell,cell.yzx+33.33);
 return fract((cell.x+cell.y)*cell.z);
}
float noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { position_xz=VERTEX.xz; }
void fragment() {
 vec2 p=position_xz;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 // Rotate the grain off the world axes and average it out before it goes subpixel.
 vec2 grain_space=vec2(dot(p,vec2(.8,.6)),dot(p,vec2(-.6,.8)));
 float grain=(noise(grain_space*54.0)-.5)*(1.0-smoothstep(.005,.024,footprint));
 float weather=racing_surface ? mix(noise(p*.12),noise(p*1.7),.4) : mix(noise(p*.09),noise(p*.55),.25);
 float grain_contrast=racing_surface ? .065 : .032;
 vec3 asphalt=vec3(.40,.39,.365)+vec3(grain*grain_contrast+(weather-.5)*.065);
 float rubber=0.0;
 if(racing_surface) {
  float s=UV.x,lateral=UV.y,aa=max(fwidth(lateral),.012);
  float wander=(noise(vec2(s*.18,3.1))-.5)*.18+(noise(vec2(s*.9,7.2))-.5)*.06;
  float paving_lane=lateral+wander+2.4;
  float seam_distance=abs(mod(paving_lane,4.8)-2.4);
  float seam=1.0-smoothstep(.035,.035+aa,seam_distance);
  seam*=mix(.45,1.0,noise(vec2(s*.065,floor(paving_lane/4.8))));
  // Branching tar repairs wander independently in each 18 m patch of paving.
  float cell=floor(s/18.0);
  float crack_at=hash(vec2(cell,4.7))*UV2.y;
  float jagged=(noise(vec2(s*1.3,cell))-.5)*.65;
  float crack=1.0-smoothstep(.025,.025+aa,abs(lateral-crack_at-jagged));
  crack*=smoothstep(0.0,1.0,mod(s,18.0))*(1.0-smoothstep(15.0,18.0,mod(s,18.0)));
  float cross_distance=abs(mod(s+noise(vec2(lateral*.6,cell))*1.1+12.5,25.0)-12.5);
  float cross_crack=(1.0-smoothstep(.012,.012+max(fwidth(s),.01),cross_distance))*.12;
  cross_crack*=smoothstep(.45,.75,noise(vec2(lateral*.35,cell)));
  float repair_visibility=1.0-smoothstep(.04,.32,footprint);
  asphalt*=1.0-repair_visibility*max(seam*.17,max(crack*.19,cross_crack));
  float groove=1.0-smoothstep(1.0,3.8,abs(lateral-UV2.y*.43)+(weather-.5)*.5);
  rubber=groove*(.12+.88*smoothstep(.12,.8,UV2.x));
  rubber*=.8+.2*noise(vec2(s*.06,lateral*8.0));
 }
 ALBEDO=asphalt*(1.0-.34*rubber);
 EMISSION=ALBEDO*vec3(1.0,.95,.84)*COLOR.r*floodlight_intensity*.78;
 ROUGHNESS=.96-.10*rubber;
 SPECULAR=.12;
}
