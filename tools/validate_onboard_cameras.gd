extends SceneTree

func _initialize() -> void:
	call_deferred("validate")

func press(main: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	main.player.get_node("Cockpit")._unhandled_input(event)
	main.get_node("InspectionCamera")._unhandled_input(event)

func check_tcam_shroud(car: Node3D, mount: Transform3D, fov: float) -> void:
	var visual := car.get_node("Visual") as Node3D
	var shroud := visual.find_child("RollHoopFairing", true, false) as MeshInstance3D
	var bounds := visual.global_transform.affine_inverse() * shroud.global_transform * shroud.mesh.get_aabb()
	assert(bounds.position.y < .935 and bounds.end.y > 1.07, "Shroud must rise from the airbox")
	# Keep the entire housing below the bottom of the view, including vibration.
	var to_camera := mount.affine_inverse()
	for i in range(8):
		var point := to_camera * bounds.get_endpoint(i)
		assert(point.y < point.z * tan(deg_to_rad(fov * .5 + .2)), "T-cam shroud obstructs the lens")

func validate() -> void:
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","session_mode":"race","seed":1234,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var camera = main.get_node("InspectionCamera")
	var cockpit = main.player.get_node("Cockpit")
	var instruments = camera._onboard_instruments
	assert(instruments.find_child("LCD*", true, false) == null)
	assert(instruments.find_children("*", "SubViewport", true, false).is_empty())
	var wheel_mount := instruments.wheel.get_parent_node_3d() as Node3D
	assert(wheel_mount.position.z < -.40)
	assert(instruments.wheel.has_node("DriverGloves/Grips"))
	assert(instruments._arms.get_bone_count() == 4)
	for sleeve in ["LeftSleeve", "RightSleeve"]:
		assert(instruments._arms.get_node(sleeve).skin.get_bind_count() == 4)
	var exterior := main.player.get_node("Visual").find_child("Nose", true, false) as MeshInstance3D
	var deck := exterior.get_node("CockpitNose") as MeshInstance3D
	assert(deck.mesh != exterior.mesh and deck.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(deck.get_active_material(0) == exterior.get_active_material(0))
	assert(deck.get_active_material(0).albedo_texture == main.player.player_livery)
	assert((cockpit.camera.cull_mask & deck.layers) != 0 and (cockpit.camera.cull_mask & exterior.layers) == 0)
	var trim: MeshInstance3D = cockpit.interior.get_node("CockpitRedAssembly")
	assert(trim.get_active_material(0).albedo_color.is_equal_approx(Color8(20,46,122)))
	# Only referenced vertices count. The cockpit rim sits at about 550 mm in car space.
	var arrays := deck.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var crown := 0.0
	for index in arrays[Mesh.ARRAY_INDEX]:
		var point := vertices[index]
		if absf(point.x) < .30 and -point.z < .56:
			crown = maxf(crown, point.y)
	assert(crown > .53 and crown < .55, "G-Force deck must meet the rim below the wind deflector")
	var cockpit_pose: Transform3D = cockpit.camera.transform
	var race_ui = main.get_node("HUD/RaceUI")
	var graphics = main.get_node("HUD/TVTiming")
	var compact = main.get_node("HUD/Panel")
	var sun: DirectionalLight3D = main.get_node("Sun")
	assert(sun.directional_shadow_max_distance == main.COCKPIT_SHADOW_DISTANCE_M)
	assert(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	assert(is_equal_approx(sun.directional_shadow_split_1 * sun.directional_shadow_max_distance, main.COCKPIT_NEAR_SHADOW_M))
	for i in range(4):
		press(main,KEY_PAGEUP)
		main._update_camera_shadows() # The fixture pauses the normal process callback.
		assert(sun.directional_shadow_max_distance == main.track_shadow_distance)
		assert(sun.directional_shadow_mode == main.track_shadow_mode)
		if i%3 == 0:
			assert(is_equal_approx(sun.directional_shadow_split_1 * sun.directional_shadow_max_distance, main.TCAM_NEAR_SHADOW_M))
		else:
			assert(is_equal_approx(sun.directional_shadow_split_1, main.track_shadow_split))
		assert(not cockpit.dashboard.is_processing())
		assert(camera.current and camera.onboard_mode and not cockpit.active)
		assert((camera.cull_mask & exterior.layers) != 0 and (camera.cull_mask & deck.layers) == 0)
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
			assert(local_mount.origin.is_equal_approx(camera.ONBOARD_MOUNTS[0]))
			check_tcam_shroud(original_car, local_mount, camera.fov)
			assert(instruments._team_materials[0].albedo_color.is_equal_approx(trim.get_active_material(0).albedo_color))
			main.player.sim.assisted_steering_lock_deg = 28.0
			for direction in [1.0, -.3, -1.0, .3, 0.0]:
				main.player.sim.steer = direction * deg_to_rad(28.0)
				instruments.update_view(main.player, .6)
				assert(absf(instruments.wheel.rotation_degrees.z - direction * 100.0) < .01)
				for side in range(2):
					var forearm: Transform3D = instruments._arms.get_bone_pose(side * 2 + 1)
					var wrist: Vector3 = forearm * (Vector3.UP * instruments.ArmRig.FOREARM_LENGTH)
					assert(wrist.is_equal_approx(instruments.CUFFS[side]))
		press(main,KEY_KP_ADD)
		var next_car: Node3D = camera.followed_subject()
		assert(next_car != original_car)
		graphics._process(0.0)
		assert(graphics.followed_car == next_car)
		assert(graphics.rows.any(func(row: Dictionary) -> bool: return row.followed and row.name == str(next_car.get_meta("driver_name")).to_upper()))
		assert(camera.onboard_mode and not camera.tv_mode and camera.onboard_index == i%3)
		assert(is_equal_approx(camera.fov,original_fov) and is_equal_approx(camera.near,original_near))
		assert(instruments.visible == (i%3 == 0))
		var exterior_pivot := next_car.find_child("SteeringWheelPivot", true, false) as Node3D
		assert(exterior_pivot.visible != instruments.visible)
		assert(camera.cull_mask & instruments.EXTERIOR_DASH_LAYER != 0)
		var ai_mount: Transform3D = (camera._subject_render_pose(next_car)*next_car.get_node("Visual").transform).affine_inverse()*camera.global_transform
		assert(ai_mount.basis.is_equal_approx(local_mount.basis))
		assert(ai_mount.origin.is_equal_approx(camera.ONBOARD_MOUNTS[i%3]))
		if i%3 == 0:
			check_tcam_shroud(next_car, ai_mount, camera.fov)
			assert(instruments._team_materials[0].albedo_color.is_equal_approx(Color.html(next_car.get_meta("roster_entry").colour)))
			next_car.speed_mps = 89.408
			next_car.reference_steering_angle = deg_to_rad(2.0)
			camera._process(.6)
			assert(absf(instruments.wheel.rotation_degrees.z - 30.0) < .01)
			var chassis: Transform3D = camera._subject_render_pose(next_car)*next_car.get_node("Visual").transform
			assert(instruments.global_transform.is_equal_approx(chassis))
			next_car.speed_mps = 0.0
			next_car.reference_steering_angle = 0.0
		press(main,KEY_KP_SUBTRACT)
		assert(exterior_pivot.visible)
		if instruments.visible:
			assert(absf(instruments.wheel.rotation.z) < .001)
		assert(camera.followed_subject() == original_car and camera.onboard_mode and camera.onboard_index == i%3)
	press(main,KEY_PAGEDOWN)
	assert(not instruments.visible)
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
	main.queue_free()
	await process_frame
	await process_frame
	print("ONBOARD CAMERA CHECK PASSED: shared T-cam, wheel, arms, subject cycling, chase, cockpit and TV.")
	quit()
