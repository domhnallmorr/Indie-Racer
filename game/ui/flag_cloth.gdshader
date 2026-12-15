shader_type canvas_item;
render_mode unshaded;

uniform float elapsed;
uniform vec4 cloth_colour : source_color;
uniform bool chequered;
varying float phase;

void vertex() {
	// Pin the hoist to the angled pole. The free edge carries the full wave.
	float u = UV.x;
	float v = UV.y;
	phase = 7.7 * u - 6.7 * elapsed + 0.52 * v + 0.32 * sin(3.0 * elapsed - 3.0 * u + v);
	float flutter = 4.0 * sin(phase) + 1.15 * sin(1.95 * phase - 0.7 * v) + sin(3.2 * elapsed - 3.0 * u);
	VERTEX = vec2(65.0, 38.0) * (UV - 0.5);
	VERTEX.x += 3.0 - 6.0 * v + 1.7 * u * cos(phase);
	VERTEX.y += u * (flutter + u);
}

void fragment() {
	vec3 base = cloth_colour.rgb;
	if (chequered) {
		vec2 cell = UV * vec2(8.0, 5.0);
		// Smooth only the moving boundaries of the eight-by-five pattern.
		vec2 wave = sin(cell * 3.14159265);
		vec2 half_pixel = 1.57 * fwidth(cell);
		vec2 parity = smoothstep(-half_pixel, half_pixel, wave);
		float dark = abs(parity.x - parity.y);
		base = mix(base, vec3(0.13, 0.15, 0.19), dark);
	}
	float shade = 0.945 + (0.08 + 0.07 * UV.x) * sin(phase - 0.65) - 0.07 * cos(2.0 * phase - 0.6) - 0.045 * UV.y;
	float shine = 0.09 * pow(max(0.0, cos(phase - 2.0)), 4.0);
	vec3 fabric = mix(base * shade, vec3(1.0), shine);
	vec2 edge = vec2(1.0 - UV.x, min(UV.y, 1.0 - UV.y)) / fwidth(UV);
	float hem = 1.0 - smoothstep(0.0, 1.0, min(edge.x, edge.y));
	COLOR.rgb *= mix(fabric, vec3(0.97, 0.98, 1.0), 0.34 * hem);
	COLOR.a *= 1.0 - hem;
}
