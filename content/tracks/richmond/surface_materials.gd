@tool
extends RefCounted
## Reuse the project's original tileable albedos; Richmond owns its surface look.
const ASPHALT = preload("res://content/tracks/kansas/textures/asphalt.png")
const GRASS = preload("res://content/tracks/kansas/textures/grass.png")
const CONCRETE = preload("res://content/tracks/kansas/textures/concrete.png")

static func paving(racing := false, brightness := 1.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/richmond/pavement.gdshader")
	material.set_shader_parameter("asphalt_texture",ASPHALT)
	material.set_shader_parameter("racing_surface",racing)
	material.set_shader_parameter("brightness",brightness)
	return material

static func grounds(use_layout := true) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/richmond/grounds.gdshader")
	material.set_shader_parameter("grass_texture",GRASS)
	material.set_shader_parameter("asphalt_texture",ASPHALT)
	material.set_shader_parameter("concrete_texture",CONCRETE)
	material.set_shader_parameter("infield_layout",preload("res://content/tracks/richmond/infield_layout.svg"))
	material.set_shader_parameter("use_infield_layout",use_layout)
	return material
