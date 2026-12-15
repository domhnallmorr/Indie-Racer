float wear_hash(vec2 p) {
 vec3 cell=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 cell+=dot(cell,cell.yzx+33.33);
 return fract((cell.x+cell.y)*cell.z);
}
float wear_noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(wear_hash(i),wear_hash(i+vec2(1,0)),f.x),mix(wear_hash(i+vec2(0,1)),wear_hash(i+vec2(1,1)),f.x),f.y);
}

vec2 road_rotate(vec2 p) { return vec2(dot(p,vec2(.8,.6)),dot(p,vec2(-.6,.8))); }

// Filter both scales with the same world-space footprint, including on banking.
float road_stone(sampler2D stone, vec2 p) {
 return mix(texture(stone,p/3.0).g,texture(stone,road_rotate(p)/5.3).g,.34);
}

// Soften the high-contrast colour scan on service roads. Its linear
// albedo is much darker than the raw height channel used by road_stone.
vec3 service_asphalt(vec3 scan) {
 return mix(vec3(.108,.109,.104),scan,.32);
}

// Positive offset is toward the outer wall. Suppress subpixel flecks at speed.
float loose_rubber(vec2 p, float offset, float turn) {
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float outside=smoothstep(2.6,4.6,offset)*(1.0-smoothstep(6.0,9.0,offset));
 float debris=smoothstep(.68,.85,wear_noise(road_rotate(p)*23.0))*(1.0-smoothstep(.015,.09,footprint));
 return .68*debris*outside*turn;
}

float racing_groove(vec2 uv, float offset, float turn, float weather) {
 float distance_to_line=abs(offset)+(weather-.5)*.6;
 float groove=1.0-smoothstep(.65,3.6,distance_to_line);
 float tyres=1.0-smoothstep(.08,.72,abs(distance_to_line-.83));
 float streaks=(wear_noise(uv*vec2(.085,6.0))-.5)*(1.0-smoothstep(.04,.18,fwidth(uv.y)));
 return (groove*.83+tyres*.17)*(.32+.68*turn)*(1.0+.34*streaks);
}
