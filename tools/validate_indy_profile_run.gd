extends SceneTree
## Live forecast arbitration, current safety vetoes, commitment and F9 rollback.
var failures: Array[String] = []
const NativeAi = preload("res://game/ai/native_ai.gd")
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.get_node("AI_Fisher")
	var leader = main.get_node("AI_Boat")
	var blocker = main.get_node("AI_Dare")
	var driver = car.get_node("Driver")
	var rival = leader.get_node("Driver")
	var craft = driver.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for vehicle in [car,leader,blocker]:
		resetter.reset(vehicle)
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.player_state.fuel_gal = 19.43
		vehicle.player_state.tyre_condition = 1
		vehicle.player_state.tyre_warmup_laps = vehicle.player_state.TYRE_WARMUP_LAPS
		vehicle.get_node("Driver").car_ghost = false
		vehicle.get_node("Driver").performance.enabled = false
	driver.rivals.assign([car,leader])
	driver.pace_scale = .99
	rival.pace_scale = .98
	var start: float = fposmod(driver.race_distances[1620]+2338.474,driver.race_length_m)
	var gap := 17.194
	fixture.place(car,start,0,361.665/3.6)
	fixture.place(leader,start+gap,0,357.699/3.6)
	car.slipstream_strength = .943
	car.slipstream_drag_reduction = .943*.09
	car.slipstream_speed_fraction = pow(1.0-car.slipstream_drag_reduction,-1.0/3.0)-1.0
	driver.requested_speed = 115
	rival.requested_speed = leader.speed_mps+2
	craft.own = craft.coordinates(driver,car)
	craft.nearby.assign([{"car":leader,"gap":gap,"lateral":craft.coordinates(driver,leader).y}])
	craft.state = "drafting"
	craft.draft_leader = leader
	check(driver.set_profile_planner_mode("active","res://tmp/indy_run_validation"),"Active planner must configure")
	var observer = driver.profile_planner
	observer.control_elapsed = 0
	# A stale static preference to leave the wake cannot overrule a live build.
	observer.last_decision = {"valid":true,"chosen_lane":1.0,"reason":"lowest_predicted_time"}
	var before := [car.speed_mps,car.global_transform,craft.opponent,craft.tow_run_car,craft.committed_s,craft.attempts]
	var forecast: Dictionary = observer.run_planner.evaluate(driver,craft.nearby[0],0)
	check(forecast.action == "abandon","A proposal that reaches overlap but cannot forecast full clearance must not trigger an extra pullout")
	check(before == [car.speed_mps,car.global_transform,craft.opponent,craft.tow_run_car,craft.committed_s,craft.attempts],"Evaluating actions must not change physical/encounter state")
	driver.groove_speed.begin_planning()
	var overlap: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,gap,2.5)
	var full: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,gap,2.5,forecast.goal_gap_m)
	check(overlap.viable and not full.viable,"Cached forecasts must distinguish overlap from full clearance")
	driver.groove_speed.end_planning()
	check(not observer.run_actions_enabled,"Extra run control must default to observation until its race-quality results improve")
	observer.run_actions_enabled = true # Explicit per-instance opt-in for control validation.
	craft.tow_run_car = leader
	craft.tow_run_lane = -1
	craft.passing_wait_reason = "building_run"
	observer.last_decision.chosen_lane = 0
	check(observer.active_choice(driver,0,.01) == 0 and craft.tow_run_car == leader,"Abandoning an extra proposal must preserve a checked legacy tow build")
	craft.tow_run_car = null
	craft.tow_run_lane = NAN
	craft.passing_wait_reason = ""
	# A stronger measured run needs another second in the wake to clear fully.
	car.speed_mps = 104
	leader.speed_mps = 98
	rival.requested_speed = 100
	craft.nearby[0].gap = 28
	forecast = observer.run_planner.evaluate(driver,craft.nearby[0],0)
	check(forecast.action == "build_tow" and forecast.hold_s > 0 and forecast.goal_gap_m < -6,"A useful tow build must forecast full car clearance: "+str(forecast))
	observer.run_elapsed = 1
	observer.last_decision.chosen_lane = 1
	check(observer.active_choice(driver,0,.01) == 0 and craft.tow_run_car == leader and observer.last_outcome.reason == "run_build_tow","A viable build must retain the tow despite a different static lane")
	var build_lane: float = craft.tow_run_lane
	# Close the escape between 2 Hz forecasts. It must lose its permission now.
	blocker.speed_mps = car.speed_mps
	craft.nearby.append({"car":blocker,"gap":-craft.alongside_gap_m-.1,"lateral":craft.lane_lateral(driver,build_lane,0)})
	var blocked: float = observer.active_choice(driver,0,.01)
	check(blocked == 0 and craft.tow_run_car == null and observer.last_outcome.reason == "run_escape_veto","A newly occupied escape must cancel a cached build immediately: "+str(observer.last_outcome))
	craft.nearby.pop_back()
	observer.run_elapsed = 1
	observer.active_choice(driver,0,.01)
	check(craft.tow_run_car == leader,"A clear, viable escape can prepare again")
	rival.requested_speed = leader.speed_mps-2
	check(not craft._tow_run_guard_allowed(driver,craft.nearby[0]),"A braking leader must restore the strict guard immediately")
	rival.requested_speed = leader.speed_mps+2
	# No speed/tow advantage: staying in the queue is a valid third action.
	car.speed_mps = 94
	car.slipstream_drag_reduction = 0
	car.slipstream_speed_fraction = 0
	driver.pace_scale = .90
	rival.pace_scale = 1.06
	craft.tow_run_car = null # Production clears this before each traffic update.
	craft.tow_run_lane = NAN
	craft.passing_wait_reason = ""
	observer.last_decision.chosen_lane = 0
	observer.run_elapsed = 1
	check(observer.active_choice(driver,0,.01) == 0 and observer.run_decision.action == "abandon" and craft.tow_run_car == null,"An unproductive run must abandon the proposal and retain following")
	# A measured strong run should become a real pass, counted once.
	driver.pace_scale = 1.06
	rival.pace_scale = .90
	car.speed_mps = 105
	leader.speed_mps = 94
	rival.requested_speed = 96
	craft.nearby[0].gap = 22
	observer.run_elapsed = 1
	var attempts: int = craft.attempts
	var selected: float = observer.active_choice(driver,0,.01)
	check(selected == -1 and craft.opponent == leader and craft.attempts == attempts+1 and observer.last_outcome.reason == "run_pull_now","An earned viable run must start one real passing attempt")
	craft.target_lane = selected
	craft.committed_s = 1.3
	craft.no_progress_s = .4
	observer.last_decision.chosen_lane = 0
	check(observer.active_choice(driver,selected,.01) == selected and craft.attempts == attempts+1 and craft.committed_s == 1.3 and craft.no_progress_s == .4,"A static return preference must preserve an accepted attack and its timers")
	# Phase holds still dominate a cached action.
	craft.corner_id = "test_corner"
	check(observer.active_choice(driver,0,.01) == 0 and observer.last_outcome.reason == "phase_or_corner_hold","A corner commitment must dominate the run policy")
	craft.corner_id = ""
	var path: String = observer.log_path
	driver.set_profile_planner_mode("off")
	check(driver.profile_planner == null and driver.profile_planner_choice(.25,.1) == .25,"Rollback must remove run arbitration with the profile planner")
	var header = JSON.parse_string(FileAccess.get_file_as_string(path).get_slice("\n",0))
	check(header.schema_version == 3 and header.policy == "profile_time_with_live_run_v2","Active logs must identify the live run policy")
	check(not header.run_actions_enabled,"Header must identify the default observation-only run configuration")
	check(NativeAi.failures == 0,"Both forecast goals must match the numerical oracle")
	print("INDY PROFILE RUN NATIVE ",JSON.stringify(NativeAi.report()))
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY PROFILE RUN PASSED: build/pull/abandon, forecast purity, current escape/braking vetoes, commitment, phase holds, logging and rollback." if failures.is_empty() else "INDY PROFILE RUN FAILED")
	quit(0 if failures.is_empty() else 1)
