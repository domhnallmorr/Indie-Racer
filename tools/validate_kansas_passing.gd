extends SceneTree
## Kansas 2001 field from the rolling start, with no scheduled retirements.
## Run headless at --fixed-fps 120. Pass --seed=1234 after -- for a second run.
const HZ := 120
const RACING_SECONDS := 145
const FIELD_SIZE := 22

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = HZ
	var race_seed := 42
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			race_seed = int(arg.trim_prefix("--seed="))
	root.set_meta("roster_selection", {
		"file": "res://content/rosters/irl_2001_kansas/manifest.json",
		"track_id": "kansas",
		"seed": race_seed,
		"session_mode": "race",
		"race_laps": 30,
		"incident_mode": "off",
		"ai_telemetry": false,
		"player_telemetry": false,
	})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
	main.player.reset_dynamics()
	main.player_state.pit_stall_state = main.player_state.StallState.STOPPED
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	var drivers := []
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		driver.race_plan.failure_progress = INF
		drivers.append(driver)

	var green := -1
	var pace_clear := false
	var finished := false
	var contacts := 0
	var walls := 0
	var unsupported := 0
	var confirmed := 0
	var targets := {}
	var pass_counts := {}
	for tick in range((RACING_SECONDS+150)*HZ):
		await physics_frame
		if green < 0 and main.session.status == main.session.Status.RUNNING:
			green = tick
			pace_clear = main.pace_car.clear_of_track
		elif green >= 0 and main.session.status != main.session.Status.RUNNING:
			break
		for driver in drivers:
			var car = driver.car
			var craft = driver.racecraft
			contacts += int(car.car_contact_this_step)
			walls += int(not car.wall_impact_this_step.is_empty())
			if tick > HZ and not car.has_road_support():
				unsupported += 1
			if green < 0 or driver.mode != driver.Mode.RACING:
				continue
			# Check the actual target before and after the manoeuvre. A lane
			# change, a timing-line crossing or a brief overlap cannot count.
			if craft.passes > pass_counts.get(car,0) and targets.has(car):
				var rival = targets[car]
				var lead := -signed_gap(driver,rival)
				var clear_m: float = craft._body_end_extent(car,true)+craft._body_end_extent(rival,false)
				if lead > clear_m:
					confirmed += 1
					print("PASS ",car.name," ahead of ",rival.name," by %.1f m at %.1f s" % [lead,float(tick-green)/HZ])
			pass_counts[car] = craft.passes
			if craft.opponent == null:
				targets.erase(car)
			elif craft.opponent != targets.get(car):
				targets.erase(car)
				if signed_gap(driver,craft.opponent) > craft.alongside_gap_m:
					targets[car] = craft.opponent
		if green >= 0 and tick-green >= RACING_SECONDS*HZ:
			finished = true
			break

	for entry in main.lap_timing.ai_entries:
		print("PACE ",entry.name," best_s=",entry.best," last_s=",entry.last)
	var passes := 0
	var attempts := 0
	for driver in drivers:
		passes += driver.racecraft.passes
		attempts += driver.racecraft.attempts
	print("KANSAS PASSING seed=",race_seed," field=",drivers.size()," attempts=",attempts,
		" passes=",passes," confirmed=",confirmed," car_contacts=",contacts,
		" walls=",walls," unsupported=",unsupported," pace_clear=",pace_clear," full_window=",finished)
	var ok := finished and pace_clear and drivers.size() == FIELD_SIZE and confirmed > 0 and confirmed == passes and contacts+walls+unsupported == 0
	main.free()
	quit(0 if ok else 1)

func signed_gap(driver, rival) -> float:
	var craft = driver.racecraft
	var distance: float = craft.coordinates(driver,rival).x-craft.coordinates(driver,driver.car).x
	var length: float = driver.race_length_m
	return fposmod(distance+length*.5,length)-length*.5
