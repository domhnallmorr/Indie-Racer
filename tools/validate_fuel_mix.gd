extends SceneTree
## Race mixtures, power, F4 controls and end-of-race strategy.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func run() -> void:
	if "--live" in OS.get_cmdline_user_args():
		await drive_stint()
	else:
		await check_race()
	for failure in failures:
		push_error(failure)
	print("FUEL MIX PASSED" if failures.is_empty() else "FUEL MIX FAILED")
	quit(0 if failures.is_empty() else 1)

func drive_stint() -> void:
	Engine.physics_ticks_per_second = 600
	Engine.time_scale = 10
	root.set_meta("roster_selection",{"session_mode":"race","race_laps":10,
		"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off",
		"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.player.set_physics_process(false)
	main.player.global_position += Vector3.UP*100.0
	main.session.checkered_flag.connect(main.player.player_state.park_after_race)
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	driver.race_plan.willing_to_save = true
	var state = car.player_state
	var entry: Dictionary = main.race_control.timing_entries[car]
	var started := false
	var choices := []
	for tick in range(30000):
		await physics_frame
		if not started and entry.armed and main.session.status == main.session.Status.RUNNING:
			state.fuel_gal = 9.65*driver.race_plan._lap_burn(driver)
			driver.race_plan.mix_lap = -1
			started = true
		if started and (choices.is_empty() or choices.back() != state.fuel_mix):
			choices.append(state.fuel_mix)
		if entry.has("checkered_time"):
			break
	print("Mile Oval mixes ",choices," laps ",entry.laps," stops ",driver.completed_fuel_stops," fuel ",state.fuel_gal)
	check(entry.has("checkered_time") and entry.laps == 10 and state.fuel_gal > 0.0,"Finish ten laps on 9.65 nominal laps of fuel")
	check(driver.completed_fuel_stops == 0 and choices == [0,2,1,0],"Avoid the splash and progressively restore power")
	main.free()

func check_race() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":"race","race_laps":100,
		"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off",
		"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	for vehicle in [main.player,main.ai_cars[0]]:
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.player_state.set_engine_running(true)
	await check_player(main)
	check_strategy(main)
	main.free()

func check_player(main) -> void:
	var player = main.player
	var state = player.player_state
	var panel = main.get_node("HUD/BlackBox")
	panel.show()
	panel.select_page(3)
	var normal: float = state.fuel_per_lap_gal
	var speeds := []
	for mix in range(3):
		state.adjust_fuel_mix(mix-state.fuel_mix)
		var before: float = state.fuel_gal
		state.consume_distance(state.fuel_reference_lap_m)
		check(is_equal_approx(before-state.fuel_gal,normal*[1.0,.97,.93][mix]),"Green burn at mix %d" % mix)
		var model = player.Model.new()
		model.configure(player.parameters.values)
		model.fuel_power_scale = state.fuel_power_scale()
		for tick in range(1200):
			model.advance(1.0/120,1,0,0)
		speeds.append(model.u*3.6)
	print("Player speed after 10 s at full throttle (km/h) ",speeds)
	check(speeds[0] > speeds[1] and speeds[1] > speeds[2],"Player straight-line power loss")
	state.fuel_gal = normal*9.3
	panel.refresh()
	await process_frame
	await process_frame
	check(panel.fuel_values["Est. laps left"].text == "10.0" and "Extra Lean" in panel.mix_label.text,"F4 green range")
	print("F4 size ",panel.size," footer clearance ",panel.footer.global_position.y-panel.race_service_controls.get_global_rect().end.y)
	check(panel.race_service_controls.get_global_rect().end.y <= panel.footer.global_position.y,"F4 controls fit above footer")
	check(panel.size.x <= 441,"F4 fits cockpit width")
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_COMMA
	panel._unhandled_input(event)
	check(state.fuel_mix == state.FuelMix.LEAN,"Keyboard richens the mix")
	player.wheel_input.enabled.set_pressed_no_signal(true)
	player.wheel_input.apply_button("fuel_leaner")
	check(state.fuel_mix == state.FuelMix.EXTRA_LEAN,"Wheel selects Extra Lean")
	var cockpit = player.get_node("Cockpit")
	var dial = cockpit.fuel_mix_dial
	cockpit._process(.25)
	check(is_equal_approx(dial.rotation_degrees.z,-60.0),"Dial turns clockwise to Extra Lean")
	state.fuel_burn_factor = .45
	var before: float = state.fuel_gal
	state.consume_distance(state.fuel_reference_lap_m)
	check(is_equal_approx(before-state.fuel_gal,.45*normal) and state.fuel_power_scale() == 1.0,"Yellow suspends saving")
	state.fuel_burn_factor = 1.0
	state.is_in_pit_lane = true
	check(state.active_fuel_mix() == 0,"Pit lane suspends saving")
	cockpit._process(.25)
	check(is_equal_approx(dial.rotation_degrees.z,-60.0),"Dial retains the selection in pit lane")
	state.is_in_pit_lane = false
	check(state.active_fuel_mix() == 2,"Selected mix resumes on track")
	state.adjust_fuel_mix(-5)
	check(state.fuel_mix == 0 and state.fuel_per_lap_gal == normal,"Normal restores baseline")
	panel.hide()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for mix in [1,2,0]:
		var angle := deg_to_rad(60.0*(mix-1))
		var mark := Vector3(sin(angle),cos(angle),0)*.0136
		click.position = cockpit.camera.unproject_position(dial.get_parent().to_global(mark))
		cockpit._unhandled_input(click)
		cockpit._process(.25)
		check(state.fuel_mix == mix and is_equal_approx(dial.rotation.z,-angle),"Click selects dial setting %d" % mix)
	check(not panel.visible,"Dial leaves hidden HUD off")
	panel.show()

func check_strategy(main) -> void:
	var car = main.ai_cars[0]
	var state = car.player_state
	var driver = car.get_node("Driver")
	var plan = driver.race_plan
	var burn: float = plan._lap_burn(driver)
	var fixture = preload("res://tools/validate_racecraft.gd").new()
	var straight: int = driver.tow_straight_weights.find(1.0)
	fixture.place(car,driver.race_distances[straight],0,90)
	fixture.free()
	var normal: float = driver._planned_speed()
	var acceleration: float = car.available_acceleration(85.0,0.0)
	state.adjust_fuel_mix(2)
	var lean: float = driver._planned_speed()
	check(lean < normal and car.available_acceleration(85.0,0.0) < acceleration,"AI power and straight speed")
	car.slipstream_speed_fraction = .02
	check(driver._planned_speed() > lean and car.available_acceleration(85.0,.1) > acceleration,"Tow can offset saving")
	state.adjust_fuel_mix(-2)
	var sample = preload("res://game/race/ai_race_plan.gd").new()
	var baseline: float = state.fuel_per_lap_gal
	var willing := 0
	state.fuel_gal = 9.6*burn
	for seed_value in range(1000):
		sample.configure(driver,seed_value)
		# Give every draw the same achievable shortfall.
		state.fuel_per_lap_gal = baseline
		var choice: int = sample._choose_mix(driver,10.0)
		if choice != 0:
			willing += 1
		check(sample._choose_mix(driver,10.0) == choice,"Reassessment preserves the driver's decision")
	print("Fuel saving draws ",willing,"/1000")
	check(willing >= 250 and willing <= 350,"Approximately 30% accept fuel saving")
	plan.willing_to_save = true
	state.fuel_gal = 10.1*burn
	check(plan._choose_mix(driver,10.0) == 0,"No need to save")
	state.fuel_gal = 9.9*burn
	check(plan._choose_mix(driver,10.0) == 1,"Lean is sufficient")
	state.fuel_gal = 9.6*burn
	check(plan._choose_mix(driver,10.0) == 2,"Extra Lean avoids a splash")
	state.fuel_gal = 9.0*burn
	check(plan._choose_mix(driver,10.0) == 0,"Unreachable finish requires a stop")
	driver.index = driver.pit_entry_index
	var reach: float = plan._range_laps(driver,0,2,0.0)
	check(plan._choose_mix(driver,reach+1.0) == 1,"Plan across two scheduled fills")
	check(plan._choose_mix(driver,reach+15.0) == 0,"No speculative saving early in race")
	state.fuel_gal = driver.pit_fuel_trigger_gal-.04*burn
	check(main.race_control.should_pit(driver),"Normal stop is due")
	state.adjust_fuel_mix(2)
	check(not main.race_control.should_pit(driver),"Extra Lean can safely stretch another lap")
	state.punctured = true
	check(main.race_control.should_pit(driver),"Puncture still requires a stop")
