shader_type spatial;
uniform bool racing_surface = false;
// UV is world metres; UV2 is lap station in metres and fraction across road.
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float detail = 1.0-smoothstep(0.003,0.02,length(fwidth(UV)));
	float aggregate = (noise(UV*55.0)-0.5)*0.065*detail;
	float patches = (noise(UV*0.23)-0.5)*0.026 + (noise(UV*2.4)-0.5)*0.014;
	vec3 asphalt = vec3(0.245,0.25,0.255)+aggregate+patches;
	float rubber = 0.0;
	if (racing_surface) {
		float s = UV2.x;
		float corner12 = smoothstep(155.0,235.0,s)*(1.0-smoothstep(480.0,610.0,s));
		float corner34 = smoothstep(965.0,1060.0,s)*(1.0-smoothstep(1395.0,1515.0,s));
		float corner = max(corner12,corner34);
		float line = mix(0.48,0.74,corner);
		float across = (UV2.y-line)*18.288;
		float offset_squared = (across/2.3)*(across/2.3);
		float band = exp(-offset_squared*offset_squared);
		float streaks = noise(vec2(UV2.y*260.0,s*0.045));
		rubber = corner*band*(0.40+0.18*streaks);
		asphalt = mix(asphalt,vec3(0.085,0.087,0.09),rubber);
		// Fine parallel rubber streaks and scattered marbles above the groove.
		float marbles = step(0.975,hash(floor(UV*15.0)))*detail*corner;
		asphalt *= 1.0-marbles*0.25*(1.0-smoothstep(0.15,0.5,UV2.y));
	}
	ALBEDO = asphalt;
	ROUGHNESS = 0.96-rubber*0.15;
}
