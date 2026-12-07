shader_type spatial;
// Metres along/across the road; UV2.x measures plan curvature.
uniform bool racing_surface = true;
varying vec2 position_xz;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { position_xz=VERTEX.xz; }
void fragment() {
 vec2 p=position_xz;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float aggregate=mix(noise(p*95.0),.5,smoothstep(.003,.025,footprint));
 float weather=noise(p*.12)*.6+noise(p*1.7)*.4;
 vec3 asphalt=vec3(.40,.39,.365)+vec3((aggregate-.5)*.14+(weather-.5)*.065);
 float rubber=0.0;
 if(racing_surface) {
  float s=UV.x,lateral=UV.y,aa=max(fwidth(lateral),.012);
  float wander=(noise(vec2(s*.18,3.1))-.5)*.18+(noise(vec2(s*.9,7.2))-.5)*.06;
  float seam_distance=abs(mod(lateral+wander+2.4,4.8)-2.4);
  float seam=(1.0-smoothstep(.020,.020+aa,seam_distance))*min(1.0,.020/aa);
  float sealant=noise(vec2(s*.075,floor((lateral+wander+2.4)/4.8)));
  seam*=.25+.75*smoothstep(.28,.65,sealant);
  // Local repairs appear in short patches with worn edges.
  float cell=floor(s/18.0);
  float crack_at=hash(vec2(cell,4.7))*UV2.y;
  float jagged=(noise(vec2(s*1.3,cell))-.5)*.65;
  float crack=(1.0-smoothstep(.017,.017+aa,abs(lateral-crack_at-jagged)))*min(1.0,.017/aa);
  crack*=smoothstep(0.0,1.0,mod(s,18.0))*(1.0-smoothstep(15.0,18.0,mod(s,18.0)));
  crack*=smoothstep(.26,.65,noise(vec2(s*.22,cell)));
  float cross_distance=abs(mod(s+noise(vec2(lateral*.6,cell))*1.1+12.5,25.0)-12.5);
  float cross_crack=(1.0-smoothstep(.012,.012+max(fwidth(s),.01),cross_distance))*.32;
  cross_crack*=smoothstep(.45,.75,noise(vec2(lateral*.35,cell)));
  asphalt*=1.0-max(seam*.16,max(crack*.21,cross_crack*.30));
  float groove=1.0-smoothstep(1.0,3.8,abs(lateral-UV2.y*.43)+(weather-.5)*.5);
  rubber=groove*(.12+.88*smoothstep(.12,.8,UV2.x));
  rubber*=.72+.28*noise(vec2(s*.06,lateral*8.0));
 }
 ALBEDO=asphalt*(1.0-.48*rubber);
 ROUGHNESS=.96-.10*rubber;
 SPECULAR=.12;
}
