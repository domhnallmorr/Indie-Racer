shader_type spatial;
#include "res://shared/materials/weather/cloud_field.gdshaderinc"

// Each pane carries its own horizontal and vertical coordinates and tint.
// Keep the glass opaque so the concrete core never shows through it.
void fragment() {
	float incidence = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grazing = pow(1.0 - incidence, 3.0);
	vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
	float sky = smoothstep(-0.06, 0.24, ray.y);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Reflect the same low cloud layer as the sky, without a second viewport.
	vec2 hit = world.xz + ray.xz * (LOW_HEIGHT-world.y) / max(ray.y,.04);
	float cloud = smoothstep(cloud_edges.x-.04,cloud_edges.y+.04,cloud_body(hit,false));
	cloud *= smoothstep(.045,.15,ray.y);
	float eave = 1.0 - 0.37 * smoothstep(0.74, 1.0, UV.y);
	float edge = smoothstep(0.0, 0.04, min(UV.x,1.0-UV.x));
	vec3 glass = mix(vec3(.06,.21,.205),vec3(.18,.40,.48),sky);
	glass += cloud * vec3(.24,.22,.17);
	ALBEDO = glass * UV2.x * eave * mix(.65,1.0,edge);
	METALLIC = .44;
	ROUGHNESS = .15 + .045 * UV2.y;
	SPECULAR = .78;
	// A little diffuse sky light remains visible on the shaded returns.
	EMISSION = glass * (.46 + .25*grazing) * UV2.x * eave;
}
