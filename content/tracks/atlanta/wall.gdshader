shader_type spatial;
render_mode cull_disabled;
void fragment() {
 float aa=max(fwidth(UV.x),.01);
 float joints=1.0-smoothstep(.014,.014+aa,abs(mod(UV.x+3.0,6.0)-3.0));
 float dirt=(1.0-smoothstep(.05,.55,UV.y))*.13;
 float rub=(.5+.5*sin(UV.x*.8)*sin(UV.x*.21))*(1.0-smoothstep(.12,.24,abs(UV.y-.45)))*.10;
 ALBEDO=vec3(.66,.65,.61)*(1.0-dirt-joints*.16-rub);
 ROUGHNESS=.95;
 SPECULAR=.12;
}
