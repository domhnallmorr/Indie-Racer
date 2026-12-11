extends SceneTree

func _initialize() -> void:
	call_deferred("validate")

func press(main: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	main.player.get_node("Cockpit")._unhandled_input(event)
	main.get_node("InspectionCamera")._unhandled_input(event)

func validate() -> void:
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","session_mode":"race","seed":1234,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var camera = main.get_node("InspectionCamera")
	var cockpit = main.player.get_node("Cockpit")
	var instruments = camera._onboard_instruments
	assert(not instruments.has_node("LCDHousing"))
	var cockpit_pose: Transform3D = cockpit.camera.transform
	var race_ui = main.get_node("HUD/RaceUI")
	var graphics = main.get_node("HUD/TVTiming")
	var compact = main.get_node("HUD/Panel")
	var sun: DirectionalLight3D = main.get_node("Sun")
	assert(sun.directional_shadow_max_distance == main.COCKPIT_SHADOW_DISTANCE_M)
	assert(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	for i in range(4):
		press(main,KEY_PAGEUP)
		main._update_camera_shadows() # The fixture pauses the normal process callback.
		assert(sun.directional_shadow_max_distance == main.track_shadow_distance)
		assert(sun.directional_shadow_mode == main.track_shadow_mode)
		assert(not cockpit.dashboard.is_processing())
		assert(camera.current and camera.onboard_mode and not cockpit.active)
		assert(camera.onboard_index == i%3)
		assert(instruments.visible == (i%3 == 0))
		assert((camera.cull_mask & instruments.INSTRUMENT_LAYER != 0) == instruments.visible)
		assert((camera.cull_mask & instruments.EXTERIOR_DASH_LAYER != 0) != instruments.visible)
		race_ui._update_driving_panels()
		assert(graphics.visible and graphics.show_broadcast and not compact.visible)
		assert(not graphics.show_live_lap)
		var forward: Vector3 = -camera.global_basis.z
		var car_forward: Vector3 = -(main.player.global_basis*main.player.get_node("Visual").basis).z
		assert(forward.dot(car_forward) > .92 if i%3 != 2 else forward.dot(car_forward) < -.99)
		if i%3 == 0:
			assert(is_equal_approx(camera.fov,55.0))
		var original_car: Node3D = camera.followed_subject()
		var original_fov: float = camera.fov
		var original_near: float = camera.near
		var local_mount: Transform3D = (camera._subject_render_pose(original_car)*original_car.get_node("Visual").transform).affine_inverse()*camera.global_transform
		if i%3 == 0:
			assert(local_mount.origin.is_equal_approx(camera.PLAYER_TCAM_MOUNT))
			main.player.sim.assisted_steering_lock_deg = 28.0
			for direction in [1.0, -1.0, 0.0]:
				main.player.sim.steer = direction * deg_to_rad(28.0)
				instruments.update_view(true, .6)
				assert(absf(instruments.wheel.rotation_degrees.z - direction * 100.0) < .01)
		press(main,KEY_KP_ADD)
		var next_car: Node3D = camera.followed_subject()
		assert(next_car != original_car)
		graphics._process(0.0)
		assert(graphics.followed_car == next_car)
		assert(graphics.rows.any(func(row: Dictionary) -> bool: return row.followed and row.name == str(next_car.get_meta("driver_name")).to_upper()))
		assert(camera.onboard_mode and not camera.tv_mode and camera.onboard_index == i%3)
		assert(is_equal_approx(camera.fov,original_fov) and is_equal_approx(camera.near,original_near))
		assert(not instruments.visible)
		var ai_mount: Transform3D = (camera._subject_render_pose(next_car)*next_car.get_node("Visual").transform).affine_inverse()*camera.global_transform
		assert(ai_mount.basis.is_equal_approx(local_mount.basis))
		assert(ai_mount.origin.is_equal_approx(camera.ONBOARD_MOUNTS[i%3]))
		press(main,KEY_KP_SUBTRACT)
		assert(camera.followed_subject() == original_car and camera.onboard_mode and camera.onboard_index == i%3)
	press(main,KEY_PAGEDOWN)
	assert(camera.current and camera.follow_player and not camera.onboard_mode and not camera.tv_mode)
	race_ui._update_driving_panels()
	assert(not graphics.visible and compact.visible)
	var relative: Transform3D = main.player.global_transform.affine_inverse()*camera.global_transform
	main.player.rotate_y(PI/2)
	camera.focus_player()
	assert((main.player.global_transform.affine_inverse()*camera.global_transform).is_equal_approx(relative))
	press(main,KEY_RIGHT)
	main._update_camera_shadows()
	assert(cockpit.dashboard.is_processing() and sun.directional_shadow_max_distance == main.COCKPIT_SHADOW_DISTANCE_M)
	assert(cockpit.active and cockpit.camera.current and cockpit.virtual_mirror.visible)
	assert(cockpit.camera.transform.is_equal_approx(cockpit_pose))
	assert(not instruments.visible and (cockpit.camera.cull_mask & instruments.INSTRUMENT_LAYER == 0))
	press(main,KEY_LEFT)
	assert(camera.current and camera.tv_mode and not cockpit.active)
	race_ui._update_driving_panels()
	assert(graphics.visible and graphics.show_broadcast)
	race_ui.open_page("timing")
	assert(not graphics.visible)
	race_ui.close_shell()
	assert(graphics.visible)
	assert(not cockpit.virtual_mirror.visible)
	for mirror in cockpit.mirror_views:
		assert(mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	press(main,KEY_6)
	var ai: Node3D = camera.followed_subject()
	assert(ai != main.player)
	press(main,KEY_LEFT)
	press(main,KEY_PAGEDOWN)
	assert(camera.followed_subject() == ai and camera.follow_player and not camera.tv_mode)
	var ai_relative: Transform3D = camera._subject_render_pose(ai).affine_inverse()*camera.global_transform
	ai.rotate_y(PI/2)
	var smoothing = ai.get_node("AIMotionSmoothing")
	smoothing.begin_step()
	smoothing.end_step(1.0/60.0)
	camera.focus_player()
	assert((camera._subject_render_pose(ai).affine_inverse()*camera.global_transform).is_equal_approx(ai_relative))
	press(main,KEY_4)
	assert(camera.followed_subject() == main.player)
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute("res://tmp/onboard_cameras")
		main.get_node("HUD").hide()
		camera.onboard_index = -1
		for i in range(3):
			press(main,KEY_PAGEUP)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://tmp/onboard_cameras/view_%d.png"%i)
	print("ONBOARD CAMERA CHECK PASSED: mounts, player T-cam instruments, subject cycling, chase, cockpit and TV.")
	quit()
