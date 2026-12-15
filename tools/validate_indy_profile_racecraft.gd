extends SceneTree
## Actual Indianapolis inputs: commitment, following guard and approach admission.
var failures: Array[String] = []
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
	var rear = main.get_node("AI_Dare")
	var driver = car.get_node("Driver")
	# Isolate the ordinary approach gate before attaching the active planner.
	driver._close_profile_planner()
	var rival = leader.get_node("Driver")
	var craft = driver.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var entry: int = craft.next_corner_indices[760]
	for vehicle in [car,leader,rear]:
		vehicle.player_state.request_departure()
		vehicle.get_node("Driver").car_ghost = false
	fixture.place(car,driver.race_distances[entry]-350,0,110)
	fixture.place(leader,driver.race_distances[entry]-330,0,90)
	driver.requested_speed = 110
	rival.requested_speed = 90
	craft.own = craft.coordinates(driver,car)
	craft.nearby.assign([{"car":leader,"gap":20.0,"lateral":craft.own.y}])
	craft.corner_id = ""
	craft.lane = 0
	craft.target_lane = 0
	craft.launch_weight = 0
	craft.green_launch_lane_hold_remaining_s = 0
	check(craft._outside_corner_approach(driver),"Fixture must be inside the existing six-second approach zone")
	check(not craft._lane_change_fits_before_corner(driver,1),"Existing planner keeps its original approach gate")
	check(driver.set_profile_planner_mode("active"),"Active mode must configure")
	var observer = driver.profile_planner
	if observer != null:
		check(observer.outside_approach_allowed(driver),"Earned closing speed with blend/clearance/settle room may finish before entry")
		craft.launch_weight = 1
		check(not observer.outside_approach_allowed(driver),"Launch holds must not gain an approach exception")
		craft.launch_weight = 0
		check(craft._lane_change_fits_before_corner(driver,1),"Qualified active move must reach the normal geometry gate")
		car.speed_mps = 91
		check(not observer.outside_approach_allowed(driver),"Requested pace cannot substitute for actual closing speed")
		car.speed_mps = 110
		rival.requested_speed = 80
		check(not observer.outside_approach_allowed(driver),"A braking leader must deny the extra approach permission")
		rival.requested_speed = 90
		check(not observer.outside_approach_allowed(driver,3),"A delayed pullout must include its wait in the completion budget")
		craft.corner_id = "turn_test"
		check(not observer.outside_approach_allowed(driver),"Permission must not start a new mid-corner pass")
		craft.corner_id = ""
		rear.speed_mps = 110
		craft.nearby.append({"car":rear,"gap":-1.0,"lateral":craft._lane_lateral(driver,1,0)})
		observer.control_elapsed = 0
		observer.last_decision = {"valid":true,"chosen_lane":1.0,"reason":"lowest_predicted_time"}
		check(observer.active_choice(driver,0,.01) == 0 and observer.last_outcome.reason in ["current_clearance_veto","phase_or_corner_hold"],"Approach permission cannot bypass an occupied destination")
		craft.nearby.pop_back()
		craft.lane = -1
		craft.target_lane = -1
		craft.opponent = leader
		craft.committed_s = 2.5
		craft.no_progress_s = 1.2
		craft.losing_attempt_s = .3
		craft.stalled_attempt_s = .4
		craft.best_opponent_gap = 10
		var attempts: int = craft.attempts
		observer.control_elapsed = 0
		observer.last_decision = {"valid":true,"chosen_lane":-1.0,"reason":"lowest_predicted_time"}
		check(observer.active_choice(driver,0,.01) == -1,"Existing accepted lane should continue despite a different legacy recommendation")
		var history := [craft.committed_s,craft.no_progress_s,craft.losing_attempt_s,craft.stalled_attempt_s,craft.best_opponent_gap,craft.attempts]
		check(history == [2.5,1.2,.3,.4,10.0,attempts],"Continuing an accepted pass must preserve all timers/progress/attempt counts: "+str(history)+" "+str(observer.last_outcome))
		observer.control_elapsed = 0
		observer.last_decision = {"valid":true,"chosen_lane":0.0,"reason":"lowest_predicted_time"}
		check(observer.active_choice(driver,-1,.01) == -1 and craft.opponent == leader,"A cached return must not cancel a gaining attack")
		craft.lane = 0
		craft.target_lane = 0
		car.speed_mps = leader.speed_mps
		craft.begin_pass(leader,20)
		observer.control_elapsed = 0
		check(observer.active_choice(driver,-1,.01) == -1 and craft.opponent == leader,"A stale RACE score must not undo the initial pull-out")
		check(craft.stalled_attempt_s == 0 and craft.attempts == attempts+1,"New attack must reset old stall time and count once")
		craft.lane = 0
		craft.target_lane = 0
		craft.opponent = null
		craft.green_launch_guard_remaining_s = 0
		craft.green_launch_acceleration_remaining_s = 0
		craft.green_launch_row_delay_remaining_s = 0
		craft.yielding_car = null
		craft.tow_run_car = null
		craft.tow_run_lane = NAN
		car.speed_mps = 90
		craft.nearby[0].gap = craft.collision_guard_gap_m
		var at_margin: float = craft.traffic_speed(driver,95)
		check(is_equal_approx(at_margin,90),"Equal-speed following at the existing9m margin must match leader pace")
		craft.nearby[0].gap = craft.collision_guard_gap_m-1
		check(craft.traffic_speed(driver,95) < at_margin,"Closing inside the existing margin must still slow the follower")
		leader.speed_mps = 0
		craft.nearby[0].gap = 20
		check(craft.traffic_speed(driver,95) < 1,"Stopped traffic must retain emergency braking")
	# Production decision path: a slow leader plus occupied inside escape.
	# At this station OUTSIDE nearly coincides with RACE, so permission to
	# finish before the corner must not pretend a separate outside lane exists.
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for vehicle in [car,leader,rear]:
		resetter.reset(vehicle)
		vehicle.get_node("Driver").rivals.assign([car,leader,rear])
		vehicle.get_node("Driver").performance.enabled = false
	fixture.place(car,driver.race_distances[entry]-350,0,110)
	fixture.place(leader,driver.race_distances[entry]-330,0,90)
	fixture.place(rear,driver.race_distances[entry]-355.5,-1,110)
	driver.requested_speed = 110
	driver.desired_speed_kph = 110*3.6
	rival.requested_speed = 90
	if observer != null:
		observer.control_elapsed = 1
	craft.update(driver,1.0/60)
	var outside_separation: float = absf(craft._lane_lateral(driver,1,0)-craft.own.y)
	print("ACTIVE APPROACH CONTROL ",JSON.stringify({"target":craft.target_lane,"state":craft.state,"outside_separation_m":outside_separation,"outcome":observer.last_outcome if observer != null else {}}))
	check(outside_separation < 3.2,"Fixture must expose the near-overlap of OUTSIDE and RACE")
	check(craft.target_lane == 0 and observer.last_outcome.reason == "no_eligible_profile_choice","Approach permission must retain following when neither separate passing route is clear")
	resetter.free()
	driver._close_profile_planner()
	check(not driver.profile_outside_approach_allowed(),"Closing the planner must remove the extra permission immediately")
	check(not craft._lane_change_fits_before_corner(driver,1),"An unavailable planner must restore the ordinary approach restriction")
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY PROFILE RACECRAFT PASSED: admission, occupied-lane veto, preserved commitment, unchanged following guard and rollback." if failures.is_empty() else "INDY PROFILE RACECRAFT FAILED")
	quit(0 if failures.is_empty() else 1)
