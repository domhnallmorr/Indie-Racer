shader_type spatial;
render_mode cull_disabled;
uniform vec4 base_color : source_color = vec4(.40,.43,.25,1.0);
uniform vec4 secondary_color : source_color = vec4(.52,.46,.31,1.0);
uniform int surface_kind = 0;
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 ground_position;
#include "res://content/tracks/homestead/turf_color.gdshaderinc"

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
 ground_position = VERTEX.xz;
 if (surface_kind == 1) {
  ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
 }
}

void fragment() {
 vec2 p=ground_position;
 vec2 dx = dFdx(p);
 vec2 dy = dFdy(p);
 float footprint = max(length(dx), length(dy));
 vec3 color=base_color.rgb;
 if (surface_kind == 1) {
  // Blend two scales and directions to hide repeats in the grass image.
  vec2 fine_uv = p / 1.55;
  float fine = texture(turf_detail, fine_uv).g;
  float coarse = texture(turf_detail, turf_rotate(p) / 3.25 + vec2(0.31, 0.67)).g;
  float fiber = mix(fine, coarse, 0.42);
  color = turf_color(p, base_color.rgb, secondary_color.rgb, footprint);
  color *= 1.0 + (fiber - 0.414) * 1.16;
  // Disturb the lighting normal in world X/Z using the same filtered fibers.
  // Fade the relief as the texture footprint grows at a grazing angle.
  float relief = 1.0 - smoothstep(0.026, 0.15, footprint);
  if (relief > 0.0) {
   vec2 slope = vec2(
    textureGrad(turf_detail, fine_uv + vec2(0.0084, 0.0), dx / 1.55, dy / 1.55).g,
    textureGrad(turf_detail, fine_uv + vec2(0.0, 0.0084), dx / 1.55, dy / 1.55).g
   ) - fine;
   NORMAL = normalize(NORMAL - mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, slope.y) * 1.15 * relief);
  }
 } else {
  float grain=mix(noise(p*32.0),.5,smoothstep(.02,.25,footprint));
  float patches=noise(p*.022)*.7+noise(p*.11)*.3;
  if(surface_kind==0) {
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
 }
 ALBEDO=color;
 ROUGHNESS=.98;
 SPECULAR=.08;
}
