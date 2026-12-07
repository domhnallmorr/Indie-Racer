shader_type spatial;
render_mode cull_disabled;
uniform float floodlight_intensity = 0.0;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
 float aa=max(fwidth(UV.x),.01);
 float joints=1.0-smoothstep(.014,.014+aa,abs(mod(UV.x+3.0,6.0)-3.0));
 float dirt=(1.0-smoothstep(.05,.55,UV.y))*.13;
 float rub=(.5+.5*sin(UV.x*.8)*sin(UV.x*.21))*(1.0-smoothstep(.12,.24,abs(UV.y-.45)))*.10;
 float footprint=max(length(dFdx(UV)),length(dFdy(UV)));
 float grain=mix(noise(UV*85.0),.5,smoothstep(.01,.08,footprint));
 float mottling=noise(UV*vec2(2.5,5.0));
 // White paint over concrete, with subtle pores, panel joints and lower grime.
 ALBEDO=vec3(.91,.91,.88)*(1.0-dirt*.65-joints*.12-rub*.65);
 ALBEDO*=.97+.035*mottling+(grain-.5)*.035;
 EMISSION=ALBEDO*vec3(1.0,.95,.84)*COLOR.r*floodlight_intensity*.36;
 ROUGHNESS=.95;
 SPECULAR=.12;
}
