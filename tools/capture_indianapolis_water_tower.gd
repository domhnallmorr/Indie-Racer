extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await process_frame
	var tower = track.get_node("WaterTower")
	if tower.get_child_count() != 5:
		push_error("Water tower failed to build")
		quit(1)
		return
	var distance := Vector2(tower.position.x-tower.perimeter_anchor.x,tower.position.z-tower.perimeter_anchor.z).length()
	print("WATER TOWER horizontal setback=",distance," height=",tower.HEIGHT," position=",tower.position)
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
	camera.near = 1.0
	camera.far = 5000
	root.add_child(camera)
	for view in [["detail",tower.position+Vector3(-65,16,60),tower.position+Vector3.UP*27],
		["track",tower.perimeter_anchor+Vector3(-12,2,12),tower.position+Vector3.UP*24],
		["alignment",Vector3(1550,600,650),Vector3(500,0,-100)]]:
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_water_tower_"+view[0]+".png")
	quit()
