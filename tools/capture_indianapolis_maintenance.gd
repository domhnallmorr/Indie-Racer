extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await process_frame
	var building = track.get_node("BackstretchMaintenance")
	if building.get_child_count() < 10:
		push_error("Maintenance building failed to build")
		quit(1)
		return
	print("MAINTENANCE BUILDING distance=",building.reference_distance," front_setback=",building.FRONT_SETBACK," meshes=",building.get_child_count())
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9babbb")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .65
	root.add_child(env)
	var camera := Camera3D.new()
	camera.near = .5
	camera.far = 3000
	root.add_child(camera)
	for view in [["front",Vector3(-56,13,-28),Vector3(5,2,0)],
		["track",Vector3(-42,2.0,-17),Vector3(2,3,0)],
		["approach",Vector3(-39,2,-100),Vector3(3,3,-5)]]:
		camera.position = building.to_global(view[1])
		camera.look_at(building.to_global(view[2]))
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_maintenance_"+view[0]+".png")
	quit()
