extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await process_frame
	var line = track.get_node("BackstraightPowerLine")
	if line.get_child_count() != 4:
		push_error("Power line failed to build")
		quit(1)
		return
	print("POWER LINE poles=",line.pole_positions.size()," reference span=",line.START_M,"..",line.END_M," setback=",line.SETBACK)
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
	camera.far = 5000
	root.add_child(camera)
	var middle: Vector3 = line.pole_positions[17]
	for view in [["detail",middle+Vector3(40,9,35),middle+Vector3(-35,14,0)],
		["track",middle+Vector3(180,2,75),middle+Vector3(-90,10,0)],
		["overview",middle+Vector3(360,130,350),middle]]:
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_power_"+view[0]+".png")
	quit()
