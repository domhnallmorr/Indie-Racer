shader_type spatial;
render_mode cull_disabled;
uniform sampler2D flag_texture : source_color, filter_linear_mipmap_anisotropic;
uniform float phase = 0.0;
void vertex() {
 float wave = UV.x*8.0-TIME*2.4+phase;
 VERTEX.z += UV.x*(sin(wave)*.65+sin(UV.x*17.0-TIME*3.7+UV.y*2.0+phase)*.16);
 VERTEX.y -= UV.x*UV.x*.32;
 NORMAL = normalize(vec3(-UV.x*cos(wave)*.45,0.0,1.0));
}
void fragment() {
 vec3 cloth = texture(flag_texture,UV).rgb;
 ALBEDO = cloth;
 EMISSION = cloth*.08;
 ROUGHNESS = .95;
 SPECULAR = .12;
}
