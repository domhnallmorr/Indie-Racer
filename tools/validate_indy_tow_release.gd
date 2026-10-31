extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":860551894,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.get_node("AI_Dare")
	var leader = main.get_node("AI_Fisher")
	var driver = car.get_node("Driver")
	var craft = driver.racecraft
	# Isolate tow release from the independently tested attack forecast.
	driver.groove_speed.attack_forecast_enabled = false
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for vehicle in [car,leader]:
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.get_node("Driver").car_ghost = false
	driver.rivals.assign([car,leader])
	var straight: float = driver.race_distances[1800]
	var releases: Array = []
	for anticipation in [2.0,.5]:
		craft.tow_pull_out_anticipation_m = anticipation
		var release_gap := -1.0
		for step in range(80,181):
			var gap := float(step)*.25
			resetter.reset(car)
			fixture.place(car,straight,0,97)
			fixture.place(leader,straight+gap,0,94)
			driver.desired_speed_kph = 115*3.6
			craft.update(driver,1.0/60.0)
			if craft.opponent == leader and not is_zero_approx(craft.target_lane):
				release_gap = gap
		print("TOW RELEASE anticipation_m=",anticipation," gap_m=",release_gap)
		releases.append(release_gap)
	# Clearance and pass viability can be the tighter bound at a fixed station.
	# The driven comparison measures the timing change as the cars approach.
	check(float(releases[1]) > 9 and float(releases[1]) <= float(releases[0]),"Reduced anticipation must retain following room and never trigger an earlier pull-out")
	check(driver.set_profile_planner_mode("active","res://tmp/indy_tow_release_logs"),"Active mode must configure")
	var observer = driver.profile_planner
	# Reproduce premature active-mode suggestions at low measured closure.
	for closing in [.05,.68,1.0]:
		resetter.reset(car)
		fixture.place(car,straight,0,94+closing)
		fixture.place(leader,straight+25,0,94)
		driver.desired_speed_kph = 115*3.6
		observer.control_elapsed = 0.0
		observer.last_decision = {"valid":true,"chosen_lane":-1.0,"reason":"lowest_predicted_time"}
		craft.update(driver,1.0/60.0)
		check(craft.target_lane == 0 and craft.draft_leader == leader and observer.last_outcome.reason == "preserve_tow","Active preference must retain the live tow at closure "+str(closing))
	# Rapid closure must still release early rather than wait for the close gap.
	resetter.reset(car)
	fixture.place(car,straight,0,105)
	fixture.place(leader,straight+25,0,94)
	driver.desired_speed_kph = 105*3.6
	observer.control_elapsed = 0.0
	observer.last_decision = {"valid":true,"chosen_lane":-1.0,"reason":"lowest_predicted_time"}
	craft.update(driver,1.0/60.0)
	check(craft.opponent == leader and craft.target_lane != 0,"Fast closure must still pull out early")
	check(craft.traffic_speed(driver,115) < 115,"Following speed protection must remain active during pull-out")
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY TOW RELEASE PASSED" if failures.is_empty() else "INDY TOW RELEASE FAILED")
	quit(0 if failures.is_empty() else 1)
