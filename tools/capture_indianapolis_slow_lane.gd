extends SceneTree
## Check north-end support and barriers; optionally render two review views.

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await physics_frame
	await physics_frame
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var probes := 0
	var failures := 0
	for strip in data.strips:
		if strip.name not in ["NorthGrassVerge", "NorthSlowLane", "NorthLaneInfield"]:
			continue
		for i in range(1,strip.rows.size()-1,5):
			var row: Array = strip.rows[i]
			var a := Vector3(row[0][0],row[0][1],row[0][2])
			var b := Vector3(row[1][0],row[1][1],row[1][2])
			var next_row: Array = strip.rows[i+1]
			a = a.lerp(Vector3(next_row[0][0],next_row[0][1],next_row[0][2]),.5)
			b = b.lerp(Vector3(next_row[1][0],next_row[1][1],next_row[1][2]),.5)
			if a.distance_to(b) < .2: continue
			for fraction in [.05,.5,.95]:
				var at := a.lerp(b,fraction)
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*3,at-Vector3.UP,1))
				probes += 1
				if hit.is_empty() or absf(hit.position.y) > .002 or hit.normal.y < .99:
					print("Support failure: ",strip.name," row=",i," fraction=",fraction," hit=",hit)
					failures += 1
	# Horizontal rays must hit the relocated wall beyond the lane in both turns.
	for strip in data.strips:
		if strip.name != "NorthSlowLane": continue
		for index in [200,450]:
			var row: Array = strip.rows[index]
			var a := Vector3(row[0][0],.5,row[0][2])
			var b := Vector3(row[1][0],.5,row[1][2])
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b+(b-a).normalized()*2,1))
			if hit.is_empty() or hit.collider.get_parent().name != "InnerWall":
				print("Wall failure: ",index," hit=",hit)
				failures += 1
	print("NORTH SLOW LANE: ",probes," surface rays, two wall rays; failures=",failures)
	if DisplayServer.get_name() == "headless":
		quit(0 if failures == 0 else 1)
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
	root.add_child(camera)
	camera.near = 2.0
	camera.far = 5000
	for view in [["overview",Vector3(-480,670,0),Vector3(-580,0,0)],
		["entry",Vector3(-275,48,-290),Vector3(-480,0,-325)]]:
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_slow_lane_"+view[0]+".png")
	quit(0 if failures == 0 else 1)
