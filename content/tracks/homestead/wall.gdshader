shader_type spatial;
render_mode cull_disabled;
// UV2.x selects bare pit concrete. UV2.y marks the outer wall's track-facing side.
// Low rubber transfers around Turn 2 and Turn 4 exits in lap-distance / height metres.
const vec4 SCUFFS[6] = vec4[6](
 vec4(946.0,.36,5.5,.10),
 vec4(958.5,.48,7.0,.12),
 vec4(970.0,.29,3.9,.075),
 vec4(2162.0,.43,6.3,.09),
 vec4(2174.5,.34,7.4,.12),
 vec4(2185.0,.49,4.5,.085)
);
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 cell=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(cell),hash(cell+vec2(1,0)),f.x),mix(hash(cell+vec2(0,1)),hash(cell+vec2(1,1)),f.x),f.y);
}
float scuff_mask(vec2 uv, vec4 scuff) {
 vec2 offset=(uv-scuff.xy)/scuff.zw;
 offset.y+=offset.x*.28;
 return 1.0-smoothstep(.25,1.02,length(offset));
}
void fragment() {
 float height=UV.y;
 float footprint=max(length(dFdx(UV)),length(dFdy(UV)));
 float grain=mix(hash(floor(UV*180.0)),.5,smoothstep(.01,.08,footprint));
 float joint=1.0-smoothstep(.014,.014+max(fwidth(UV.x),.01),abs(mod(UV.x+3.0,6.0)-3.0));
 float dirt=(1.0-smoothstep(.05,.5,height))*.19;
 float streak=sin(UV.x*9.7)*sin(UV.x*1.3)*.012;
 vec3 turquoise=mix(vec3(.33,.50,.50),vec3(.42,.59,.58),smoothstep(.8,1.18,height));
 vec3 paint=turquoise*(1.0-dirt-joint*.13+streak+(grain-.5)*.055);
 if (UV2.y>.5 && ((UV.x>939.0 && UV.x<975.0) || (UV.x>2155.0 && UV.x<2190.0))) {
  float scuff=0.0;
  for (int i=0; i<6; i++) scuff=max(scuff,scuff_mask(UV,SCUFFS[i]));
  float streaks=mix(noise(UV*vec2(.85,26.0)),.5,smoothstep(.025,.16,footprint));
  paint=mix(paint,paint*vec3(.64,.60,.56),scuff*(.20+.23*streaks));
 }
 float mottling=noise(UV*vec2(2.8,8.0));
 float runoff=noise(vec2(UV.x*14.0,0.0))*(1.0-smoothstep(.06,.55,height));
 vec3 concrete=mix(vec3(.37,.36,.32),vec3(.60,.59,.54),mottling);
 concrete*=1.0-joint*.22-runoff*.24+(grain-.5)*.14;
 ALBEDO=mix(paint,concrete,step(.5,UV2.x));
 ROUGHNESS=.93;
 SPECULAR=.12;
}
