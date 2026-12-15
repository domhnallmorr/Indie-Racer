shader_type spatial;
render_mode unshaded;
uniform sampler2D replay : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	// All displays share one 8 x 8 sheet. Keep the mip footprint in its own tile.
	float frame = mod(floor(TIME * 16.0), 64.0);
	vec2 cell = vec2(mod(frame, 8.0), floor(frame / 8.0));
	vec2 tile = vec2(textureSize(replay, 0)) / 8.0;
	vec2 footprint = fwidth(UV) * tile;
	float lod = clamp(log2(max(1.0, max(footprint.x, footprint.y))), 0.0, 4.0);
	vec2 margin = exp2(ceil(lod)) * 0.51 / tile;
	vec2 uv = (cell + clamp(UV, margin, 1.0 - margin)) / 8.0;
	vec3 picture = textureLod(replay, uv, lod).rgb;
	float rows = cos(UV.y * tile.y * 6.2831853);
	ALBEDO = picture * (1.0 - 0.12 * rows * (1.0 - smoothstep(0.1, 0.55, footprint.y)));
}
