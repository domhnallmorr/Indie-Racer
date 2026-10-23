shader_type spatial;
render_mode cull_disabled;
// Sun-faded turquoise painted concrete, with a cleaner upper cap.
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
void fragment() {
 float height=UV.y;
 float footprint=max(length(dFdx(UV)),length(dFdy(UV)));
 float grain=mix(hash(floor(UV*180.0)),.5,smoothstep(.01,.08,footprint));
 float joint=1.0-smoothstep(.014,.014+max(fwidth(UV.x),.01),abs(mod(UV.x+3.0,6.0)-3.0));
 float dirt=(1.0-smoothstep(.05,.5,height))*.19;
 float streak=sin(UV.x*9.7)*sin(UV.x*1.3)*.012;
 vec3 turquoise=mix(vec3(.33,.50,.50),vec3(.42,.59,.58),smoothstep(.8,1.18,height));
 ALBEDO=turquoise*(1.0-dirt-joint*.13+streak+(grain-.5)*.055);
 ROUGHNESS=.93;
 SPECULAR=.12;
}
