extends SceneTree

const Crowd = preload("res://shared/materials/grandstand_crowd.gd")

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var material := Crowd.create()
	var fans := material.get_shader_parameter("fans") as Texture2D
	assert(fans.get_size() == Vector2(1024,1728))
	assert(fans.get_image().has_mipmaps())
	var track := Node3D.new()
	root.add_child(track)
	var quad := QuadMesh.new()
	quad.material = material
	for i in range(2):
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = MultiMesh.new()
		batch.multimesh.mesh = quad
		track.add_child(batch)
	Crowd.cheer(track,false)
	var reaction := material.get_meta("reaction") as Tween
	reaction.custom_step(2.0)
	assert(is_equal_approx(material.get_shader_parameter("cheering"),.34))
	reaction.custom_step(11.0)
	assert(is_zero_approx(material.get_shader_parameter("cheering")))
	Crowd.cheer(track,true)
	reaction = material.get_meta("reaction")
	reaction.custom_step(2.0)
	assert(is_equal_approx(material.get_shader_parameter("cheering"),.56))
	track.free()
	var wedge := preload("res://content/tracks/mile_oval/grandstands/grandstands.gd").new()
	assert(wedge._stand_mesh().get_surface_count() == 2)
	wedge.free()
	print("CROWD PASS: mipmapped atlas, green and finish reactions, bank and support surfaces")
	quit()
