extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection", {"session_mode":"race", "race_laps":100, "file":"res://content/rosters/icr2_test/manifest.json", "seed":1234,"player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var state = main.player_state
	var session = main.session
	var lap: float = state.TYRE_LIFE_M/100.0
	var player_rate: float = state.tyre_wear_rate
	check(state.tyre_condition == 1.0 and player_rate >= .85 and player_rate <= 1.15,"Player starts fresh with configured variation")
	state.configure_tyre_wear(main.active_seed ^ int("player".hash()))
	check(is_equal_approx(state.tyre_wear_rate,player_rate),"Player variation is repeatable")
	state.consume_distance(lap)
	check(state.tyre_condition == 1.0,"Formation does not wear tyres")
	session.status = session.Status.RUNNING
	state.engine_running = true
	state.is_in_pit_lane = false
	state.pit_stall_state = state.StallState.NONE
	state.consume_distance(lap*10)
	check(is_equal_approx(state.tyre_condition,1.0-.1*player_rate),"Player wear uses sampled multiplier")
	var condition: float = state.tyre_condition
	state.consume_tyre_distance(0)
	state.consume_tyre_distance(-lap)
	state.consume_tyre_distance(INF)
	state.is_in_pit_lane = true
	state.consume_tyre_distance(lap)
	state.is_in_pit_lane = false
	session.status = session.Status.FINISHED
	state.consume_tyre_distance(lap)
	session.status = session.Status.RUNNING
	check(is_equal_approx(state.tyre_condition,condition),"Invalid distance, pits and finished sessions do not wear tyres")
	session.session_type = session.SessionType.PRACTICE
	state.consume_tyre_distance(lap)
	check(is_equal_approx(state.tyre_condition,condition-.01*player_rate),"Practice consumes tyres at the race wear rate")
	check(state.tyre_grip_multiplier() < 1.0 and state.tyre_pace_penalty_s() > 0.0,"Practice wear affects handling and AI pace")
	condition = state.tyre_condition
	var panel = main.get_node("HUD/BlackBox")
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	panel.show()
	panel._unhandled_input(key)
	check(panel.active_page == 4 and panel.pages[4].visible,"F5 opens tyre page")
	check(absf(panel.tyre_bar.value-condition*100.0) <= panel.tyre_bar.step and panel.tyre_bar.visible,"Tyre bar shows remaining practice condition within display precision")
	check(not panel.fuel_values.has("Tyres"),"Fuel page no longer contains tyre indicator")
	state.park_in_stall()
	panel.refresh()
	check(state.tyre_condition == 1.0 and panel.tyre_bar.value == 100.0,"Practice pit arrival restores fresh tyres and display")
	state.request_departure()
	state.pit_stall_state = state.StallState.NONE
	condition = state.tyre_condition
	session.session_type = session.SessionType.QUALIFYING
	state.consume_tyre_distance(lap)
	check(is_equal_approx(state.tyre_condition,condition),"Qualifying does not wear tyres")
	check(state.tyre_grip_multiplier() == 1.0 and state.tyre_pace_penalty_s() == 0.0,"Qualifying handling unaffected")
	session.session_type = session.SessionType.RACE
	state.tyre_warmup_laps = state.TYRE_WARMUP_LAPS
	state.consume_tyre_distance(lap*200)
	check(state.tyre_condition == 0.0 and is_equal_approx(state.tyre_grip_multiplier(),state.WORN_TYRE_GRIP),"Wear and player grip have safe floors")
	state.start_refuelling(10.0)
	state._physics_process(state.service_duration_seconds-.01)
	check(state.tyre_condition == 0.0,"Tyres are not renewed before service completes")
	state._physics_process(.02)
	check(state.tyre_condition == 1.0 and state.pit_stall_state == state.StallState.RELEASING,"Player service restores tyres before release")
	check(state.tyre_warmup_laps == 0,"Player service fits cold tyres")
	check(is_equal_approx(state.tyre_wear_rate,player_rate),"Player retains variation through pit stops")
	var rates := []
	var rates_by_car := {}
	for car in main.ai_cars:
		var ai = car.player_state
		var driver = car.get_node("Driver")
		check(ai.tyre_wear_rate >= .85 and ai.tyre_wear_rate <= 1.15,"AI wear stays in range")
		rates.append(ai.tyre_wear_rate)
		rates_by_car[str(car.name)] = ai.tyre_wear_rate
		var seed_value: int = driver.ratings.get("variation_seed",0)
		var rate: float = ai.tyre_wear_rate
		ai.configure_tyre_wear(seed_value)
		check(is_equal_approx(ai.tyre_wear_rate,rate),"AI rate is reproducible")
		ai.engine_running = true
		ai.is_in_pit_lane = false
		ai.pit_stall_state = ai.StallState.NONE
		var fresh_target: float = driver.target_lap_s()
		ai.consume_tyre_distance(lap*60)
		check(is_equal_approx(ai.tyre_condition,1.0-.6*rate),"AI retains its sampled wear rate over a stint")
		check(is_equal_approx(driver.target_lap_s()-fresh_target,1.2*rate),"AI target pace declines with tyre wear independently of fuel")
		ai.start_refuelling(10.0)
		driver.service_started = driver.elapsed
		driver.service_duration_seconds = 10.0
		driver.elapsed += 9.0
		check(driver._update_race_service() and ai.tyre_condition < 1.0,"AI holds worn tyres during service")
		driver.elapsed += 1.0
		check(not driver._update_race_service() and ai.tyre_condition == 1.0,"AI service restores tyres")
		check(ai.tyre_warmup_laps == 0,"AI service fits cold tyres")
		check(is_equal_approx(ai.tyre_wear_rate,rate),"New tyres retain the car's long-run setup")
	check(rates.size() > 1 and not is_equal_approx(rates[0],rates[1]),"AI cars have different long-run setups")
	var config := ConfigFile.new()
	var test_path := "res://tmp/tyre_wear_test.cfg"
	DirAccess.make_dir_recursive_absolute("res://tmp")
	config.set_value("variation","enabled",false)
	config.set_value("variation","min_multiplier",0.4)
	config.set_value("variation","max_multiplier",0.6)
	check(config.save(test_path) == OK,"Write isolated debug configuration")
	for car in [main.player]+main.ai_cars:
		car.player_state.configure_tyre_wear(42,test_path)
		check(car.player_state.tyre_wear_rate == 1.0,"Disabled variation resets every car to baseline")
	config.set_value("variation","enabled",true)
	config.save(test_path)
	for seed_value in range(20):
		state.configure_tyre_wear(seed_value,test_path)
		check(state.tyre_wear_rate >= .4 and state.tyre_wear_rate <= .6,"Custom bounds are respected")
	config.set_value("variation","max_multiplier",0.4)
	config.save(test_path)
	state.configure_tyre_wear(42,test_path)
	check(is_equal_approx(state.tyre_wear_rate,.4),"Equal bounds give a fixed multiplier")
	config.set_value("variation","min_multiplier",-1.0)
	config.save(test_path)
	state.configure_tyre_wear(42,test_path)
	check(state.tyre_wear_rate == 1.0,"Invalid bounds fall back to baseline")
	DirAccess.remove_absolute(test_path)
	# Four-wheel wear, asymmetric grip, and integrated slip work.
	state.replace_tyres()
	state.tyre_wear_rate = 1.0
	state.engine_running = true
	state.is_in_pit_lane = false
	state.pit_stall_state = state.StallState.NONE
	state.consume_tyre_distance(lap,PackedFloat64Array([lap,lap*2,0,lap*3]))
	check(is_equal_approx(state.tyre_conditions[0],.99) and is_equal_approx(state.tyre_conditions[1],.98) and state.tyre_conditions[2] == 1.0 and is_equal_approx(state.tyre_conditions[3],.97),"Each corner consumes its own wear distance")
	check(state.tyre_grip_multiplier(3) < state.tyre_grip_multiplier(0),"Individual wear changes individual grip")
	var before: PackedFloat64Array = state.tyre_conditions.duplicate()
	state.consume_tyre_distance(lap,PackedFloat64Array([lap,INF,lap,lap]))
	check(state.tyre_conditions == before,"Invalid corner sample rejects whole update")
	state.tyre_condition = .5
	state.tyre_warmup_laps = state.TYRE_WARMUP_LAPS
	check(is_equal_approx(state.tyre_grip_multiplier(),.925),"Half-worn tyres retain 92.5 percent grip")
	state.tyre_condition = .2
	check(is_equal_approx(state.tyre_grip_multiplier(),.808),"Twenty percent remaining has noticeable grip loss")
	state.tyre_condition = 0
	check(is_equal_approx(state.tyre_grip_multiplier(),.70),"Exhausted tyres lose thirty percent grip")
	state.replace_tyres()
	check(state.tyre_conditions == PackedFloat64Array([1,1,1,1]),"Service replaces all four tyres")
	var sim = preload("res://game/vehicle/bicycle_model.gd").new()
	sim.configure(main.player.parameters.values.duplicate(true))
	var front: float = 4000.0*sim.p.front_weight_fraction
	var rear: float = 4000.0-front
	sim.wheel_loads = PackedFloat64Array([front,front,rear,rear])
	sim._accumulate_tyre_wear(1.0,Vector4.ONE*50,Vector4.ZERO,Vector4.ONE*50)
	for distance in sim.wheel_wear_distances:
		check(is_equal_approx(distance,50.0),"Static weight distribution gives equal rolling wear")
	sim.wheel_wear_distances.fill(0)
	sim.wheel_loads = PackedFloat64Array([front*.5,front*1.5,rear*.5,rear*1.5])
	sim.wheel_forces.fill(Vector2(0,-2000))
	sim._accumulate_tyre_wear(1.0,Vector4(50,50,50,50),Vector4.ZERO,Vector4(50,50,50,50))
	var rolling: PackedFloat64Array = sim.wheel_wear_distances.duplicate()
	check(is_equal_approx(rolling[1]/rolling[0],1.125/.875),"Outside load increases wear moderately rather than tripling it")
	sim.wheel_wear_distances.fill(0)
	sim._accumulate_tyre_wear(1.0,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	check(sim.wheel_wear_distances[1] > rolling[1] and is_equal_approx(sim.wheel_wear_distances[0],rolling[0]),"Lateral sliding adds wear only to sliding tyre")
	var sliding: PackedFloat64Array = sim.wheel_wear_distances.duplicate()
	sim.wheel_wear_distances.fill(0)
	for unused in range(10):
		sim._accumulate_tyre_wear(.1,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	for i in range(4):
		check(is_equal_approx(sim.wheel_wear_distances[i],sliding[i]),"Slip wear is independent of integration subdivision")
	for demand in [0.0,.9,1.0]:
		check(sim.tyre_slide_wear_multiplier(demand) == 1.0,"At/below peak keeps existing scrub wear")
	for sample in [Vector2(1.25,1.5),Vector2(1.5,3.0),Vector2(2.0,9.0),Vector2(100.0,9.0)]:
		check(is_equal_approx(sim.tyre_slide_wear_multiplier(sample.x),sample.y),"Progressive post-peak scrub multiplier "+str(sample))
	# Same forces and velocities isolate the effect from baseline wear.
	sim.wheel_demand.fill(1.0)
	sim.wheel_wear_distances.fill(0)
	sim._accumulate_tyre_wear(1,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	check(is_equal_approx(sim.wheel_wear_distances[1],sliding[1]),"Exactly at peak preserves previous wear")
	sim.wheel_demand[1] = 2.0
	sim.wheel_wear_distances.fill(0)
	sim._accumulate_tyre_wear(1,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	var post_peak: PackedFloat64Array = sim.wheel_wear_distances.duplicate()
	var slide_rolling: float = Vector2(50,5).length()*1.125
	check(is_equal_approx(post_peak[1]-slide_rolling,9*(sliding[1]-slide_rolling)),"Deep slide amplifies scrub ninefold, not rolling wear")
	check(is_equal_approx(post_peak[0],sliding[0]),"Slide penalty stays local to sliding tyre")
	sim.wheel_wear_distances.fill(0)
	for unused in range(100):
		sim._accumulate_tyre_wear(.01,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	check(is_equal_approx(sim.wheel_wear_distances[1],post_peak[1]),"Sustained slide accumulation is independent of tick subdivision")
	sim.wheel_wear_distances.fill(0)
	sim._accumulate_tyre_wear(.1,Vector4(50,50,50,50),Vector4(0,5,0,0),Vector4(50,50,50,50))
	check(is_equal_approx(sim.wheel_wear_distances[1]*10,post_peak[1]),"Brief excursion costs proportionately less than sustained slide")
	sim.wheel_demand.fill(0)
	sim.wheel_wear_distances.fill(0)
	sim.wheel_forces.fill(Vector2(1000,0))
	sim._accumulate_tyre_wear(1,Vector4.ZERO,Vector4.ZERO,Vector4(0,0,20,0))
	check(sim.wheel_wear_distances[2] > 0 and sim.wheel_wear_distances[0] == 0,"Stationary wheelspin wears only driven sliding contact")
	sim.wheel_loads.fill(0)
	sim.wheel_wear_distances.fill(0)
	sim._accumulate_tyre_wear(1,Vector4(50,50,50,50),Vector4(5,5,5,5),Vector4.ZERO)
	check(sim.wheel_wear_distances == PackedFloat64Array([0,0,0,0]),"Airborne tyres do not wear")
	sim.wheel_loads.fill(2000)
	sim.wheel_grip_scales[0] = .92
	sim._wheel_force(0,.1,.1,90000,1)
	sim._wheel_force(1,.1,.1,90000,1)
	check(sim.wheel_peaks[0] < sim.wheel_peaks[1],"Worn corner has lower force capacity")
	sim.advance(.01,0,0,0,0,0,9.81,false)
	check(sim.wheel_wear_distances == PackedFloat64Array([0,0,0,0]),"Advance clears stale wear samples and airborne integration produces none")
	# Exercise real tyre-curve demand, including falling force beyond the peak.
	sim.reset()
	sim.wheel_loads.fill(2000)
	sim._wheel_force(0,0,.1,90000,1)
	var peak_angle: float = .1/sim.wheel_demand[0]
	sim._wheel_force(0,0,peak_angle,90000,1)
	sim._accumulate_tyre_wear(1,Vector4(90,90,90,90),Vector4(90*tan(peak_angle),0,0,0),Vector4(90,90,90,90))
	var peak_wear: float = sim.wheel_wear_distances[0]
	var peak_force: float = sim.wheel_forces[0].length()
	sim.wheel_wear_distances.fill(0)
	sim._wheel_force(0,0,2*peak_angle,90000,1)
	sim._accumulate_tyre_wear(1,Vector4(90,90,90,90),Vector4(90*tan(2*peak_angle),0,0,0),Vector4(90,90,90,90))
	check(sim.wheel_forces[0].length() < peak_force,"Post-peak force falls in real tyre curve")
	check(sim.wheel_wear_distances[0] > peak_wear*2,"Real deep slide wears tyre over twice as fast despite falling force")
	print("SLIDE WEAR: demand 2 / peak total wear ratio = ",sim.wheel_wear_distances[0]/peak_wear)
	# Replay the recorded Indy contact totals through the new coefficients.
	# This extrapolates recorded driving to a full tank, not a new lap simulation.
	var stint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/indy_tyre_stint_2026_10_16.json"))
	for i in range(4):
		# The historical fixture uses a 25% reference load per wheel.
		var axle_share: float = sim.p.front_weight_fraction if i < 2 else 1.0-sim.p.front_weight_fraction
		var metres: float = lerpf(stint.plain_contact_m[i],stint.load_weighted_contact_m[i]/(2.0*axle_share),sim.TYRE_ROLLING_LOAD_SENSITIVITY)+sim.TYRE_SCRUB_WEAR_SCALE*stint.post_peak_scrub_equivalent_m[i]
		var full_tank_metres: float = metres*stint.first.fuel_gal/stint.fuel_used_gal
		var remaining: float = 1.0-full_tank_metres/state.TYRE_LIFE_M*1.15
		check(remaining > .15,"Recorded Indy driving lasts a full fuel stint even at fastest configured wear, wheel "+str(i))
	sim.reset()
	sim.u = 50
	sim.v = 5
	sim.front_omega = 50/sim.p.front_radius_m
	sim.rear_omega = 50/sim.p.rear_radius_m
	sim.advance(.01,0,0,0)
	check(sim.wheel_wear_distances[0] > 0 and sim.wheel_wear_distances[3] > 0,"Grounded simulation integrates wear through actual wheel contacts")
	panel.refresh()
	check(panel.tyre_rows.size() == 4 and panel.tyre_rows[0][1].text == "100.0%","F5 exposes individual tyre conditions")
	check_caution_wear(main,lap)
	main.free()
	root.set_meta("roster_selection", {"session_mode":"practice", "file":"res://content/rosters/icr2_test/manifest.json", "seed":1234,"player_telemetry":false,"ai_telemetry":false})
	var practice = load("res://game/main/main.tscn").instantiate()
	root.add_child(practice)
	check(is_equal_approx(practice.player_state.tyre_wear_rate,player_rate),"Practice initializes the same player variation for the same seed")
	for i in range(practice.ai_cars.size()):
		check(is_equal_approx(practice.ai_cars[i].player_state.tyre_wear_rate,rates_by_car[str(practice.ai_cars[i].name)]),"Practice initializes the same AI variation for the same seed")
	practice.free()
	for failure in failures:
		push_error(failure)
	print("TYRE WEAR PASSED" if failures.is_empty() else "TYRE WEAR FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)

func check_caution_wear(main, lap: float) -> void:
	var control = main.race_control
	var player = main.player_state
	var ai = main.ai_cars[0].player_state
	for state in [player,ai]:
		state.set_engine_running(true)
		state.is_in_pit_lane = false
		state.pit_stall_state = state.StallState.NONE
		state.tyre_condition = .5
		state.fuel_gal = 10.0
	var grip: float = player.tyre_grip_multiplier()
	var pace_penalty: float = ai.tyre_pace_penalty_s()
	check(control.call_caution("Tyre wear test"),"Race control calls a caution")
	var wheel_distances := PackedFloat64Array([lap,lap*2.0,lap,lap*2.0])
	for phase in [control.Phase.CLOSED,control.Phase.OPEN,control.Phase.WAVE_AROUND,control.Phase.ONE_TO_GREEN,control.Phase.RESTART]:
		control.phase = phase
		player.consume_distance(lap,wheel_distances)
		ai.consume_distance(lap)
	check(player.tyre_condition == .5 and ai.tyre_condition == .5,"Player and AI tyre wear pauses for every caution phase")
	check(player.tyre_grip_multiplier() == grip and ai.tyre_pace_penalty_s() == pace_penalty,"Worn tyre grip and AI pace penalties still apply under yellow")
	check(player.fuel_gal < 10.0 and ai.fuel_gal < 10.0,"Fuel is still consumed under yellow")
	control._restart()
	player.consume_distance(lap,wheel_distances)
	ai.consume_distance(lap)
	check(player.tyre_conditions[1] < player.tyre_conditions[0] and player.tyre_conditions[0] < .5 and ai.tyre_condition < .5,"Green resumes player per-wheel wear and AI wear from the saved condition")
