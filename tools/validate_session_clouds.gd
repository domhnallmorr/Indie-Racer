extends SceneTree
## Exercise track lighting without building the racing geometry.
const Clouds = preload("res://game/render/session_clouds.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.rotation_degrees.x = 24
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	root.add_child(sun)
	for id in Clouds.PROFILES:
		print("Checking ", id)
		world.environment = Environment.new()
		world.environment.background_mode = Environment.BG_SKY
		world.environment.sky = preload("res://content/environments/retro_city/sky.tres")
		sun.rotation_degrees = Vector3(-35, 0, 0)
		sun.light_energy = 1.15
		sun.visible = true
		var track := Node3D.new()
		root.add_child(track)
		if id not in ["mile_oval", "michigan"]:
			track.set_script(load("res://content/tracks/%s/track.gd" % id))
			track.set_process(false)
			for setup in ["_apply_environment", "_configure_environment", "_configure_desert_environment",
					"_apply_afternoon_light", "_configure_daylight"]:
				if track.has_method(setup):
					track.call(setup)
					break
		Clouds.install(track, world, sun, id, 42, Vector3(3,0,-4))
		var overlay = track.get_node("CloudShadows")
		overlay.set_process(false)
		overlay._process(10.0)
		var sky := world.environment.sky.sky_material as ShaderMaterial
		var shadow := overlay.material_override as ShaderMaterial
		assert(overlay.visible and sky.get_shader_parameter("cloud_motion") == Vector3(30,-40,10))
		for key in ["cloud_motion","low_clouds","high_clouds","cloud_stretch","cloud_edges"]:
			assert(sky.get_shader_parameter(key) == shadow.get_shader_parameter(key))
		if DisplayServer.get_name() != "headless":
			for frame in 3: await process_frame
			await RenderingServer.frame_post_draw
			if OS.get_cmdline_user_args().has("capture"):
				var image := root.get_texture().get_image()
				image.resize(360,202)
				image.save_jpg("res://tmp/sky_%s.jpg" % id, .95)
		sun.rotation_degrees.x = -9.0
		overlay._process(1.0)
		assert(overlay.visible and shadow.get_shader_parameter("shadow_strength") < .29)
		sun.light_energy = 0.0
		overlay._process(1.0)
		assert(not overlay.visible)
		assert(sky.get_shader_parameter("cloud_motion") == Vector3(36,-48,12))
		track.free()
	print("Session cloud checks passed")
	quit()
