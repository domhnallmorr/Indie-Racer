extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	var trees = track.get_node("InfieldTrees")
	print("INFIELD TREES: ",trees.placements.size()," trees, ",trees.get_child_count()," shared mesh batches; reference ",trees.start_m," to ",trees.end_m," m")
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
	camera.far = 5000
	camera.near = .5
	root.add_child(camera)
	for view in [["overview",1940.0],["driver",1800.0],["bank",2050.0]]:
		var road: Array = trees.road
		var index := int(view[1]/4023.36*(road.size()-1))
		var edge: Vector3 = trees._v(road[index][-1])
		var inward: Vector3 = (edge-trees._v(road[index][0])).normalized()
		var forward: Vector3 = (trees._v(road[index+1][-1])-edge).normalized()
		camera.fov = 65
		if view[0] == "overview":
			camera.position = edge-inward*80-forward*200+Vector3.UP*90
			camera.look_at(edge+inward*55+forward*50)
		elif view[0] == "driver":
			camera.position = edge-inward*5+Vector3.UP*1.5
			camera.look_at(edge+inward*28+forward*100+Vector3.UP*3)
		else:
			camera.position = edge+inward*30-forward*60+Vector3.UP*4
			camera.look_at(edge+inward*85+forward*40+Vector3.UP*5)
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_infield_trees_"+view[0]+".png")
	track.free()
	quit()
