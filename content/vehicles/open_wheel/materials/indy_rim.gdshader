shader_type spatial;

// Both axle meshes encode reflectance and roughness in their UVs. The
// existing RimAssembly nodes put the spin axis along local Y.
varying vec3 radial;

void vertex() {
	radial = mat3(MODEL_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z);
}

void fragment() {
	float shine = 1.0 - smoothstep(0.20, 0.53, UV.y);
	vec3 metal = mix(vec3(0.85, 0.89, 0.98), vec3(1.0, 0.99, 0.96), smoothstep(0.14, 0.65, UV.x));
	vec3 base = metal * UV.x;
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(base) : base;
	METALLIC = 0.12 + 0.75 * shine;
	ROUGHNESS = UV.y;

	// The showroom and several ovals use flat ambient light. Add a soft
	// sky/ground reflection to the turned faces, locked to the horizon.
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float sky = smoothstep(-0.15, 0.19, ray.y);
	vec3 reflection = mix(vec3(0.18, 0.17, 0.16), vec3(0.48, 0.53, 0.60), sky);
	reflection += vec3(0.45) * (1.0 - smoothstep(0.0, 0.15, abs(ray.y - 0.26)));
	// Circular brushing stretches highlights radially on the polished flange.
	// Work in world space so the bright sectors stay still as the rim spins.
	float radius = length(radial);
	float flange = smoothstep(0.155, 0.171, radius);
	float alignment = abs(dot(radial, normalize(ray + vec3(0.0, 1.7, 0.0)))) / max(radius, 0.001);
	reflection += flange * (0.32 * smoothstep(0.67, 0.9, alignment) - 0.045);
	// Fade the circular machining marks as they fall below a pixel.
	float detail = 1.0 - smoothstep(0.0004, 0.0015, fwidth(radius));
	float turning = 1.0 + detail * 0.072 * sin(radius * 2750.0);
	EMISSION = reflection * shine * ALBEDO * turning;
}
