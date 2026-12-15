extends SceneTree
## Run with --fixed-fps 120. Add -- --live for the driven Indianapolis check.
const DT := 1.0/15.0
var failures: Array[String] = []
var driver
var advisory
var craft

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func observe(car, behind_m: float) -> void:
	craft.nearby.assign([{"car":car,"gap":-behind_m,"lateral":craft.own.y}])
	advisory.update(driver,DT)

func catch_up(car, seed_value: int) -> float:
	advisory.configure(seed_value)
	observe(car,60)
	observe(car,25)
	check(advisory.lift_mps == 0.0,"Distant traffic must not cause a lift")
	observe(car,12)
	return advisory.lift_mps

func run() -> void:
	Engine.physics_ticks_per_second = 120
	root.set_meta("roster_selection",{"session_mode":"race","track_id":"indianapolis","race_laps":40,
		"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off",
		"player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	var car = main.ai_cars[0]
	var leader = main.ai_cars[1]
	var player = main.player
	driver = car.get_node("Driver")
	advisory = driver.lapped_traffic
	craft = driver.racecraft
	var rival = leader.get_node("Driver")
	var control = main.race_control
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for vehicle in [car,leader,player]:
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.set_meta("pit_ghost",false)
		var entry: Dictionary = control.timing_entries[vehicle]
		entry.armed = true
		entry.expected = 1
		entry.laps = 5
	for d in [driver,rival]:
		d.car_ghost = false
		d.racecraft.launch_weight = 0.0
		d.racecraft.green_launch_lane_hold_remaining_s = 0.0
		d.racecraft.green_launch_guard_remaining_s = 0.0
		d.racecraft.green_launch_acceleration_remaining_s = 0.0
		d.racecraft.green_launch_row_delay_remaining_s = 0.0
		d.performance.enabled = false
		d.race_plan.failure_progress = INF
	fixture.place(car,driver.race_distances[1800],0,95)
	fixture.place(leader,driver.race_distances[1800]-12,0,96)
	player.speed_mps = 96
	var ahead: Dictionary = control.timing_entries[car]
	var rear: Dictionary = control.timing_entries[leader]
	var human: Dictionary = control.timing_entries[player]
	rear.laps = 6
	rival.base_lap_target_s = driver.base_lap_target_s-1.0
	var pit_rng_state: int = driver.cycle_rng.state
	var seed_for_lift := -1
	var no_lifts := 0
	var amounts := {}
	for i in range(64):
		var amount := catch_up(leader,i)
		check(amount == catch_up(leader,i),"Replaying a seed must give the same response")
		if amount == 0.0:
			no_lifts += 1
			for tick in range(60): observe(leader,12)
			check(advisory.lift_mps == 0.0,"No second roll while the same leader follows")
		else:
			seed_for_lift = i
			amounts[amount] = true
			check(amount <= .65,"Lift must stay subtle")
	check(amounts.size() > 1 and no_lifts > 0,"Include varied lifts and cars that keep racing")
	check(driver.cycle_rng.state == pit_rng_state,"Lapping must not change pit randomness")
	var amount := catch_up(leader,seed_for_lift)
	var peak := 0.0
	for tick in range(90):
		driver.traffic_reason = "clear"
		var target: float = advisory.apply(driver,95,DT)
		peak = maxf(peak,95-target)
		check(target >= car.speed_mps-.5*DT,"No abrupt deceleration")
		car.speed_mps = target
		observe(leader,12)
	check(peak > .1 and peak <= amount+.001 and advisory.lift_mps == 0.0 and car.speed_mps == 95,"One brief lift followed by full pace")
	# Reverse the direction of the pass. Even a prolonged tow and a new
	# crossing of the timing line must not hand the place back.
	observe(leader,-10)
	observe(leader,1)
	for tick in range(900):
		if tick == 300: ahead.laps += 1
		if tick == 301: rear.laps += 1
		observe(leader,12)
		if advisory.lift_mps > 0.0:
			check(false,"An unlapping car must retain its pace for as long as the leader stays close")
			break
	rival.base_lap_target_s = driver.base_lap_target_s+1.0
	check(catch_up(leader,seed_for_lift) == 0,"A quicker AI should keep its pace even with a tow behind")
	rival.base_lap_target_s = driver.base_lap_target_s-1.0
	rear.laps = ahead.laps
	check(catch_up(leader,seed_for_lift) == 0,"Racing for position must never trigger the advisory")
	rear.expected = 0
	check(catch_up(leader,seed_for_lift) > 0,"Recognise a catch across start/finish before the leader crosses")
	rear.expected = 1
	rear.laps += 1
	human.laps = rear.laps+1
	check(catch_up(leader,seed_for_lift) == 0,"A chasing non-leader must not receive the lift")
	check(catch_up(player,seed_for_lift) > 0,"A player leading the race can catch traffic")
	driver.traffic_reason = "collision_guard_test"
	check(advisory.apply(driver,95,DT) == 95 and driver.traffic_reason == "collision_guard_test","Keep safety limits and diagnostics")
	driver.traffic_reason = "clear"
	check(advisory.apply(driver,90,DT) == 90,"Do not add to ordinary braking")
	control.phase = control.Phase.CLOSED
	check(advisory.apply(driver,95,DT) == 95,"An intervening yellow must cancel the lift immediately")
	check(catch_up(player,seed_for_lift) == 0,"Never lift under caution")
	control.phase = control.Phase.GREEN
	main.session.session_type = main.session.SessionType.PRACTICE
	check(catch_up(player,seed_for_lift) == 0,"Ignore lap differences in practice")
	main.session.session_type = main.session.SessionType.RACE
	craft.opponent = leader
	check(catch_up(player,seed_for_lift) == 0,"Keep an ongoing attack")
	craft.opponent = null
	craft.launch_weight = 1.0
	check(catch_up(player,seed_for_lift) == 0,"Do not lift during the green launch")
	craft.launch_weight = 0.0
	craft.corner_id = "turn_1"
	check(catch_up(player,seed_for_lift) == 0,"No lift in a bend")
	craft.corner_id = ""
	observe(player,12)
	check(advisory.lift_mps > 0,"A catch in a bend may be considered on the next straight")
	player.speed_mps = 105
	check(catch_up(player,seed_for_lift) == 0,"Do not slow down in front of a rapidly closing car")
	player.speed_mps = 96
	player.player_state.is_in_pit_lane = true
	check(catch_up(player,seed_for_lift) == 0,"Ignore a leader in pit lane")
	player.player_state.is_in_pit_lane = false
	check(catch_up(player,seed_for_lift) > 0,"Fresh catch can get a response")
	observe(player,3)
	check(advisory.lift_mps == 0.0,"Release at overlap")
	print("ADVISORY seeds=64 no_lifts=",no_lifts," peak_mps=",peak," seed=",seed_for_lift)
	if "--live" in OS.get_cmdline_user_args():
		rear.laps = ahead.laps
		human.laps = ahead.laps+1
		await driven_check(main,fixture,seed_for_lift)
		await driven_unlap(main.player,fixture,seed_for_lift)
	fixture.free()
	main.free()
	await process_frame
	for failure in failures: push_error(failure)
	print("LAPPED TRAFFIC PASSED" if failures.is_empty() else "LAPPED TRAFFIC FAILED")
	quit(0 if failures.is_empty() else 1)

func move_player(player, at: float, speed: float) -> void:
	var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,at)
	var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,at+2)
	player.global_position = driver.car.track.to_global(point+Vector3.UP*.1)
	player.look_at(driver.car.track.to_global(ahead+Vector3.UP*.1))
	player.speed_mps = speed
	player.velocity = -player.global_basis.z*speed

