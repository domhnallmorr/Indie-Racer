extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	var lift = track.get_node("BroadcastLift")
	if lift.get_child_count() != 9:
		push_error("Broadcast lift did not build its nine material batches")
		quit(1)
		return
	assert(lift.find_children("*","CollisionObject3D",true,false).is_empty())
	# South Vista ends at 890 m; Turn 1 ends near 701 m. Its rear stairs extend
	# to 42.02 m from the road, clear of the carrier's nearest pad at 48.375 m.
	assert(lift.REFERENCE_M > 705 and lift.REFERENCE_M < 797.5)
	assert(lift.SETBACK_M-3.625 > 42.02)
	assert(lift.PLATFORM_HEIGHT_M > lift.track_edge.y+1.8+31*.46+1.1)
	print("BROADCAST LIFT PASS: reference_m=",lift.REFERENCE_M," setback_m=",lift.SETBACK_M," platform_height_m=",lift.PLATFORM_HEIGHT_M," batches=",lift.get_child_count())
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
	for view in [["overview",Vector3(-38,22,35),Vector3(0,15,-7),55.0],
		["basket",Vector3(-7,34,-22),Vector3(0,32,-14),48.0],
		["track",Vector3(-55,2,-65),Vector3(0,26,-14),65.0]]:
		camera.position = lift.to_global(view[1])
		camera.look_at(lift.to_global(view[2]))
		camera.fov = view[3]
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_broadcast_lift_"+view[0]+".png")
	track.free()
	quit()
