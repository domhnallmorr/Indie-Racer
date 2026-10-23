shader_type sky;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void sky() {
 float h=max(EYEDIR.y,0.0);
 vec3 sky=mix(vec3(.65,.77,.82),vec3(.23,.48,.70),pow(h,.45));
 vec2 p=EYEDIR.xz/max(h+.16,.1)*2.5;
 float clouds=noise(p)*.55+noise(p*2.1)*.28+noise(p*4.5)*.17;
 float mask=smoothstep(.57,.76,clouds)*smoothstep(.015,.15,h);
 sky=mix(sky,vec3(.91,.92,.88),mask*.85);
 COLOR=sky;
}
