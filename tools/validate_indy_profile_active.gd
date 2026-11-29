extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	var track_id := "phoenix" if "--phoenix" in OS.get_cmdline_user_args() else "indianapolis"
	root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var driver = main.get_node("AI_Fisher/Driver")
	check(not get_nodes_in_group("profile_ai_drivers").is_empty(),"Track must register shared AI drivers")
	for other in get_nodes_in_group("profile_ai_drivers"):
		check(other.ai_max_dirty_air_speed_loss == .03,"Shared planner retains track dirty-air loss")
		check(other.racecraft.reconsider_inside_exit,"Shared planner reconsiders failed inside passes")
		check(other.racecraft.inside_return_blend_distance_m == (110.0 if track_id == "phoenix" else 220.0),"Track-specific return distance must load")
		check(other.get_profile_planner_status().mode == "active","Track must start with the shared planner")
		check(other.profile_planner.log_file == null,"Default active planner must not open diagnostic traces")
		check(other.simulation_hz() == 60 and other.speed_plan_hz == 30 and other.steering_plan_hz == 30 and not other.planning_full_rate_safety,"Track must use the shared strict hybrid cadence")
		check(other.car.ai_draft_scale == 1.5 and not other.racecraft.draft_line_seeking_enabled,"Track must use shared draft settings")
	# Track overrides and reconfiguration must not leak settings between tracks.
	var tuning_probe = preload("res://game/ai/racecraft.gd").new()
	tuning_probe._load_tuning({"draft_line_seeking_enabled":true,"reconsider_inside_exit":false,"inside_return_blend_distance_m":135.0,"tow_pull_out_anticipation_m":1.0})
	check(tuning_probe.draft_line_seeking_enabled and not tuning_probe.reconsider_inside_exit and tuning_probe.inside_return_blend_distance_m == 135.0 and tuning_probe.tow_pull_out_anticipation_m == 1.0,"Track behaviour overrides must load")
	tuning_probe._load_tuning({})
	check(not tuning_probe.draft_line_seeking_enabled and tuning_probe.reconsider_inside_exit and tuning_probe.inside_return_blend_distance_m == 220.0 and tuning_probe.tow_pull_out_anticipation_m == .5,"Reconfiguration must restore shared behaviour defaults")
	var fixture = load("res://tools/validate_racecraft.gd").new()
	driver.car.player_state.request_departure()
	driver.car_ghost = false
	driver.rivals.assign([driver.car])
	driver.racecraft.launch_weight = 0
	driver.racecraft.green_launch_lane_hold_remaining_s = 0
	var found := false
	for at in range(0,driver.race.size(),80):
		fixture.place(driver.car,driver.race_distances[at],0,75 if track_id == "phoenix" else 95)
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
	var current_planner = driver.profile_planner
	check(not driver.set_profile_planner_mode("off"),"Retired legacy mode must be rejected")
	check(not driver.set_profile_planner_mode("shadow"),"Retired shadow comparison must be rejected")
	check(driver.profile_planner == current_planner and driver.get_profile_planner_status().mode == "active","Retired mode requests must preserve the active planner")
	check(not root.has_node("ProfilePlannerControl"),"Comparison shortcuts must no longer be installed")
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("SHARED PROFILE ACTIVE PASSED (%s):" % track_id + " live lane handoff, real policy, blocked cached choice, permanent active policy and retired comparison rejection." if failures.is_empty() else "SHARED PROFILE ACTIVE FAILED")
	quit(0 if failures.is_empty() else 1)
