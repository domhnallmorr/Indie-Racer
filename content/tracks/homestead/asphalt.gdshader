shader_type spatial;
// Racing and apron UVs are lap distance / metres across the strip.
// UV2 carries measured plan curvature (0 straight, 1 turn) and road width.
uniform bool racing_surface = true;
uniform bool apron_repairs = false;
uniform bool stall_paint = false;
uniform vec3 pavement_color = vec3(0.35, 0.35, 0.335);
// Patch centres and half extents, in metres along / across the apron.
const vec4 REPAIRS[5] = vec4[5](
 vec4(111.0,2.6,4.6,0.9),
 vec4(948.0,2.3,5.2,0.8),
 vec4(1180.0,3.4,3.1,0.65),
 vec4(1528.0,1.85,3.7,0.72),
 vec4(2176.0,2.8,5.8,0.92)
);
varying vec2 position_xz;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float repair_mask(vec2 uv, vec4 repair) {
 vec2 delta=uv-repair.xy;
 delta.x+=delta.y*.7;
 if (any(greaterThan(abs(delta),repair.zw+vec2(1.0,.35)))) return 0.0;
 vec2 edge=abs(delta)-repair.zw+vec2(.40,.15);
 float distance_to_edge=length(max(edge,vec2(0.0)))+min(max(edge.x,edge.y),0.0)-.15;
 distance_to_edge+=(noise(uv*vec2(1.2,4.0))-.5)*.19;
 return 1.0-smoothstep(-.12,.10,distance_to_edge);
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
  float pixel=max(fwidth(lateral),.025);
  float seam_distance=abs(mod(lateral+2.65,5.3)-2.65);
  float seam=clamp(.5+(.018-seam_distance)/pixel,0.0,1.0)-
    clamp(.5+(-.018-seam_distance)/pixel,0.0,1.0);
  asphalt*=1.0-.12*seam;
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
 if (apron_repairs) {
  float repair=0.0;
  for (int i=0; i<5; i++) repair=max(repair,repair_mask(UV,REPAIRS[i]));
  asphalt-=vec3(.030,.032,.035)*repair*(.82+.36*patches);
 }
 if (stall_paint) {
  // Thin, uneven pigment over the same asphalt as the stalls below.
  float wear=noise(p*1.7)*.58+noise(p*7.0)*.42;
  float coverage=mix(.42,.72,smoothstep(.18,.82,wear))+(grain-.5)*.09;
  asphalt=mix(asphalt,vec3(.84,.79,.68),coverage);
 }
 ALBEDO=asphalt*(1.0-.43*rubber);
 ROUGHNESS=.95-.13*rubber;
 SPECULAR=.16;
}
