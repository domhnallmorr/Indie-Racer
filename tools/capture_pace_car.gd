extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.set_meta("roster_selection", {"session_mode":"race", "qualifying_grid":["player"],
		"seed":42, "ai_telemetry":false, "player_telemetry":false})
	var scene = load("res://game/main/main.tscn").instantiate()
	scene.ai_enabled = false
	root.add_child(scene)
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	for body in scene.find_children("*", "CollisionObject3D", true, false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	await physics_frame
	for layer in scene.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var car = scene.pace_car
	car._update_visual_grounding()
	var cockpit = scene.player.get_node("Cockpit")
	cockpit.activate()
	scene.get_node("PitMonitor").hardware.hide()
	scene.player.reset_physics_interpolation()
	car.reset_physics_interpolation()
	print("Pole to pace car: ", scene.player.to_local(car.global_position))
	await save_view("cockpit")
	cockpit.deactivate()
	car.global_transform = car.track.global_transform * car.track_data.pace_car_box
	car._update_visual_grounding()
	car.model.flashing = false
	car.reset_physics_interpolation()
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.make_current()
	camera.global_position = car.to_global(Vector3(-4.8,1.65,-5.3))
	camera.look_at(car.model.to_global(Vector3(0,.71,0)))
	camera.fov = 26
	await save_view("bay")
	camera.global_position = car.to_global(Vector3(-6,.81,0))
	camera.look_at(car.model.to_global(Vector3(0,.81,0)))
	camera.set_orthogonal(3.5,.05,2000)
	await save_view("side")
	scene.free()
	quit()

func save_view(view_name: String) -> void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://builds/pace_car_%s.png" % view_name
	var err := root.get_texture().get_image().save_png(path)
	if err != OK:
		push_error("Could not save "+path)
		quit(1)
