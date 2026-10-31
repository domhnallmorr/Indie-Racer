extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var driver = main.get_node("AI_Fisher/Driver")
	for other in get_nodes_in_group("indy_profile_drivers"):
		check(other.get_profile_planner_status().mode == "active","Indy must start with the updated planner")
		check(other.profile_planner.log_file == null,"Default active planner must not open diagnostic traces")
		check(other.simulation_hz() == 60 and other.speed_plan_hz == 30 and other.steering_plan_hz == 30 and not other.planning_full_rate_safety,"Normal Indy startup must use the measured strict hybrid")
		check(other.car.ai_draft_scale == 1.5 and not other.racecraft.draft_line_seeking_enabled,"Normal Indy startup must retain current draft settings")
		check(not other.profile_planner.run_actions_enabled,"Separate run-action control remains opt-in")
	var fixture = load("res://tools/validate_racecraft.gd").new()
	driver.car.player_state.request_departure()
	driver.car_ghost = false
	driver.rivals.assign([driver.car])
	driver.racecraft.launch_weight = 0
	driver.racecraft.green_launch_lane_hold_remaining_s = 0
	var found := false
	for at in range(0,driver.race.size(),80):
		fixture.place(driver.car,driver.race_distances[at],0,95)
		driver.racecraft.update(driver,1.0/60)
		if driver.racecraft.corner_id.is_empty() and driver.racecraft._lane_change_fits_before_corner(driver,-1):
			found = true
			break
	check(found,"Must find a clear straight for the active handoff")
	check(driver.set_profile_planner_mode("active","res://tmp/indy_active_validation"),"Active mode must configure")
	var observer = driver.profile_planner
	if observer != null:
		# Isolate the handoff from policy weights: a valid selected direction
		# must reach the real clearance, blending and path-following machinery.
		observer.control_elapsed = 0
		observer.last_decision = {"valid":true,"chosen_lane":-1.0,"reason":"lowest_predicted_time"}
		driver.racecraft.update(driver,1.0/60)
		check(driver.racecraft.target_lane == -1.0 and driver.racecraft.lane < 0,"Active choice must move the real lane blend")
		observer.observe(driver,1.0)
		check(observer.evaluation_count > 0 and observer.last_decision.valid,"Real policy must evaluate actual profiles in active mode")
		# An occupied destination must override even a cached planner choice.
		var blocker = main.get_node("AI_Boat")
		driver.racecraft.nearby.assign([{"car":blocker,"gap":0.0,"lateral":driver.racecraft._lane_lateral(driver,1,0)}])
		observer.control_elapsed = 0
		observer.last_decision = {"valid":true,"chosen_lane":1.0,"reason":"lowest_predicted_time"}
		check(observer.active_choice(driver,0,0.01) == 0,"Cached active choice must not cross occupied traffic")
	check(driver.set_profile_planner_mode("off") and driver.profile_planner == null,"Runtime rollback must release active planner")
	check(driver.profile_planner_choice(.3,.1) == .3,"Off must pass legacy choices through exactly")
	var control = root.get_node("ProfilePlannerControl")
	# Start from a uniform legacy field before checking the two-way F9 switch.
	for other in get_nodes_in_group("indy_profile_drivers"): other.set_profile_planner_mode("off")
	var event := InputEventKey.new()
	event.keycode = KEY_F9
	event.pressed = true
	control._input(event)
	check(driver.get_profile_planner_status().mode == "active","F9 must enable active field mode: "+str(driver.get_profile_planner_status()))
	control._input(event)
	for other in get_nodes_in_group("indy_profile_drivers"):
		check(other.get_profile_planner_status().mode == "off","F9 rollback must switch every car off")
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY PROFILE ACTIVE PASSED: live lane handoff, real policy, blocked cached choice, field F9 toggle and rollback." if failures.is_empty() else "INDY PROFILE ACTIVE FAILED")
	quit(0 if failures.is_empty() else 1)