func driven_check(main,fixture,seed_value: int) -> void:
	for body in root.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var player = main.player
	var car = driver.car
	main.ai_cars[1].global_position += Vector3.UP*100
	driver.rivals.assign([car,player])
	advisory.configure(seed_value)
	fixture.place(car,driver.race_distances[410],0,98)
	var contacts := 0
	var peak := 0.0
	var changes := 0
	var start_attempts: int = craft.attempts
	for tick in range(13*120):
		await physics_frame
		# Catch at 6 m/s, then 2 m/s, and sit 12 m back on the straight.
		var seconds := tick/120.0
		var gap := maxf(12.0,maxf(55.0-6.0*seconds,33.0-2.0*seconds))
		var at: float = craft.coordinates(driver,car).x-gap
		move_player(player,at,car.speed_mps+(6.0 if seconds < 5.5 else (2.0 if gap > 12.0 else 0.0)))
		driver._physics_process(1.0/120)
		if driver.traffic_reason == "blue_flag_lift":
			if peak == 0: print("INDY first lift at ",seconds," s, gap ",gap," m")
			peak = maxf(peak,driver.profile_speed-driver.requested_speed)
		if not is_zero_approx(craft.target_lane): changes += 1
		if car.car_contact_this_step: contacts += 1
	print("INDY LAPPED peak_mps=",peak," lane_changes=",changes," contacts=",contacts)
	check(peak > 0 and peak <= .65 and advisory.lift_mps == 0,"Driven AI must lift briefly and recover")
	check(changes == 0 and contacts == 0 and craft.attempts == start_attempts,"Advisory must preserve the line without contact")

func driven_unlap(player,fixture,seed_value: int) -> void:
	var car = driver.car
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	resetter.reset(car)
	resetter.free()
	advisory.configure(seed_value)
	driver.profile_planner.control_elapsed = 1.0
	driver.profile_planner.last_decision = {}
	var start: float = driver.race_distances[720]
	fixture.place(car,start,0,105)
	driver.desired_speed_kph = 105*3.6
	driver.requested_speed = 105
	var passes: int = craft.passes
	var contacts := 0
	var lifts := 0
	var following_ticks := 0
	# Start the quicker AI one lap and 22 m down. Once passed, the player
	# matches its pace 12 m behind, with the same seed as the positive test.
	for tick in range(12*120):
		await physics_frame
		var at: float = start+22.0+94.0*tick/120.0
		var follow: float = craft.coordinates(driver,car).x-12.0
		if follow > at:
			following_ticks += 1
		move_player(player,maxf(at,follow),car.speed_mps if follow > at else 94.0)
		driver._physics_process(1.0/120)
		if car.car_contact_this_step: contacts += 1
		if advisory.lift_mps > 0.0: lifts += 1
	print("INDY UNLAP passes=",craft.passes-passes," followed_s=",following_ticks/120.0," lift_ticks=",lifts," contacts=",contacts)
	check(craft.passes == passes+1 and following_ticks > 3*120 and contacts == 0 and lifts == 0,"The AI must unlap itself cleanly and keep racing")
