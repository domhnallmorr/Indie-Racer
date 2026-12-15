extends RefCounted
## Apply full-colour artwork to one car without modifying shared roster materials.
const PENSKE_68 := "res://content/vehicles/open_wheel/liveries/helio_castroneves_2001.png"
const PENSKE_NOSE_SHADER := preload("res://content/vehicles/open_wheel/liveries/penske_68_nose.gdshader")
const PENSKE_NOSE_BADGE := preload("res://content/vehicles/open_wheel/liveries/penske_68_nose_badge.png")

static func apply(visual: Node3D, texture: Texture2D, team_colour := Color.WHITE) -> int:
	var count := 0
	var projected: ShaderMaterial
	if texture != null and texture.resource_path == PENSKE_68 and visual.get("chassis") == "dallara":
		projected = ShaderMaterial.new()
		projected.resource_name = "Livery_RacingRed"
		projected.shader = PENSKE_NOSE_SHADER
		projected.set_shader_parameter("skin", texture)
		projected.set_shader_parameter("number", PENSKE_NOSE_BADGE)
	# Both paint slots use the same atlas. Only the rear plane has a satin finish.
	var paints: Dictionary[bool, StandardMaterial3D] = {}
	for node in visual.find_children("*","MeshInstance3D",true,false):
		for surface in range(node.mesh.get_surface_count()):
			var original: Material = node.get_active_material(surface)
			if original == null or not original.resource_name.begins_with("Livery_"):
				continue
			if texture == null and original.resource_name != "Livery_RacingRed":
				continue
			if projected and node.name in [&"Nose", &"RearGearboxCover"] and original.resource_name == projected.resource_name:
				node.set_surface_override_material(surface, projected)
				count += 1
				continue
			if not original is StandardMaterial3D:
				# The mesh supplies the regular paint if the projected livery is replaced.
				original = node.mesh.surface_get_material(surface)
			if not original is StandardMaterial3D:
				continue
			var satin := node.name == &"RearWing"
			if not paints.has(satin):
				var paint: StandardMaterial3D = original.duplicate()
				# Keep the pigment diffuse under a thin gloss coat, including decals.
				paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				paint.metallic = 0.0
				paint.roughness = .56 if satin else .33
				if satin:
					paint.metallic_specular = .19
				paint.clearcoat_enabled = true
				paint.clearcoat = .06 if satin else .38
				paint.clearcoat_roughness = .48 if satin else .24
				if texture != null:
					paint.albedo_texture = texture
					paint.albedo_color = Color.WHITE
				else:
					paint.albedo_color = team_colour
				paints[satin] = paint
			node.set_surface_override_material(surface,paints[satin])
			count += 1
	return count
