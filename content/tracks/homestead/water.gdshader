shader_type spatial;
render_mode cull_disabled;
void fragment() {
 float footprint=max(length(dFdx(UV)),length(dFdy(UV)));
 float ripple=sin(UV.x*.8+UV.y*.4+TIME*.7)*sin(UV.y*.9-UV.x*.3+TIME*.4);
 ripple*=1.0-smoothstep(.1,1.2,footprint);
 ALBEDO=vec3(.045,.115,.12)+vec3(ripple*.009);
 ROUGHNESS=.45;
 SPECULAR=.35;
}
