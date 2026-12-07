extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func run() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await physics_frame
	await physics_frame
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	const BANK = preload("res://content/tracks/indianapolis/spectator_bank.gd")
	var banks := [BANK.build(data)]
	banks.append_array(BANK.turn_mounds(data))
	var probes := 0
	var failures := 0
	for bank: Dictionary in banks:
		var width: int = bank.rows[0].size()-1
		for i in range(1,bank.rows.size()-1,17):
			for j in range(4,width,8):
				var at := (v(bank.rows[i][j])+v(bank.rows[i+1][j])+v(bank.rows[i+1][j+1]))/3.0
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*4,at-Vector3.UP))
				probes += 1
				if hit.is_empty() or absf(hit.position.y-at.y) > .005: failures += 1
	print("GRASS BANKS: ",banks.size()," surfaces, ",probes," probes, ",failures," failures")
	if DisplayServer.get_name() == "headless":
		quit(0 if failures == 0 else 1)
		return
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
	camera.near = 1.0
	root.add_child(camera)
	var road: Array = []
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	for view in [["backstraight",1820.0],["turn3",2500.0],["end",2800.0],["overview",2230.0]]:
		var index := int(view[1]/4023.36*(road.size()-1))
		var edge := v(road[index][-1])
		var inward := (edge-v(road[index][0])).normalized()
		var forward := (v(road[index+1][-1])-edge).normalized()
		camera.position = edge-inward*5+Vector3.UP*2.3
		camera.look_at(edge+inward*28+forward*90+Vector3.UP)
		if view[0] == "overview":
			camera.position = edge+inward*100-forward*160+Vector3.UP*65
			camera.look_at(edge+inward*30+forward*70)
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_grass_bank_"+view[0]+".png")
	quit(0 if failures == 0 else 1)
