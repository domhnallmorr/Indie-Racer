// All distances are metres. Derivative filtering fades fine repairs at distance.
float surface_hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float surface_noise(vec2 p) {
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(surface_hash(i),surface_hash(i+vec2(1,0)),f.x),
		mix(surface_hash(i+vec2(0,1)),surface_hash(i+vec2(1,1)),f.x),f.y);
}
float surface_line(float distance_to_line, float width, float pixel_width) {
	float aa=max(pixel_width,0.001);
	return (1.0-smoothstep(width,width+aa,distance_to_line))*min(1.0,width/aa);
}
float concrete_joints(vec2 p) {
	vec2 grid=p/vec2(5.0,4.0);
	vec2 distance_to_joint=abs(fract(grid+0.5)-0.5)*vec2(5.0,4.0);
	vec2 footprint=fwidth(p);
	return max(surface_line(distance_to_joint.x,0.012,footprint.x),
		surface_line(distance_to_joint.y,0.012,footprint.y));
}
// Bump lighting from the mip-filtered albedo; no displacement of the road skin.
vec3 surface_bump(vec3 position, vec3 normal, float height, float strength) {
	vec3 px=dFdx(position),py=dFdy(position);
	vec3 rx=cross(py,normal),ry=cross(normal,px);
	float determinant=dot(px,rx);
	vec3 gradient=sign(determinant)*(dFdx(height)*rx+dFdy(height)*ry);
	return normalize(abs(determinant)*normal-strength*gradient+normal*0.00000001);
}
