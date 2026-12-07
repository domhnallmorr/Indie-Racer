shader_type spatial;
render_mode cull_disabled;
uniform vec4 base_color : source_color = vec4(.40,.43,.25,1.0);
uniform vec4 secondary_color : source_color = vec4(.52,.46,.31,1.0);
uniform int surface_kind = 0;
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 ground_position;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { ground_position=VERTEX.xz; }

vec3 grass_color(vec2 p) {
 // Two scales and directions keep the fine blade texture from repeating visibly.
 vec2 rotated=vec2(dot(p,vec2(.8,.6)),dot(p,vec2(-.6,.8)));
 float patch=noise(p*.035)*.65+noise(p*.17)*.35;
 float blade=texture(turf_detail,p/2.0).g;
 float alternate=texture(turf_detail,rotated/3.1+vec2(.31,.67)).g;
 // Use the texture as detail only. Homestead's material colors define the turf palette.
 float detail=mix(blade,alternate,smoothstep(.22,.78,patch));
 float dry=smoothstep(.29,.76,patch);
 float infield=(1.0-smoothstep(130.0,195.0,abs(p.y)))*(1.0-smoothstep(290.0,390.0,abs(p.x)));
 float mowing=sin((p.x+p.y*.12)*.34);
 // Center the blade detail on the texture's average green-channel value.
 return mix(base_color.rgb,secondary_color.rgb,dry)*(.69+(detail-.414)*.56+mowing*.025*infield);
}

void fragment() {
 vec2 p=ground_position;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float grain=mix(noise(p*32.0),.5,smoothstep(.02,.25,footprint));
 float patches=noise(p*.022)*.7+noise(p*.11)*.3;
 vec3 color=base_color.rgb;
 if(surface_kind==1) {
  color=grass_color(p);
 } else if(surface_kind==0) {
  color=mix(color,secondary_color.rgb,smoothstep(.2,.8,patches)*.85);
  color*=.66+noise(p*.7)*.05+(grain-.5)*.10;
  color*=1.0+.025*sin(p.x*.45);
 } else {
  color*=.70+patches*.06+(grain-.5)*.07;
  if(surface_kind==2) {
   vec2 grid=abs(mod(p+4.0,8.0)-4.0);
   float seams=1.0-smoothstep(.02,.02+max(footprint,.01),min(grid.x,grid.y));
   color*=1.0-seams*.06;
  }
 }
 ALBEDO=color;
 ROUGHNESS=.98;
 SPECULAR=.08;
}
