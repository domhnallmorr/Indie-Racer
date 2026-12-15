extends SceneTree
## The 27-car spectator race that exposed the old distance limits.
func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	root.set_meta("roster_selection", {
		"track_id":"kansas", "session_mode":"race", "spectator":true, "seed":1914529186,
		"file":"res://content/rosters/irl_2001_atlanta/manifest.json",
		"ai_telemetry":false, "player_telemetry":false
	})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var track = main.get_node("MileOval")
	var camera = main.get_node("InspectionCamera")
	camera.make_current()
	assert(main.ai_cars.size() == 27 and track.tv_cameras.sets.size() == 3)
	var farthest := 0.0
	var checks := 0
	var standby_count := 0
	for i in main.ai_cars.size():
		var marker = track.get_node("AIPitCrew%d" % (i+1))
		var car = main.ai_cars[i]
		var state = car.player_state
		assert(marker.find_children("*","Sprite3D",true,false).is_empty())
		car.global_transform = marker.global_transform
		camera.followed_ai = i
		for view in track.tv_cameras.sets.size():
			camera.tv_set_index = view
			camera._update_tv_camera(true)
			marker._process(.01)
			var distance: float = camera.global_position.distance_to(marker.global_position)
			farthest = maxf(distance,farthest)
			if distance > marker.DETAIL_DISTANCE+4:
				assert(marker.distant.is_visible_in_tree() and marker.distant.mesh != null)
				standby_count += 1
		state.fuel_gal = 1
		state.start_refuelling(11,30,true)
		for view in track.tv_cameras.sets.size():
			camera.tv_set_index = view
			camera._update_tv_camera(true)
			var t: float = 2.9 + .01*view
			state.update_pit_service(t,state.service_duration_seconds)
			marker._process(.01)
			assert(marker.detail.is_visible_in_tree() and not marker.distant.visible)
			assert(marker.detail.crew.size() == 7 and is_equal_approx(marker.detail.previous_t,t))
			assert(marker.detail.hoses.get_surface_count() == 2 and car.pit_lift_m > .1)
			for slot in 4:
				assert(not marker.detail.wheels[slot].visible and marker.detail.hubs[slot].visible)
			checks += 1
		state.pit_stall_state = state.StallState.RELEASING
		state.pit_stall_changed.emit()
		marker._process(.01)
		assert(marker.detail.visible and marker.detail.wheels[0].visible and is_zero_approx(car.pit_lift_m))
		marker._process(1.3)
	assert(standby_count > 0 and farthest > 180)
	print("KANSAS CREW PASSED: %d active views, %d distant standby views, up to %.1f m" % [checks,standby_count,farthest])
	quit()
