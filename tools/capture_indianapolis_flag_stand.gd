extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	var stand = track.get_node("FlagStand")
	print("FLAG STAND: ",stand.get_child_count()," material batches; deck height=",stand.DECK_HEIGHT," position=",stand.position)
	if stand.get_child_count() != 6:
		quit(1)
		return
	if DisplayServer.get_name() == "headless":
		quit()
		return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	root.add_child(sun)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("9babbb")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .65
	root.add_child(environment)
	var camera := Camera3D.new()
	camera.near = .2
	camera.far = 5000
	root.add_child(camera)
	for view in [["detail",Vector3(-11,5,-12),Vector3(0,6,-1.4),52.0],
		["approach",Vector3(-38,1.7,-6),Vector3(0,5,-1.4),65.0],
		["alignment",Vector3(-15,16,-40),Vector3(0,3,-9),60.0]]:
		camera.position = stand.to_global(view[1])
		camera.look_at(stand.to_global(view[2]))
		camera.fov = view[3]
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_flag_stand_"+view[0]+".png")
	track.free()
	quit()
