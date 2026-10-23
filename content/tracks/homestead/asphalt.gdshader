shader_type spatial;
// UV is distance around the imported road / metres from its inner edge.
// UV2 carries measured plan curvature (0 straight, 1 turn) and road width.
uniform bool racing_surface = true;
uniform vec3 pavement_color = vec3(0.35, 0.35, 0.335);
varying vec2 position_xz;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { position_xz = VERTEX.xz; }
void fragment() {
 vec2 p=position_xz;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float grain=mix(noise(p*90.0),.5,smoothstep(.006,.07,footprint));
 float patches=.6*noise(p*.18)+.4*noise(p*1.4);
 vec3 asphalt=pavement_color+vec3((grain-.5)*.13+(patches-.5)*.055);
 float rubber=0.0;
 if (racing_surface) {
  float s=UV.x, lateral=UV.y, turn=smoothstep(.08,.8,UV2.x);
  float aa=max(fwidth(lateral),.012);
  float seam=1.0-smoothstep(.018,.018+aa,abs(mod(lateral+2.65,5.3)-2.65));
  asphalt*=1.0-.22*seam;
  float feather=(noise(vec2(s*.065,lateral*.8))-.5)*.7;
  float high_line=1.0-smoothstep(1.4,4.2,abs(lateral-UV2.y*.73)+feather);
  float low_line=1.0-smoothstep(.8,3.5,abs(lateral-UV2.y*.32)+feather);
  float streak=mix(noise(vec2(s*.045,lateral*12.0)),.5,smoothstep(.03,.35,footprint));
  rubber=max(high_line*.86,low_line*.67)*(.10+.90*turn)*(.75+.25*streak);
  rubber*=smoothstep(.25,1.2,lateral)*(1.0-smoothstep(UV2.y-1.0,UV2.y-.15,lateral));
  // Small irregular deposits outside the polished grooves, strongest in turns.
  float marbles=step(.81,noise(vec2(s*6.0,lateral*19.0)))*smoothstep(UV2.y-3.0,UV2.y-.6,lateral);
  asphalt*=1.0-.17*turn*marbles*(1.0-smoothstep(.04,.25,footprint));
 }
 ALBEDO=asphalt*(1.0-.43*rubber);
 ROUGHNESS=.95-.13*rubber;
 SPECULAR=.16;
}
