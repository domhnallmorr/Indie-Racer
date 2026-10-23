extends SceneTree
## Inspect the Indy speed-limit marker and former divider base from the approach.

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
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
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var nose := Vector3.ZERO
	for strip in data.strips:
		if strip.name == "PitWall":
			var p: Array = strip.rows[0][0]
			nose = Vector3(p[0],p[1],p[2])
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.near = .1
	camera.far = 3000
	var suffix := "before" if "--before" in OS.get_cmdline_user_args() else "after"
	if suffix == "after":
		var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/session.json"))
		var config = preload("res://game/race/track_session_data.gd").new()
		assert(config.load_config("res://content/tracks/indianapolis/session.json") == OK)
		var p: Array = session.pit_speed_zone.entry_pose.position
		var at := Vector3(p[0],p[1],p[2])
		var basis := Basis(Vector3.UP,deg_to_rad(session.pit_speed_zone.entry_pose.heading_deg))
		for lateral in [-4.5,0.0,4.5]:
			assert(not config.contains_speed_limit_zone(at-basis.x*lateral+basis.z*.25))
			assert(config.contains_speed_limit_zone(at-basis.x*lateral-basis.z*.25))
		print("INDY PIT ENTRY PASS: limiter switches at paint across travel lane")
	for view in [["overview",Vector3(-52,35,-28),Vector3(-18,0,-7)],
		["driver",Vector3(-65,1.4,-6),Vector3(5,0,-6)]]:
		camera.position = track.to_global(nose+view[1])
		camera.look_at(track.to_global(nose+view[2]))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indy_pit_entry_"+view[0]+"_"+suffix+".png")
	track.free()
	quit()
