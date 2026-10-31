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
	var car = main.get_node("AI_Fisher")
	var leader = main.get_node("AI_Boat")
	var rear = main.get_node("AI_Dare")
	var driver = car.get_node("Driver")
	var craft = driver.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for vehicle in [car,leader,rear]:
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.get_node("Driver").car_ghost = false
	driver.rivals.assign([car,leader,rear])
	driver.set_profile_planner_mode("active","res://tmp/inside_recovery_logs")
	for scenario in ["failed","gaining","overlap","blocked_return"]:
		resetter.reset(car)
		var separation := 3.0 if scenario == "overlap" else 30.0
		var speed := 105.0 if scenario == "gaining" else 95.0
		var start: float = driver.race_distances[700 if scenario == "blocked_return" else 361]
		fixture.place(car,start,-1,speed)
		fixture.place(leader,start+separation,0,97)
		fixture.place(rear,start-8 if scenario == "blocked_return" else start-200,0,100)
		craft.corner_id = "turn_1"
		craft.corner_lane = -1
		craft.opponent = leader
		craft.committed_s = 6
		craft.best_opponent_gap = 8
		craft.no_progress_s = 4
		driver.profile_planner.control_elapsed = 0
		driver.profile_planner.last_decision = {"valid":true,"chosen_lane":-1.0,"reason":"cached_inside"}
		craft.update(driver,1.0/60)
		print("INSIDE RECOVERY ",scenario," ",craft.target_lane," ",craft.state)
		if scenario == "failed":
			check(craft.opponent == null and craft.target_lane == -1 and craft.lane == -1,"Release a failed T1 attack, but hold the inside path when a gentle return cannot fit before T2")
		elif scenario == "blocked_return":
			check(craft.opponent == null and craft.target_lane == -1,"A following car must block the return even after the attempt is released")
		else:
			check(craft.opponent == leader and craft.target_lane == -1,"Gaining/overlapping attempts must retain commitment: "+scenario)
	# Greg's recorded return started near station 378 at about 346 km/h.
	resetter.reset(car)
	driver.rivals.assign([car])
	fixture.place(car,driver.race_distances[378],-1,96.0)
	craft.own = craft.coordinates(driver,car)
	var gentle_distance: float = craft.inside_return_blend_distance_m
	craft.inside_return_blend_distance_m = 0.0
	check(craft._lane_change_fits_before_corner(driver,0.0),"Recorded position must reproduce the old rushed return budget")
	craft.inside_return_blend_distance_m = gentle_distance
	check(not craft._lane_change_fits_before_corner(driver,0.0),"Gentle return must be deferred at Greg's recorded position")
	# Advance through the chute, T2 and back straight using production
	# racecraft and station geometry at 96 m/s, without traffic or overlay.
	driver.set_profile_planner_mode("off")
	var start: float = driver.race_distances[378]
	var return_started := -1.0
	var return_finished := -1.0
	var peak_blend_mps := 0.0
	for tick in range(600):
		var previous_lane: float = craft.lane
		var destination: float = craft.target_lane
		fixture.place(car,start+float(tick)*96.0/60.0,previous_lane,96.0)
		craft.target_lane = destination
		var before: float = craft.lane_lateral(driver,previous_lane,0)
		craft.update(driver,1.0/60.0)
		var after: float = craft.lane_lateral(driver,craft.lane,0)
		peak_blend_mps = maxf(peak_blend_mps,absf(after-before)*60.0)
		if driver.index < 663:
			check(is_equal_approx(craft.lane,-1.0),"Stay on the established path through T2 instead of squeezing in a late return")
		if craft.lane > -.999 and return_started < 0:
			return_started = float(tick)/60.0
		if is_zero_approx(craft.lane) and return_finished < 0:
			return_finished = float(tick)/60.0
	check(return_started >= 0 and return_finished > return_started+2.0,"Complete the deferred return gradually on the back straight")
	check(peak_blend_mps < 4.5,"Limit lateral path blending during the return, measured m/s="+str(peak_blend_mps))
	print("GENTLE RETURN duration_s=",return_finished-return_started," peak_blend_mps=",peak_blend_mps)
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY INSIDE RECOVERY PASSED" if failures.is_empty() else "INDY INSIDE RECOVERY FAILED")
	quit(0 if failures.is_empty() else 1)
