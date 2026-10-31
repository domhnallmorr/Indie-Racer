shader_type spatial;
// One material on the original terrain: no floating decal planes or Z fighting.
uniform sampler2D layout_mask : filter_nearest, repeat_disable;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
vec3 surface_color(float id, vec2 p, float detail) {
	vec3 color=vec3(.235,.245,.25);
	if(id>0.5 && id<1.5) color=vec3(.36,.31,.23); // Compacted dusty RV plots.
	if(id>1.5 && id<2.5) color=vec3(.39,.385,.35); // Worn concrete paddock.
	if(id>2.5 && id<3.5) color=mix(vec3(.18,.23,.085),vec3(.33,.30,.15),noise(p*.09));
	if(id>3.5 && id<4.5) color=vec3(.19,.195,.19);
	if(id>4.5 && id<5.5) color=vec3(.12,.135,.14);
	if(id>5.5) color=vec3(.52,.50,.40);
	float mottling=(noise(p*.11)-.5)*.025;
	float grain=(hash(floor(p*25.0))-.5)*.035*detail;
	return color+vec3(mottling+grain);
}
void fragment() {
	vec2 uv=(UV+vec2(320,180))/vec2(640,360);
	float detail=1.0-smoothstep(.015,.15,length(fwidth(UV)));
	// Four taps soften mask edges without mixing material IDs into new types.
	vec2 dx=dFdx(uv)*.25,dy=dFdy(uv)*.25;
	vec3 col=vec3(0.0);
	col+=surface_color(round(texture(layout_mask,uv-dx-dy).r*255.0),UV,detail);
	col+=surface_color(round(texture(layout_mask,uv+dx-dy).r*255.0),UV,detail);
	col+=surface_color(round(texture(layout_mask,uv-dx+dy).r*255.0),UV,detail);
	col+=surface_color(round(texture(layout_mask,uv+dx+dy).r*255.0),UV,detail);
	ALBEDO=col*.25;
	ROUGHNESS=.97;
	SPECULAR=.12;
}
