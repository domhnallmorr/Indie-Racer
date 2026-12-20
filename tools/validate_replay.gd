extends "res://tools/validate_pause_menu.gd"
## Exercise the same keyboard and mouse route as a player, including the
## transition back through the pause menu and the first resumed physics tick.
const History = preload("res://game/race/replay_buffer.gd")
const Camera = preload("res://game/camera/replay_camera.gd")

func snapshot(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://builds/ui")
		root.get_texture().get_image().save_png("res://builds/ui/" + name + ".png")

func run() -> void:
	if "--full-field" in OS.get_cmdline_user_args():
		await _start_indy()
	else:
		await start("race")
	var main = current_scene
	var history: History = main.get_node("ReplayBuffer")
	var menu = main.get_node("PauseMenu")
	var replay = menu.get_node("ReplayView")
	var ai = main.ai_cars[0]
	var model: Node3D = ai.get_node("Visual")
	var smoothing: Node3D = model.get_node("SmoothedMotion")
	var cockpit = main.player.get_node("Cockpit")
	var wheel: Dictionary = ai.get_node("WheelVisuals").wheels[0]
	for tick in range(600):
		await physics_frame
	await process_frame
	var before := root.get_camera_3d()
	var body_pose: Transform3D = ai.global_transform
	var player_pose: Transform3D = main.player.global_transform
	var live_pose := model.transform
	var offset := smoothing.transform
	var wheel_pose: Transform3D = wheel.node.transform
	var angle: float = wheel.angle
	var fuel: float = main.player_state.fuel_gal
	var live_frame := history.last_frame
	check(absi(live_frame - 149) <= 2, "30 samples per simulated second during formation")
	check(history.cars.size() == main.field_cars().size() + 1, "Entire field and pace car recorded")
	key(KEY_ESCAPE)
	await process_frame
	await snapshot("replay-menu")
	key(KEY_DOWN)
	check(menu.get_node("%Replay").has_focus(), "Instant replay follows Resume")
	key(KEY_ENTER)
	await process_frame
	await process_frame
	check(paused and replay.visible and replay.playing and root.get_camera_3d() == replay.camera, "Playback opens in pause")
	if not replay.visible:
		quit(1)
		return
	check(not main.get_node("HUD").visible and not cockpit.virtual_mirror.visible, "Hide live overlays")
	check(model.global_position.distance_to(body_pose.origin) > 10, "Rewind changes the AI model")
	check(root.get_visible_rect().encloses(replay.controls.get_global_rect()), "Transport fits on screen")
	key(KEY_SPACE)
	check(not replay.playing, "Space pauses the replay")
	key(KEY_HOME)
	key(KEY_PERIOD)
	check(replay.frame == 1, "Step forward one recorded frame")
	key(KEY_COMMA)
	check(replay.frame == 0, "Step back one recorded frame")
	key(KEY_RIGHT)
	check(replay.frame == mini(150, live_frame), "Jump five seconds")
	key(KEY_END)
	key(KEY_DOWN)
	key(KEY_R)
	var at: float = replay.frame
	for tick in range(8):
		await process_frame
	check(replay.frame < at and replay.direction == -1 and replay.rate.selected == 2, "Slow reverse")
	key(KEY_SPACE)
	key(KEY_UP)
	key(KEY_R)
	check(replay.direction == 1 and replay.playing and replay.rate.selected == 3, "Normal forward playback")
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = replay.timeline.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
	check(not replay.playing and absf(replay.frame - live_frame * .5) < 1, "Clicking the timeline seeks to midpoint")
	click(replay.play)
	check(replay.playing, "Play button resumes playback")
	click(replay.driver)
	await process_frame
	await snapshot("replay-options")
	check(replay.driver.get_popup().visible, "Driver list opens with the game paused")
	replay.driver.get_popup().hide()
	replay.timeline.value = 60.0
	check(replay.frame == 60 and not replay.playing, "Scrubbing parks on selected frame")
	key(KEY_7)
	check(replay.driver.selected == 1 and replay.view.selected == Camera.View.TV, "TV follows another driver")
	await snapshot("replay-tv")
	key(KEY_PAGEDOWN)
	check(replay.view.selected == Camera.View.CHASE, "Chase camera")
	await snapshot("replay")
	key(KEY_PAGEUP)
	check(replay.view.selected == Camera.View.TCAM and replay.camera._onboard_instruments.visible, "Recorded onboard view")
	await snapshot("replay-onboard")
	key(KEY_C)
	check(replay.view.selected == Camera.View.NOSE, "Nose camera")
	key(KEY_C)
	check(replay.view.selected == Camera.View.REAR, "Rear camera")
	key(KEY_6)
	key(KEY_H)
	check(not replay.controls.visible and replay.driver.selected == 0, "Hide controls and return to player")
	key(KEY_H)
	key(KEY_F8)
	check(history.last_frame == live_frame and not main.race_control.active(), "Playback cannot record or issue race commands")
	check(ai.global_transform == body_pose and main.player.global_transform == player_pose, "Simulation cars never moved")
	check(main.player_state.fuel_gal == fuel and wheel.angle == angle, "Fuel and wheel accumulators stay untouched")
	key(KEY_ESCAPE)
	check(paused and not replay.visible and menu.get_node("%Replay").has_focus(), "Esc returns to pause")
	check(root.get_camera_3d() == before and main.get_node("HUD").visible and cockpit.virtual_mirror.visible, "Cockpit restored")
	check(model.transform == live_pose and smoothing.transform == offset and wheel.node.transform == wheel_pose, "Every live transform restored")
	await process_frame
	click(menu.get_node("%Replay"))
	check(replay.visible and root.get_camera_3d() == replay.camera, "Mouse opens replay again")
	key(KEY_END)
	key(KEY_P)
	check(paused and not replay.visible and history.last_frame == live_frame, "Repeated entry keeps the recording")
	key(KEY_P)
	for tick in range(12):
		await physics_frame
	check(not paused and history.last_frame > live_frame and ai.global_transform != body_pose, "Driving and recording resume")
	if "--full-field" in OS.get_cmdline_user_args():
		await _fill_field(history)
	await _test_wrap()
	await _test_qualifying()
	if failures.is_empty():
		print("REPLAY PASSED")
	quit(0 if failures.is_empty() else 1)

func _start_indy() -> void:
	root.set_meta("roster_selection", {
		"file": "res://content/rosters/irl_2001_indy500/manifest.json", "seed": 42,
		"session_mode": "race", "race_pit_start": true, "track_id": "indianapolis",
		"ai_telemetry": false, "player_telemetry": false, "incident_mode": "off",
	})
	change_scene_to_file(SESSION)
	await scene_changed
	for tick in range(16):
		await physics_frame
	key(KEY_P)
	var menu := current_scene.get_node("PauseMenu")
	check(paused and menu.get_node("%Replay").disabled, "Replay unavailable before leaving pre-race setup")
	key(KEY_P)
	current_scene.get_node("PitMonitor").close()
	current_scene.start_race_from_pits()
	check(not current_scene.session.is_pre_race() and current_scene.ai_cars.size() >= 30, "Indianapolis field started")

func _fill_field(history: History) -> void:
	var start_time := Time.get_ticks_usec()
	for tick in History.CAPACITY:
		history._physics_process(1.0 / History.HZ)
	print("Full buffer, %d cars, %.1f microseconds per sample" % [
		history.cars.size(), float(Time.get_ticks_usec() - start_time) / History.CAPACITY])
	key(KEY_P)
	await process_frame
	key(KEY_DOWN)
	key(KEY_ENTER)
	var replay := current_scene.get_node("PauseMenu/ReplayView")
	key(KEY_HOME)
	for trace in history.cars:
		key(KEY_7)
		check(replay.camera.global_transform.is_finite(), "Valid TV shot for each car")
	key(KEY_END)
	check(replay.clock.text == "10:00.00 / 10:00.00", "Full-field replay holds ten minutes")
	key(KEY_ESCAPE)
	key(KEY_P)

func _test_wrap() -> void:
	await start("private_testing")
	var main = current_scene
	var history: History = main.get_node("ReplayBuffer")
	var replay = main.get_node("PauseMenu/ReplayView")
	check(history.cars.size() == 1, "Private testing only records the player")
	# Fill a real buffer without waiting ten minutes or simulating 72,000 ticks.
	var visual: Node3D = main.player.get_node("Visual")
	var original := visual.transform
	var x := visual.global_position.x
	while history.last_frame < History.CAPACITY + 30:
		visual.global_position.x = x + (history.last_frame + 1) * .01
		if history.last_frame == 119:
			visual.global_position.x += 120
		history._physics_process(1.0 / History.HZ)
	visual.transform = original
	main.get_node("PitMonitor").open()
	key(KEY_P)
	await process_frame
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(paused and replay.visible and not main.get_node("PitMonitor").overlay.visible, "Replay over pit setup")
	check(history.first_frame == 31 and replay.timeline.max_value == 600 * History.HZ, "Exactly ten minutes retained")
	check(replay.frame == history.last_frame - 10 * History.HZ, "Opens ten seconds before pause")
	key(KEY_HOME)
	key(KEY_LEFT)
	check(absf(visual.global_position.x - x - .31) < .001, "Oldest frame survives wrap")
	replay.timeline.value = 119.5 - history.first_frame
	check(absf(visual.global_position.x - x - 1.19) < .001, "A pit reset cuts without interpolating across the track")
	replay.timeline.value = History.CAPACITY - .5 - history.first_frame
	check(absf(visual.global_position.x - x - (History.CAPACITY - .5) * .01) < .001, "Interpolate across ring boundary")
	key(KEY_END)
	key(KEY_RIGHT)
	check(absf(visual.global_position.x - x - history.last_frame * .01) < .001, "End clamps to latest sample")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(visual.transform == original and main.get_node("PitMonitor").setup_button.has_focus(), "Pit focus and player pose restored")

func _test_qualifying() -> void:
	await start("qualifying", true)
	var main = current_scene
	var replay = main.get_node("PauseMenu/ReplayView")
	key(KEY_F7)
	for tick in range(25):
		await process_frame
	var before := root.get_camera_3d()
	var seconds: float = main.qualifying_control.attempt_seconds
	key(KEY_P)
	await process_frame
	key(KEY_DOWN)
	key(KEY_ENTER)
	var real_seconds := 0.0
	for tick in range(10):
		real_seconds += replay.get_process_delta_time() / Engine.time_scale
		await process_frame
	check(replay.visible and replay.history.cars.size() == main.ai_cars.size(), "Spectator replay excludes unused player")
	check(absf(replay.frame - real_seconds * History.HZ) < .1, "Normal playback rate during 8x qualifying")
	check(main.qualifying_control.attempt_seconds == seconds, "Qualifying clock stays paused")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(not paused and main.qualifying_control.fast_forward and root.get_camera_3d() == before, "Spectator and fast forward restored")
