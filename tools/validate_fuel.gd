extends SceneTree
## Fuel regression: pit selection, consumption, range and final-stop service.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"player_telemetry":false,"ai_telemetry":false,"seed":1234})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	var car = main.player
	var state = car.player_state
	check(is_equal_approx(state.fuel_gal,35.0),"Practice begins with a full 35-gallon load")
	state.set_selected_fuel(-state.FUEL_STEP_GAL)
	check(is_equal_approx(state.selected_fuel_gal,30.0) and is_equal_approx(state.fuel_gal,30.0),"Pit fuel row selects 5-gallon steps")
	var light_mass: float = car.parameters.values.mass_kg+state.fuel_mass_kg()
	state.set_selected_fuel(state.FUEL_STEP_GAL)
	var full_mass: float = car.parameters.values.mass_kg+state.fuel_mass_kg()
	check(full_mass > light_mass and full_mass > 800.0,"Fuel load adds physical mass")
	state.set_engine_running(true)
	state.consume_distance(state.fuel_reference_lap_m*60.0)
	check(state.fuel_gal < .001,"Full tank covers exactly 60 nominal laps")
	state.configure_fuel(car.parameters.values,3.0)
	state.consume_distance(state.fuel_reference_lap_m)
	check(is_equal_approx(state.fuel_gal,3.0-35.0/60.0),"Small tank keeps the same per-lap consumption")
	main.session.session_type = main.session.SessionType.RACE
	main.session.status = main.session.Status.RUNNING
	state.pit_stall_state = state.StallState.NONE
	car.global_transform = state.stall_pose
	car.reset_dynamics()
	state._physics_process(.36)
	check(state.pit_stall_state == state.StallState.SERVICING and not state.engine_running,"Player race stop starts refuelling")
	check(state.service_duration_seconds >= state.TYRE_SERVICE_SECONDS,"Small refill includes tyre service and execution time")
	var sampled_duration: float = state.service_duration_seconds
	state._physics_process(sampled_duration-.01)
	check(state.pit_stall_state == state.StallState.SERVICING and is_equal_approx(state.service_remaining,.01) and not state.engine_running,"Player held until the last hundredth even if fuel delivery finished early")
	state._physics_process(.01)
	check(state.pit_stall_state == state.StallState.RELEASING and state.engine_running and is_equal_approx(state.fuel_gal,3.0),"Player released full after service")
	state.start_refuelling(11.5)
	check(is_equal_approx(state.service_duration_seconds,state.TYRE_SERVICE_SECONDS),"No fuel added still requires tyre service")
	state.pit_stall_state = state.StallState.NONE
	state.fuel_capacity_gal = 35
	state.fuel_gal = 0
	state.start_refuelling(11.5)
	check(is_equal_approx(state.service_duration_seconds,11.5),"Empty 35-gallon tank retains sampled full-delivery time")
	state.pit_stall_state = state.StallState.NONE
	state.fuel_gal = 5
	state.tyre_condition = .75
	var tyre_set: int = state.tyre_set_id
	state.start_refuelling(11.5,10,false)
	check(state.service_duration_seconds < state.TYRE_SERVICE_SECONDS,"Fuel-only short-fill is faster than changing tyres")
	state._physics_process(state.service_duration_seconds+.01)
	check(is_equal_approx(state.fuel_gal,10) and state.tyre_set_id == tyre_set,"Short-fill stops at target and preserves tyres")
	state.pit_stall_state = state.StallState.NONE
	state.start_refuelling(11.5,3,false)
	check(is_equal_approx(state.service_target_fuel,10),"Target below current fuel never drains tank")
	state.punctured = true
	state.start_refuelling(11.5,10,false)
	check(state.service_change_tyres and state.service_duration_seconds >= state.TYRE_SERVICE_SECONDS,"Puncture forces tyre replacement")
	state._physics_process(state.service_duration_seconds+.01)
	check(not state.punctured and state.tyre_set_id == tyre_set+1,"Emergency service repairs puncture")
	state.pit_stall_state = state.StallState.NONE
	main.session.race_laps = 100
	state.race_fuel_target_gal = -1
	state.adjust_race_fuel(-5)
	check(state.planned_race_fuel() == 30 and state.fuel_gal == 10,"Next-stop selection does not change live fuel")
	var box = main.get_node("HUD/BlackBox")
	box.select_page(3)
	box.race_service_controls.get_child(0).pressed.emit()
	check(state.planned_race_fuel() == 29,"F4 minus button reduces next-stop target")
	box.race_service_controls.get_child(1).pressed.emit()
	check(state.planned_race_fuel() == 30,"F4 plus button increases next-stop target")
	main.session.race_laps = 10
	var entry: Dictionary = main.lap_timing.entries[0]
	var line: Array = main.lap_timing.gates[0].point
	entry.merge({"laps":7,"armed":true,"expected":1,"previous":Vector3(line[0],line[1],line[2])},true)
	state.fuel_gal = 1.0
	state.fuel_burn_factor = .45
	var final_target: float = 5.0*state.fuel_per_lap_gal*main.track_data.circuit_length_m/state.fuel_reference_lap_m
	check(is_equal_approx(state.planned_race_fuel(),final_target),"Final stop budgets three green laps plus two reserve laps under yellow")
	box.refresh()
	check(box.race_service_controls.get_child(0).disabled and not box.race_tyres_button.disabled,"F4 shows automatic fuel and keeps tyre controls available")
	state._physics_process(.36)
	check(is_equal_approx(state.service_target_fuel,final_target),"Player stall starts service at the automatic target")
	state._physics_process(state.service_duration_seconds+.01)
	check(is_equal_approx(state.fuel_gal,final_target),"Player leaves with the target total fuel")
	main.free()
	validate_ai_final_stop()
	for failure in failures:
		push_error(failure)
	print("FUEL PASSED" if failures.is_empty() else "FUEL FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)

func validate_ai_final_stop() -> void:
	root.set_meta("roster_selection",{"session_mode":"race","race_laps":10,"file":"res://content/rosters/icr2_test/manifest.json","seed":1234,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.session.show_green()
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	var state = car.player_state
	var line: Array = main.lap_timing.gates[0].point
	main.lap_timing.entries[0].merge({"laps":8,"armed":true,"expected":1,"previous":Vector3(line[0],line[1],line[2])},true)
	# The AI is lapped. Its fuel budget follows the leader's checkered flag.
	main.lap_timing.entries[1].laps = 6
	state.fuel_gal = 1.0
	driver._begin_pit_entry()
	car.global_position = car.track.to_global(driver.route[-1])
	car.reset_dynamics()
	var lap_length := maxf(main.track_data.circuit_length_m,driver.race_length_m)
	var final_target: float = 4.0*state.fuel_per_lap_gal*lap_length/state.fuel_reference_lap_m
	check(driver._update_race_pits(),"AI stall arrival starts service")
	check(is_equal_approx(state.service_target_fuel,final_target),"Lapped AI takes two green laps plus two reserve laps")
	driver.elapsed = driver.service_started+driver.service_duration_seconds+.01
	driver._update_race_service()
	check(is_equal_approx(state.fuel_gal,final_target),"AI leaves with the target total fuel")
	main.free()
