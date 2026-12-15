extends SceneTree
## Homestead fuel window, seeded decisions and a driven approach behind traffic.
var failures: Array[String] = []
var driver
var control
var plan
var craft
var fixture = preload("res://tools/validate_racecraft.gd").new()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func observe(seconds: float, request := 70.0) -> void:
	for step in range(ceili(seconds*15)):
		driver.simulated_seconds += 1.0/15
		driver.traffic_refresh = true
		driver._scheduled_traffic_speed(request)

func run() -> void:
	Engine.physics_ticks_per_second = 120
	root.set_meta("roster_selection",{"track_id":"homestead","session_mode":"race","race_laps":60,
		"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off",
		"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	control = main.race_control
	var car = main.ai_cars[0]
	var slow = main.ai_cars[1]
	driver = car.get_node("Driver")
	craft = driver.racecraft
	plan = driver.race_plan
	var state = car.player_state
	var at: float = driver.race_distances[driver.pit_entry_index]
	for vehicle in [car,slow,main.player]:
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.set_meta("pit_ghost",false)
		var row: Dictionary = control.timing_entries[vehicle]
		row.laps = 39 if vehicle == main.player else 40
		row.armed = true
		row.expected = 3
	fixture.place(car,at,0,60)
	fixture.place(slow,at+10,0,60)
	driver.car_ghost = false
	plan.failure_progress = INF
	craft.launch_weight = 0.0
	craft.green_launch_lane_hold_remaining_s = 0.0
	craft.green_launch_guard_remaining_s = 0.0
	craft.green_launch_acceleration_remaining_s = 0.0
	craft.green_launch_row_delay_remaining_s = 0.0
	craft.own = craft.coordinates(driver,car)
	var burn: float = plan._lap_burn(driver)
	var trigger: float = driver.pit_fuel_trigger_gal
	state.fuel_gal = trigger+3.5*burn
	var first_state: int = plan.traffic_stop_rng.state
	var service_state: int = driver.cycle_rng.state
	craft.nearby.assign([{"car":slow,"gap":craft.collision_guard_gap_m,"lateral":craft.own.y}])
	observe(2)
	check(craft.limiting_car == slow and plan.backmarker == null and not control.should_pit(driver),"Same-lap traffic alone cannot trigger a stop")
	# The next driver in the queue can be delayed by the same lapped car.
	var rival = slow.get_node("Driver")
	rival.traffic_reason = "collision_guard_DisplayCar"
	rival.racecraft.limiting_car = main.player
	craft.nearby.append({"car":main.player,"gap":30.0,"lateral":craft.own.y+6.0})
	observe(1.2)
	check(plan.backmarker == main.player,"Recognise a queue held up by lapped traffic")
	craft.nearby[1].gap = 125.0
	observe(.2)
	check(plan.backmarker == null,"Ignore a backmarker more than two seconds up the road")
	craft.nearby.pop_back()
	rival.traffic_reason = "clear"
	control.timing_entries[slow].laps = 39
	observe(2,60.0)
	check(plan.backmarker == null and not control.should_pit(driver),"Nearby traffic without a pace loss cannot trigger a stop")
	observe(.6)
	check(plan.backmarker == slow and not control.should_pit(driver),"Momentary delay must not trigger the gamble")
	observe(.7)
	state.fuel_gal = trigger+4.1*burn
	check(not control.should_pit(driver),"Outside the four-lap window")
	state.fuel_gal = trigger+3.5*burn
	main.session.race_laps = 43
	check(not control.should_pit(driver),"Already enough fuel to finish")
	main.session.race_laps = 40+ceili(state.fuel_capacity_gal/burn)+2
	check(not control.should_pit(driver),"Stopping early would add a splash")
	main.session.race_laps = 60
	control.phase = control.Phase.OPEN
	check(not control.should_pit(driver),"Only ordinary yellow strategy applies under caution")
	control.phase = control.Phase.GREEN
	check(plan.traffic_stop_rng.state == first_state,"Ineligible situations consume no draw")
	# Test 1,000 independent decisions without writing simulated events.
	var log_file = control.event_file
	control.event_file = null
	var hits := 0
	var yes_state: int
	var no_state: int
	for i in range(1000):
		plan.traffic_stop_stint = -1
		var before: int = plan.traffic_stop_rng.state
		var pit: bool = control.should_pit(driver)
		var after: int = plan.traffic_stop_rng.state
		if pit:
			yes_state = before
			hits += 1
		else:
			no_state = before
		check(control.should_pit(driver) == pit and plan.traffic_stop_rng.state == after,"One decision per stint")
	control.event_file = log_file
	check(absi(hits-300) < 50 and is_equal_approx(plan.TRAFFIC_STOP_CHANCE,.30),"Expected a 30 percent gamble")
	check(driver.cycle_rng.state == service_state,"Gamble must leave service randomness alone")
	plan.traffic_stop_stint = -1
	plan.traffic_stop_rng.state = no_state
	check(not control.should_pit(driver),"Replay a declined stop")
	state.fuel_gal -= burn
	plan.traffic_stop_rng.state = yes_state
	check(not control.should_pit(driver) and plan.traffic_stop_rng.state == yes_state,"No reroll on the following lap")
	state.fuel_gal = trigger
	check(control.should_pit(driver),"A decline cannot suppress the regular stop")
	driver.completed_fuel_stops += 1
	state.fuel_gal = trigger+2.5*burn
	check(control.should_pit(driver),"Service opens the next window")
	print("TRAFFIC PIT hits=",hits,"/1000 entry=",driver.pit_entry_index," burn=",burn)
	if "--live" in OS.get_cmdline_user_args():
		await drive(main,at,yes_state)
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("TRAFFIC PIT STRATEGY PASSED" if failures.is_empty() else "TRAFFIC PIT STRATEGY FAILED")
	quit(0 if failures.is_empty() else 1)

func drive(main, at: float, yes_state: int) -> void:
	for body in root.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var car = driver.car
	var player = main.player
	main.ai_cars[1].global_position += Vector3.UP*100
	driver.rivals.assign([car,player])
	driver.traffic_cache_valid = false
	plan.backmarker = null
	plan.traffic_stop_stint = -1
	plan.traffic_stop_rng.state = yes_state
	fixture.place(car,at-175,0,60)
	var contacts := 0
	for tick in range(6*120):
		await physics_frame
		var dist: float = at-175+craft.collision_guard_gap_m+1.0+60.0*tick/120.0
		var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,dist)
		var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,dist+2)
		player.global_position = car.track.to_global(point+Vector3.UP*.1)
		player.look_at(car.track.to_global(ahead+Vector3.UP*.1))
		player.speed_mps = 60
		player.velocity = -player.global_basis.z*60
		driver._physics_process(1.0/120)
		if car.car_contact_this_step: contacts += 1
		if driver.mode == driver.Mode.PIT_ENTRY: break
	print("HOMESTEAD entry mode=",driver.mode," contacts=",contacts," fuel=",car.player_state.fuel_gal," trigger=",driver.pit_fuel_trigger_gal)
	check(driver.mode == driver.Mode.PIT_ENTRY and plan.traffic_stop_stint == driver.completed_fuel_stops and car.player_state.fuel_gal > driver.pit_fuel_trigger_gal and contacts == 0,"Driven AI must commit early after being held up")
	if driver.mode != driver.Mode.PIT_ENTRY: return
	# Continue through the normal service and merge, with the player
	# circulating on the racing line.
	var stops: int = driver.completed_fuel_stops
	var tyres: int = car.player_state.tyre_set_id
	var position: float = craft.coordinates(driver,player).x
	for tick in range(90*120):
		await physics_frame
		position = fposmod(position+.5,driver.race_length_m)
		var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,position)
		var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,fposmod(position+2,driver.race_length_m))
		player.global_position = car.track.to_global(point+Vector3.UP*.1)
		player.look_at(car.track.to_global(ahead+Vector3.UP*.1))
		player.velocity = -player.global_basis.z*60
		driver._physics_process(1.0/120)
		if car.car_contact_this_step: contacts += 1
		if driver.mode == driver.Mode.RACING: break
	print("HOMESTEAD return mode=",driver.mode," contacts=",contacts," stops=",driver.completed_fuel_stops-stops," fuel=",car.player_state.fuel_gal)
	check(driver.mode == driver.Mode.RACING and driver.completed_fuel_stops == stops+1 and car.player_state.tyre_set_id == tyres+1 and contacts == 0,"Early stop must complete ordinary service and rejoin safely")
