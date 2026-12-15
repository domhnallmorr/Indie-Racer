shader_type spatial;
render_mode cull_disabled;
#include "res://shared/materials/track/wall_wear.gdshaderinc"
// UV follows the wall length and wraps across its faces in metres; vertex alpha encodes height from -0.5 to 1.5 m.
uniform sampler2D concrete_color : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_roughness : repeat_enable, filter_linear_mipmap_anisotropic;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	vec2 wall = vec2(UV.x, COLOR.a*2.-.5);
	// One two-metre scan per half panel. Offset the next panel at its physical joint.
	float panel = hash(vec2(floor(UV.x / 4.0), 1.0));
	vec2 scan_uv = UV * 0.5 + vec2(panel, 0.31 * panel);
	vec2 dx = dFdx(UV) * 0.5;
	vec2 dy = dFdy(UV) * 0.5;
	float grain = dot(textureGrad(concrete_color, scan_uv, dx, dy).rgb, vec3(0.30, 0.59, 0.11));
	float weather = noise(wall * vec2(1.7, 3.0));
	vec3 paint = vec3(0.38, 0.63, 0.76) * (0.69 + 0.96 * grain);
	float joint=1.0-smoothstep(0.008,0.026,min(mod(UV.x,4.0),4.0-mod(UV.x,4.0)));
	float grime=(1.0-smoothstep(0.05,0.5,wall.y))*(0.13+0.12*weather);
	vec3 worn_paint = paint * mix(0.84, 0.92, panel);
	float dust = (1.0 - smoothstep(0.03, 0.36, wall.y)) * (0.10 + 0.08 * weather);
	worn_paint = mix(worn_paint, vec3(0.43, 0.38, 0.31), dust);
	float rub = wall_rubber(wall,UV2,grain);
	ALBEDO = worn_paint * (1.-grime-joint*.15) * (1.-.94*rub);
	// Worn edges expose small irregular flecks of the underlying cement.
	float edge = max(joint, smoothstep(1.13, 1.20, wall.y));
	float chips = edge * smoothstep(0.40, 0.55, grain) * (0.3 + 0.7 * panel);
	ALBEDO = mix(ALBEDO, vec3(0.45, 0.43, 0.39), chips * 0.66);
	NORMAL_MAP = textureGrad(concrete_normal, scan_uv, dx, dy).rgb;
	NORMAL_MAP_DEPTH = 0.52;
	ROUGHNESS = clamp(textureGrad(concrete_roughness, scan_uv, dx, dy).r + 0.12, 0.65, 1.0);
}
