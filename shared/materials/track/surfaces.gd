@tool
extends RefCounted
const GRASS = preload("res://content/tracks/kansas/textures/grass.png")

static func turf(base: Color, dry: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	material.set_shader_parameter("surface_kind", 1)
	material.set_shader_parameter("turf_detail", GRASS)
	material.set_shader_parameter("base_color", base)
	material.set_shader_parameter("secondary_color", dry)
	return material
