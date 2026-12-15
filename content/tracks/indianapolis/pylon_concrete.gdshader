shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
void vertex() { local = VERTEX; }
float grain(vec2 p) {
	vec3 a = fract(p.xyx * .1031);
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}
void fragment() {
	vec2 p = vec2(local.z + local.x*.38,local.y);
	float stain = grain(floor(p*vec2(13.0,.38)));
	float damp = 1.0-smoothstep(.48,2.4,p.y+.36*stain);
	float tone = .96 - .23*damp - .085*stain + .055*grain(floor(p*75.0));
	ALBEDO = vec3(.55,.53,.465)*tone;
	ROUGHNESS = .91;
}
