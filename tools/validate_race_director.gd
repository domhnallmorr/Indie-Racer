extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func open_session(mode: String, spectator := true) -> Node:
	root.set_meta("roster_selection", {"file": "res://content/rosters/icr2_test/manifest.json",
		"seed": 42, "session_mode": mode, "race_laps": 10, "race_pit_start": true, "spectator": spectator,
		"ai_telemetry": false, "player_telemetry": false})
	var main: Node = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	return main

func press(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	return event

func run() -> void:
	var main := open_session("race")
	var director = main.race_director
	var camera := main.get_node("InspectionCamera")
	var entries: Array[Dictionary] = main.lap_timing.entries
	check(main.spectator_mode and entries.size() == main.ai_cars.size() and not main.grid_ids.has("player"),
		"Race grid and scoring contain only AI")
	check(not main.player.visible and main.player.collision_layer == 0 and not main.player.driving_enabled,
		"Spectator has no driveable car on track")
	check(main.session.status == main.session.Status.FORMATION and main.formation_leader == main.ai_cars[0],
		"Spectator starts on the formation lap with an AI pole sitter")
	check(main.ai_cars[0].player_state.assigned_pit_box_id == main.track_data.pit_boxes[0].id,
		"AI uses the first pit stall")
	check(director.enabled and camera.tv_mode and camera.followed_subject() == main.formation_leader,
		"Director opens on the pole sitter from trackside")
	var ui := main.get_node("HUD/RaceUI")
	var tv := main.get_node("HUD/TVTiming")
	ui._update_driving_panels()
	tv._refresh()
	check(tv.show_broadcast and tv.director_card.label == "STARTED" and not main.get_node("HUD/BlackBox").visible
		and not main.get_node("HUD/FPSCounter").visible, "Broadcast graphics replace the driving panes")
	ui.open_page("timing")
	ui.close_shell()
	check(not main.player.driving_enabled, "Closing the menu keeps the session AI-only")
	root.push_input(press(KEY_PAGEUP))
	check(not director.enabled and camera.onboard_mode, "Manual onboard camera overrides automatic cuts")
	root.push_input(press(KEY_INSERT))
	check(director.enabled and camera.tv_mode, "Insert resumes automatic coverage")
	var shot_id: int = director.shot_id
	root.push_input(press(KEY_INSERT))
	check(director.enabled and director.shot_id == shot_id, "Pressing Insert again keeps the live shot")
	for key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_LEFT, KEY_RIGHT,
			KEY_PAGEUP, KEY_PAGEDOWN, KEY_KP_ADD, KEY_KP_SUBTRACT]:
		root.push_input(press(key))
		check(not director.enabled, "Manual camera shortcut takes over: " + OS.get_keycode_string(key))
		root.push_input(press(KEY_INSERT))
		check(director.enabled, "Insert reactivates the director after manual camera selection")

	main.session.show_green()
	director._sample()
	var leader: Node3D = entries[0].car
	var challenger: Node3D = entries[1].car
	for entry in entries:
		entry.armed = true
		entry.expected = 1
		entry.car.player_state.is_in_pit_lane = false
		entry.car.player_state.is_in_pit_speed_zone = false
		entry.car.speed_mps = 60.0
		entry.previous = Vector3(100, 0, 100)
	challenger.global_basis = leader.global_basis
	challenger.global_position = leader.global_position + leader.global_basis.z * 8.0
	director._observe_battles(entries)
	challenger.global_position = leader.global_position - leader.global_basis.z * 8.0
	entries.reverse()
	director._observe_battles(entries)
	entries.reverse()
	director.shot_age = director.shot.duration
	director._sample()
	check(director.shot.title == "Pass for P1" and camera.followed_subject() == challenger,
		"Nearby on-track position swap gets a pass shot")
	main.lap_timing.retire(leader, "Engine failure")
	director.shot_age = 2.0
	director._sample()
	tv._refresh()
	check(director.shot.title == "Retirement" and camera.followed_subject() == leader and tv.director_card.value == "Engine failure",
		"Retirement takes priority and shows the reason")

	main.race_control.pit_entered.emit(challenger)
	director.shot_age = director.shot.duration
	director._sample()
	check(director.shot.title == "Pit lane" and camera.followed_subject() == challenger, "Director covers pit entry")
	var onboard_shots := 0
	for cut in range(6):
		director.shot_age = director.shot.duration
		director._sample()
		if camera.onboard_mode:
			onboard_shots += 1
	check(onboard_shots == 2, "One in three eligible quiet race shots is onboard")
	check(director.shot.duration == 14.0, "Routine race shots hold for 14 seconds")
	shot_id = director.shot_id
	director.shot_age = 10.0
	director._sample()
	check(director.shot_id == shot_id, "A routine shot keeps its subject past the old cut time")
	var driver := challenger.get_node("Driver")
	challenger.player_state.fuel_gal = driver.pit_fuel_trigger_gal
	check(driver.race_plan.estimated_laps_to_stop(driver, 10.0) == 0.0, "Pit estimate uses the driver's fuel trigger")
	check(is_inf(driver.race_plan.estimated_laps_to_stop(driver, .01)), "Pit estimate accounts for the finish")
	director.set_enabled(false)
	director.set_enabled(true)
	check(director.shot.title != "Green flag", "Resuming coverage mid-race does not announce a new green")
	main.session.show_checkered(20.0)
	main.lap_timing.clock = 30.0
	main._finish_spectator_broadcast()
	check(main.session.is_cooldown(), "Results wait for runners to take the flag")
	main.lap_timing._take_checkered(entries[1], 29.0)
	main.lap_timing.clock = 33.0
	main._finish_spectator_broadcast()
	check(main.session.status == main.session.Status.FINISHED, "Spectator results open after classification without waiting for pit stalls")
	main.free()

	main = open_session("qualifying")
	var qualifying = main.qualifying_control
	camera = main.get_node("InspectionCamera")
	check(qualifying.queue.size() == main.ai_cars.size() and qualifying.player_entry.is_empty()
		and qualifying.can_fast_forward(), "Every qualifying entry is AI")
	check(camera.followed_subject() == qualifying.active_entry.car, "Director follows the active qualifier")
	var first: Node3D = qualifying.active_entry.car
	first.speed_mps = 40.0
	onboard_shots = 0
	for cut in range(8):
		main.race_director.shot_age = main.race_director.shot.duration
		main.race_director._sample()
		if camera.onboard_mode:
			onboard_shots += 1
	check(onboard_shots == 2, "One in four eligible qualifying shots is onboard")
	qualifying.end_attempt("Test handoff")
	await process_frame
	main.race_director._sample()
	check(qualifying.active_entry.car != first and camera.followed_subject() == qualifying.active_entry.car,
		"Director moves to the next qualifier")
	main.free()

	main = open_session("practice")
	check(main.lap_timing.entries.size() == main.ai_cars.size() and main.race_director.enabled,
		"Practice starts with an AI-only field and director coverage")
	main.free()
	main = open_session("practice", false)
	for cockpit_key in [KEY_5, KEY_RIGHT]:
		root.push_input(press(KEY_INSERT))
		check(main.race_director.enabled, "Insert activates the director in a driving session")
		root.push_input(press(cockpit_key))
		check(not main.race_director.enabled and main.driver_eye.current, "Cockpit shortcut takes over from the director")
	main.free()
	main = open_session("private_testing")
	check(not main.spectator_mode and main.player.driving_enabled and main.ai_cars.is_empty(),
		"Private Testing remains a solo driving session")
	main.free()
	print("RACE DIRECTOR VALIDATION: %d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)
