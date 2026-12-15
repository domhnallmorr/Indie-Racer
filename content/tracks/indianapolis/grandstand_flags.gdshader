shader_type spatial;
render_mode cull_disabled;

uniform vec2 wind_direction = vec2(0.707107, 0.707107);
uniform float wind_strength = 0.22;
uniform vec4 gold : source_color = vec4(1.0, 0.8, 0.16, 1.0);
uniform vec4 fabric_white : source_color = vec4(0.94, 0.94, 0.92, 1.0);
uniform vec4 fabric_black : source_color = vec4(0.095, 0.10, 0.11, 1.0);
varying flat float flag_type;

void vertex() {
	flag_type = INSTANCE_CUSTOM.x;
	float u = UV.x;
	float time = TIME * mix(2.2, 4.5, wind_strength) + INSTANCE_CUSTOM.y * TAU;
	float wave = sin(8.5 * u - time);
	float ripple = sin(17.0 * u - time * 1.3);
	float amplitude = mix(0.09, 0.22, wind_strength);
	float billow = amplitude * u * (wave + 0.28 * ripple);
	vec3 along = vec3(wind_direction.x, 0.0, wind_direction.y);
	vec3 across = vec3(-wind_direction.y, 0.0, wind_direction.x);
	VERTEX = along * VERTEX.x + across * billow
		+ vec3(0.0, VERTEX.y - u * u * mix(0.20, 0.07, wind_strength)
			+ 0.06 * u * sin(7.0 * u - time), 0.0);
	float slope = amplitude * (wave + 0.28 * ripple
		+ u * (8.5 * cos(8.5 * u - time) + 4.76 * cos(17.0 * u - time * 1.3))) / 1.65;
	NORMAL = normalize(along * slope - across);
}

void fragment() {
	vec3 fabric = COLOR.rgb;
	if (flag_type > .83) {
		float stripe = mod(floor(UV.y*13.),2.);
		float fade = smoothstep(.3,1.,fwidth(UV.y)*13.);
		fabric = mix(vec3(.50,.014,.028),fabric,mix(stripe,.5,fade));
		vec2 canton = UV*vec2(2.5,13./7.);
		if (max(canton.x,canton.y) < 1.) {
			vec2 stars = canton*vec2(6.,9.);
			float odd = mod(floor(stars.y),2.);
			float dot_dist = length(vec2((fract(stars.x-.5*odd)-.5)*1.5,fract(stars.y)-.5));
			float star = 1.-smoothstep(.20,.33,dot_dist);
			if (odd > .5 && (stars.x < .5 || stars.x > 5.5)) star = 0.;
			fabric = mix(vec3(.015,.042,.16),fabric_white.rgb,mix(star,.12,fade));
		}
	} else if (abs(flag_type - 0.25) < 0.02) {
		float diagonal = abs(UV.y + UV.x - 1.0);
		fabric = mix(gold.rgb, fabric, smoothstep(0.07, 0.12, diagonal));
	} else if (abs(flag_type - 0.375) < 0.02) {
		vec2 cells = UV * vec2(8.0, 4.0);
		float checker = mod(floor(cells.x) + floor(cells.y), 2.0);
		float detail = 1.0 - smoothstep(0.35, 1.0, max(fwidth(cells.x), fwidth(cells.y)));
		fabric = mix(fabric_black.rgb, fabric_white.rgb, mix(0.5, checker, detail));
	}
	ALBEDO = fabric;
	ROUGHNESS = 0.9;
}
