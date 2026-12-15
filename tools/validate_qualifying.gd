extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)

func run() -> void:
	root.size = Vector2i(1280, 720)
	root.set_meta("roster_selection", {"session_mode": "qualifying", "seed": 42, "race_laps": 23, "max_fuel_capacity_gal": 3.0, "player_telemetry": false, "ai_telemetry": false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.set_physics_process(false)
	main.lap_timing.set_physics_process(false)
	main.session.finished.disconnect(main._on_session_finished)
	var control = main.qualifying_control
	control.set_physics_process(false)
	check(main.session.session_type == main.session.SessionType.QUALIFYING, "Qualifying type")
	main.session.advance(9999.0)
	check(main.session.status == main.session.Status.RUNNING, "Qualifying has no practice countdown")
	var original_order: Array = main.lap_timing.entries.map(func(result): return result.car)
	var drawn: Array = control.queue.map(func(result): return result.car)
	check(drawn != original_order, "Seeded draw shuffles entrants including player")
	check(control.running_order(main.lap_timing.entries, main.active_seed).map(func(result): return result.car) == drawn, "Same seed reproduces the draw")
	check(control.running_order(main.lap_timing.entries, main.active_seed+1).map(func(result): return result.car) != drawn, "Different seed changes the draw")
	var base_hz := Engine.physics_ticks_per_second
	var base_scale := Engine.time_scale
	for car in main.ai_cars:
		car.get_node("Driver").set_physics_process(false)
	while not control.is_active(main.player):
		check(not main.player_state.request_departure(), "Player cannot depart before their turn")
		var shortcut := InputEventKey.new()
		shortcut.pressed = true
		shortcut.keycode = KEY_F6
		control._unhandled_input(shortcut)
		check(not control.fast_forward, "F6 is reserved for tyre loads")
		shortcut.keycode = KEY_F7
		control._unhandled_input(shortcut)
		check(control.fast_forward and Engine.physics_ticks_per_second == base_hz*8 and Engine.time_scale == base_scale*8, "Fast forward preserves physics step size")
		finish_ai(main)
		await process_frame
		if not control.is_active(main.player): control.set_fast_forward(false)
	check(not control.fast_forward and Engine.time_scale == base_scale and Engine.physics_ticks_per_second == base_hz, "Player turn automatically restores normal speed")
	control.toggle_fast_forward()
	check(not control.fast_forward, "Cannot fast forward player attempt")
	check(control.speed_button.disabled, "Fast forward button disabled during player turn")
	main._update_hud()
	var hud = main.get_node("HUD/Panel")
	check(hud.display.attempt == "Out-lap" and hud.display.driver.driver == "Player" and not hud.notes.text.contains("F7"), "Qualifying HUD shows the player's run without fast forward")
	check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(control.speed_button.get_global_rect()), "Fast forward button fits screen")
	check(main.pace_car == null, "No pace car on solo track")
	check(main.player_state.fuel_gal < 10.0 and main.player_state.fuel_capacity_gal == 35.0, "Low load preserves full tank capacity")
	check(is_equal_approx(main.player_state.fuel_gal/main.player_state.fuel_per_lap_gal, 6.0), "Six lap fuel allowance on mile oval")
	var initial_fuel: float = main.player_state.fuel_gal
	main.player_state.set_selected_fuel(5.0)
	check(main.player_state.fuel_gal == initial_fuel, "Qualifying fuel locked")
	for car in main.ai_cars:
		check(car.process_mode == Node.PROCESS_MODE_DISABLED, "Inactive AI frozen")
		check(not car.player_state.request_departure(), "Waiting AI cannot leave stall")
	check(main.player_state.request_departure(), "Active player can depart")
	main.player.set_physics_process(false)
	# Use the actual gate sampler to drive all crossings, including the warm-up.
	var player_result: Dictionary = main.lap_timing.entries[0]
	var timing = main.lap_timing
	var race_ui = main.get_node("HUD/RaceUI")
	var graphics = main.get_node("HUD/TVTiming")
	var pole := {"qualifying_total": 39.0, "qualifying_splits": {0: [3.0], 1: [5.0]}}
	cross_gate(main, player_result, 0, 1.0)
	for lap in range(3):
		for gate in range(1, main.lap_timing.gates.size()):
			cross_gate(main, player_result, gate, 1.0+lap*20.0+gate*4.0)
			if gate == 1:
				timing.clock = 6.0 + lap*20.0
				var live: Dictionary = timing.live_lap(player_result, pole)
				check(live.elapsed == 5.0, "Qualifying clocks each running lap from start/finish")
				if lap == 0:
					check(live.split == 0 and not is_finite(live.leader_delta), "Warm-up has a clock without a qualifying comparison")
				else:
					check(live.leader_delta == (1.0 if lap == 1 else -1.0), "Qualifying compares the matching lap of the pole run")
					var incomplete := {"qualifying_total": 0.0, "qualifying_splits": pole.qualifying_splits}
					check(not is_finite(timing.live_lap(player_result, incomplete).leader_delta), "An incomplete run is no pole reference")
					check(live.best_delta == 0.0 if lap == 2 else not is_finite(live.best_delta), "Only the previous timed lap is a personal reference")
					race_ui._update_driving_panels()
					graphics._refresh()
					check(graphics.show_live_lap and graphics.lap_phase == "TIMED LAP %d / 2" % lap, "Qualifying graphics show the official lap number")
		cross_gate(main, player_result, 0, 21.0+lap*20.0)
		if lap == 0:
			check(player_result.qualifying_laps.is_empty(), "Complete warm-up excluded from qualifying")
		elif lap == 1:
			check(player_result.qualifying_laps.size() == 1 and player_result.qualifying_total == 0.0, "One lap cannot classify")
	check(player_result.qualifying_total == 40.0, "Two consecutive laps are summed")
	await process_frame
	check(not control.is_active(main.player), "Player is released only once")
	check(main.player.process_mode == Node.PROCESS_MODE_DISABLED, "Completed player frozen in garage")
	check(not main.player_state.request_departure(), "No second attempt")
	# Remaining entrants: complete, invalid and tied attempts.
	while not control.active_entry.is_empty():
		finish_ai(main)
		await process_frame
		if control.active_entry.is_empty(): break
	var expected: Array = []
	for result in main.lap_timing.standings():
		expected.append(main._car_id(result.car))
	check(expected[0] == "player", "Combined time ranks player on pole")
	check(expected[-1] == main._car_id(main.ai_cars[1]), "Incomplete run below all completed runs")
	check(expected[1] == main._car_id(control.queue.filter(func(result): return result.car != main.player and result.car != main.ai_cars[1])[0].car), "Equal totals retain drawn order")
	race_ui.open_page("timing")
	var panel = race_ui.get_node("Shell/Layout/Content/Pages/TimingPanel")
	panel.refresh()
	check(panel.column_count == 7 and panel.rows[4].text == "0:40.000", "Timing panel shows combined result")
	race_ui.close_shell()
	check(not main.player.driving_enabled, "Closing menu cannot re-enable completed player")
	check(Engine.time_scale == base_scale and Engine.physics_ticks_per_second == base_hz, "Session finish restores engine speed")
	main._return_to_weekend(true)
	for frame in range(8):
		await process_frame
	var menu = current_scene
	check(menu.current_screen == menu.Screen.WEEKEND, "Returns to weekend")
	check(menu.laps_select.value == 23 and menu.fuel_select.value == 3, "Settings preserved")
	check(root.get_meta("roster_selection").qualifying_grid == expected, "Qualifying classification saved")
	check(root.get_meta("roster_selection").qualifying_results[0].total == 40.0, "Combined result persisted")
	check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(menu.get_node("Center/WeekendMenu/Panel").get_global_rect()), "Results menu fits screen")
	menu._on_race_pressed()
	for frame in range(5):
		await process_frame
	main = current_scene
	var pit_monitor = main.get_node("PitMonitor")
	check(main.session.is_pre_race() and pit_monitor.focused, "Race opens in the pit stall after qualifying")
	pit_monitor.depart.pressed.emit()
	main.set_physics_process(false)
	for car in [main.player] + main.ai_cars:
		car.set_physics_process(false)
		if car.has_node("Driver"):
			car.get_node("Driver").set_physics_process(false)
	check(main.grid_ids == expected and main.player_grid_slot == 0, "Race uses qualifying grid including player pole")
	check(main.formation_leader == main.player, "Pole player leads formation")
	for entry in main.lap_timing.entries:
		check(entry.order == expected.find(main._car_id(entry.car)), "Initial race standings use grid")
		var slot: int = expected.find(main._car_id(entry.car))
		check(entry.car.global_position.distance_to(main.get_node("MileOval").to_global(main.track_data.grid_transform(slot).origin)) < 4, "Cars spawn in earned slots")
	var rolling_start = main.rolling_start
	var launch_position := Vector3(main.track_data.green_point.x + 1, 0, 125)
	if rolling_start != null:
		launch_position = rolling_start.circuit.sample_baked((rolling_start.zone_start + rolling_start.zone_end) * 0.5)
		main.player.speed_mps = main.track_data.pace_speed_kph / 3.6 + 2.0
	main.player.global_position = main.get_node("MileOval").to_global(launch_position)
	main.pace_car.clear_of_track = false
	main._physics_process(0.1)
	check(main.session.status == main.session.Status.FORMATION, "Player leader waits for pace car to clear")
	main.pace_car.clear_of_track = true
	main._physics_process(0.1)
	check(main.session.status == main.session.Status.RUNNING, "Player leader triggers green")
	if rolling_start != null:
		check(rolling_start.has_released(main.player), "Rolling start releases the pole player")
	else:
		for car in main.ai_cars:
			check(car.get_node("Driver").mode == 2, "Green releases AI")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("QUALIFYING CHECK PASSED: seeded running order, fast forward, player speed restoration, solo queue, fuel, timing, results and race grid.")
	quit(0 if failures.is_empty() else 1)

func cross_gate(main: Node, entry: Dictionary, gate_index: int, at: float) -> void:
	var gate: Dictionary = main.lap_timing.gates[gate_index]
	var center := Vector3(gate.point[0], gate.point[1], gate.point[2])
	var normal := Vector3(gate.normal[0], gate.normal[1], gate.normal[2])
	entry.previous = center-normal
	main.lap_timing.sample(entry, center+normal, at-0.1, at+0.1)

func finish_ai(main: Node) -> void:
	var control = main.qualifying_control
	var current: Dictionary = control.active_entry
	if current.car == main.ai_cars[1]:
		current.laps = 2
		control._on_lap_completed(current, 19.0)
		main.lap_timing.invalidate(current.car)
		check(current.qualifying_total == 0.0, "Invalid second lap produces no time")
	else:
		for lap in range(1,4):
			current.laps = lap
			control._on_lap_completed(current, (19.0 if lap == 2 else 23.0) if current.car == main.ai_cars[0] else 21.0)
		check(current.qualifying_total == 42.0, "Warm-up excluded from AI total")
