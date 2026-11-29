extends RefCounted
## Apply full-colour artwork to one car without modifying shared roster materials.
static func apply(visual: Node3D, texture: Texture2D, team_colour := Color.WHITE) -> int:
	var count := 0
	# Share paint between panels on this car so they can draw in one batch.
	var paints: Dictionary[Material, StandardMaterial3D] = {}
	for node in visual.find_children("*","MeshInstance3D",true,false):
		for surface in range(node.mesh.get_surface_count()):
			var original: Material = node.get_active_material(surface)
			if not original is StandardMaterial3D or not original.resource_name.begins_with("Livery_"):
				continue
			if texture == null and original.resource_name != "Livery_RacingRed":
				continue
			if not paints.has(original):
				var paint: StandardMaterial3D = original.duplicate()
				if texture != null:
					paint.albedo_texture = texture
					paint.albedo_color = Color.WHITE
				else:
					paint.albedo_color = team_colour
				paints[original] = paint
			node.set_surface_override_material(surface,paints[original])
			count += 1
	return count
