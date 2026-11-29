extends SceneTree
## Player-only fuel regression: pit selection, mass change, consumption and range.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"player_telemetry":false,"ai_telemetry":false})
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
	check(is_equal_approx(state.service_duration_seconds,state.TYRE_SERVICE_SECONDS),"Small refill is limited by concurrent tyre service")
	var sampled_duration: float = state.service_duration_seconds
	state._physics_process(sampled_duration-.01)
	check(state.pit_stall_state == state.StallState.SERVICING and state.fuel_gal < 3.0,"Player held for sampled service time")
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
	state.race_fuel_target_gal = -1
	state.adjust_race_fuel(-5)
	check(state.planned_race_fuel() == 30 and state.fuel_gal == 10,"Next-stop selection does not change live fuel")
	var box = main.get_node("HUD/BlackBox")
	box.select_page(2)
	box.race_service_controls.get_child(0).pressed.emit()
	check(state.planned_race_fuel() == 29,"F3 minus button reduces next-stop target")
	box.race_service_controls.get_child(1).pressed.emit()
	check(state.planned_race_fuel() == 30,"F3 plus button increases next-stop target")
	main.free()
	for failure in failures:
		push_error(failure)
	print("FUEL PASSED" if failures.is_empty() else "FUEL FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)
