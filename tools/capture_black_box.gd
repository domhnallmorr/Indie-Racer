extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.set_meta("roster_selection", {"file": "res://content/rosters/irl_2001_chicagoland/manifest.json",
		"qualifying_grid":["JaquesLazier", "Cheever", "Sharpe", "Buhl", "Dismore", "Giaffone", "player"],
		"track_id":"chicagoland", "session_mode":"race", "race_laps":200, "seed":42, "ai_telemetry":false, "player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	DirAccess.make_dir_recursive_absolute("res://builds/ui")
	for counter in main.get_node("HUD/FPSCounter").get_children():
		counter.diagnostics_directory = "res://builds/ui"
	await process_frame
	main.get_node("DisplayCar/Cockpit").activate()
	var panel = main.get_node("HUD/BlackBox")
	# Freeze on the grid and exercise the real HUD with sample mid-stint values.
	for tick in 24:
		await physics_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	panel.navigation.hide()
	main.session.status = main.session.Status.RUNNING
	main.player_state.tyre_conditions = PackedFloat64Array([0.684, 0.472, 0.726, 0.562])
	main.player_state.tyre_warmup_laps = main.player_state.TYRE_WARMUP_LAPS
	main.lap_timing.clock = 400.0
	for entry in main.lap_timing.entries:
		entry.previous = main.get_node("MileOval").to_local(entry.car.global_position)
		entry.armed = true
		entry.expected = 1 # Chicagoland's grid is just beyond start/finish.
		entry.laps = 12
		entry.car.speed_mps = 82.5
	var position := 0
	for entry in main.lap_timing.track_order():
		entry.started = 386.522 + position * 0.3
		position += 1
		entry.line_crossings = {12:entry.started}
		entry.last = 26.471
		entry.best = 26.125
	main._update_hud()
	main.get_node("DisplayCar/Cockpit")._process(0.0)
	main.get_node("DisplayCar/Cockpit").dashboard_view.get_child(0).refresh()
	for index in panel.pages.size():
		panel.select_page(index)
		if index == panel.Page.RELATIVE:
			# Sample one lapped car ahead and a leader approaching from behind.
			assert(panel.relative_rows.size() == 7 and panel.relative_rows[3].entry.car == main.player)
			panel.relative_rows[2].entry.laps -= 1
			panel.relative_rows[5].entry.laps += 1
			# Seed half a second at the same speed as the frozen cars.
			for trace in panel.relative.traces.values():
				trace.samples.push_front(Vector2(main.lap_timing.clock - 0.5, -41.25))
			panel.refresh()
		for unused in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/ui/black_box_%d.png" % index)
	panel.select_page(panel.Page.RELATIVE)
	panel._update_hover(Vector2(50, 25))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/ui/black_box_hover.png")
	quit()
