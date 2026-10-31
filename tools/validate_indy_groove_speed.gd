extends SceneTree
## High-line braking, clean RACE equivalence and cost-aware passing at Indy.
var failures: Array[String] = []
const DT := 1.0/60.0
const NativeAi = preload("res://game/ai/native_ai.gd")

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func run_line(car, fixture, entry: int, exit_index: int, choice: float, enabled: bool) -> Dictionary:
	var driver = car.get_node("Driver")
	var craft = driver.racecraft
	driver.groove_speed.enabled = enabled
	driver.driving_plan_mode = -1
	craft._reset_corner_commitment()
	craft.nearby.clear()
	craft.opponent = null
	craft.draft_leader = null
	craft.launch_weight = 0
	car.player_state.fuel_gal = 35
	car.player_state.tyre_condition = 1
	fixture.place(car,driver.race_distances[entry]-150,choice,105)
	car.contact_drift = Vector3.ZERO
	# Start each comparison on identical road support, including after a
	# previous run ended on banked pavement. Teleporting preserves that cache.
	car._bind_road_lookup()
	if car.road_lookup != null:
		var support: Vector4 = car._lookup_support(car.global_position)
		car.global_position.y = support.x
		car.road_lookup_active = true
		car.road_lookup_normal = Vector3(support.y,support.z,support.w)
		car.road_lookup_last_position = Vector3(INF,INF,INF)
	var speeds := PackedFloat64Array()
	var targets := PackedFloat64Array()
	var minimum := INF
	var core_minimum := INF
	var lifted_before_core := false
	var contacts := 0
	var edges := 0
	var reached_exit := false
	var normal_limit_loss := 0.0
	var entry_speed := 0.0
	var exit_speed := 0.0
	# Fixed-groove experiment: run the production steering, speed and vehicle
	# movement with no tactical returns to RACE or rivals affecting the result.
	for tick in range(600):
		await physics_frame
		var position: Vector3 = car.track.to_local(car.global_position)
		driver._update_index(position)
		craft.own = craft.coordinates(driver,car)
		if enabled and choice == 0:
			var limited: float = driver._planned_speed()
			driver.groove_speed.enabled = false
			normal_limit_loss = maxf(normal_limit_loss,driver._planned_speed()-limited)
			driver.groove_speed.enabled = true
		driver.simulation_tick += 1
		driver._update_driving_plan(position,DT)
		var speed_before: float = car.speed_mps
		car.reference_step(DT,driver.cached_profile_speed,driver.driving_curvature)
		speeds.append(car.speed_mps)
		targets.append(driver.cached_profile_speed)
		if driver.index >= entry and driver.index < exit_index:
			var progress := float(driver.index-entry)/(exit_index-entry)
			if progress <= .3: entry_speed = car.speed_mps*3.6
			if progress <= .8: exit_speed = car.speed_mps*3.6
			minimum = minf(minimum,car.speed_mps)
			if driver.groove_speed.weights[driver.index] > .95:
				core_minimum = minf(core_minimum,car.speed_mps)
			if driver.groove_speed.weights[driver.index] < .5 and car.speed_mps < speed_before and driver.cached_profile_speed < speed_before:
				lifted_before_core = true
		if car.car_contact_this_step:
			contacts += 1
		if absf(craft.coordinates(driver,car).y) > 9:
			edges += 1
		if driver.index >= exit_index+40:
			reached_exit = true
			break
	return {"speeds":speeds,"targets":targets,"normal_limit_loss":normal_limit_loss,"minimum_kph":minimum*3.6,"core_minimum_kph":core_minimum*3.6,"entry_kph":entry_speed,"exit_kph":exit_speed,"early_lift":lifted_before_core,"contacts":contacts,"edges":edges,"exited":reached_exit}

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1730605459,"ai_strength":100,"ai_telemetry":false,"incident_mode":"off"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.player.telemetry.stop()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.get_node("AI_Unser")
	var leader = main.get_node("AI_Giaffone")
	var driver = car.get_node("Driver")
	var craft = driver.racecraft
	var groove = driver.groove_speed
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_corner_commitment.gd").new()
	for vehicle in [car,leader]:
		resetter.reset(vehicle)
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.slipstream_enabled = false
		vehicle.slipstream_strength = 0
		vehicle.slipstream_speed_fraction = 0
		vehicle.get_node("Driver").rivals.assign([car,leader])
	check(groove.enabled,"Indy must load its groove speed profile")
	var normal_max_error := 0.0
	var cases := 0
	for at in range(0,driver.race.size(),3):
		fixture.place(car,driver.race_distances[at],0,105)
		for tow in [0.0,.067]:
			car.slipstream_speed_fraction = tow
			groove.enabled = false
			var baseline: float = driver._planned_speed()
			groove.enabled = true
			normal_max_error = maxf(normal_max_error,absf(driver._planned_speed()-baseline))
			cases += 1
	check(normal_max_error < .000001,"Normal racing line including high entry/exit and tow must retain identical target speeds")
	for region_entry in groove.corners:
		var entry: int = region_entry
		var samples: Array = groove.corners[entry].samples
		var steps: int = posmod(int(samples[-1])-entry,driver.race.size())
		var early: int = (entry+int(steps*.25))%driver.race.size()
		var late: int = (entry+int(steps*.75))%driver.race.size()
		check(groove.speed_factor(early,1) < groove.speed_factor(early,-1)-.03,"High line must sacrifice entry speed at "+str(entry))
		check(groove.speed_factor(late,-1) > groove.speed_factor(late,1)+.03,"Indy inside groove must retain its speed advantage late in corner "+str(entry))
		for at in [early,late]:
			for choice in [-1.0,-.5]:
				fixture.place(car,driver.race_distances[at],choice,100)
				driver._planned_speed() # Exercises native/reference inside preview.
	car.slipstream_speed_fraction = 0
	for at in [250,550,1250,1550]:
		fixture.place(car,driver.race_distances[at],0,105)
		var normal: float = driver._planned_speed()
		fixture.place(car,driver.race_distances[at],.5,105)
		var middle: float = driver._planned_speed()
		fixture.place(car,driver.race_distances[at],1,105)
		var high: float = driver._planned_speed()
		check(high < normal*.95 and middle >= high-.000001 and middle < normal,"Displacement must monotonically cost speed, saturating beyond the narrow groove at index "+str(at))
		# A car physically high cannot bypass the cap by selecting RACE.
		craft.lane = 0
		craft.target_lane = 0
		check(driver._planned_speed() <= high+.001,"Physical high line must be limited even with RACE selected")
	# Straight-line pace is unrestricted once no corner lies in the braking preview.
	fixture.place(car,driver.race_distances[850],1,100)
	groove.enabled = false
	var straight_baseline: float = driver._planned_speed()
	groove.enabled = true
	check(absf(driver._planned_speed()-straight_baseline) < .000001,"High line on a straight must retain its normal speed")
	# At T3 entry the local groove weight is zero; future lower limits must
	# nevertheless make the high-line car lift before the corner centre.
	fixture.place(car,driver.race_distances[1145],1,110)
	groove.enabled = false
	var entry_baseline: float = driver._planned_speed()
	groove.enabled = true
	check(is_zero_approx(groove.weights[1145]) and driver._planned_speed() < entry_baseline-.5,"High-line corner speed must be anticipated by braking preview")
	var approaches := {"normal_cases":cases,"normal_max_error_kph":normal_max_error*3.6}
	# Isolate the lane cost from distance/clearance: both passes fit before T3.
	var rival = leader.get_node("Driver")
	fixture.place(car,driver.race_distances[1000],-1,105)
	fixture.place(leader,driver.race_distances[1000]+21,-.92,104)
	rival.racecraft.target_lane = 0
	driver.desired_speed_kph = 106*3.6
	craft.own = craft.coordinates(driver,car)
	check(not craft._lane_change_fits_before_corner(driver,1),"No new high-groove commitment near a corner without overlap")
	check(not driver.passing_lane_viable(1,leader,21),"Marginal outside pass must be rejected when corner loss exceeds the gain")
	craft.update(driver,DT)
	check(craft.target_lane != 1,"Automatic pass selection must account for the outside corner loss")
	leader.speed_mps = 85
	check(driver.passing_lane_viable(1,leader,21),"Enough momentum to clear before the turn must retain an outside pass")
	fixture.place(car,driver.race_distances[1070],0,105)
	craft.own = craft.coordinates(driver,car)
	check(groove.outside_pass_viable(driver,1,leader,35),"A sufficiently slow opponent can still be passed around the outside through the turn")
	# Queue replanning uses the same cost check after its timeout.
	resetter.reset(car)
	fixture.place(car,driver.race_distances[1000],-1,105)
	fixture.place(leader,driver.race_distances[1000]+12,-1,104)
	craft.opponent = leader
	craft.committed_s = 10
	driver.desired_speed_kph = 106*3.6
	for tick in range(130):
		craft.update(driver,DT)
	check(craft.target_lane != 1,"Queued-pass reconsideration must not select a losing outside groove")
	fixture.place(car,driver.race_distances[800],-1,105)
	leader.speed_mps = 104
	craft.own = craft.coordinates(driver,car)
	check(groove.outside_pass_viable(driver,1,leader,21),"Distant corners must not add a groove-cost veto to straight-line overtaking")
	if "--live" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
		for body in main.find_children("*","CollisionObject3D",true,false):
			body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		fixture.place(leader,driver.race_distances[1800],0,0)
		var clean: Dictionary = await run_line(car,fixture,1145,1367,0,false)
		var normal: Dictionary = await run_line(car,fixture,1145,1367,0,true)
		var outside_before: Dictionary = await run_line(car,fixture,1145,1367,1,false)
		var outside_after: Dictionary = await run_line(car,fixture,1145,1367,1,true)
		var inside_after: Dictionary = await run_line(car,fixture,1145,1367,-1,true)
		var moving_error := 0.0
		check(clean.speeds.size() == normal.speeds.size(),"Normal line must take the same time with groove limiting enabled")
		for tick in range(mini(clean.speeds.size(),normal.speeds.size())):
			moving_error = maxf(moving_error,absf(clean.speeds[tick]-normal.speeds[tick])*3.6)
		check(moving_error < .05,"Normal entry/corner/exit must preserve actual speed")
		check(normal.normal_limit_loss < .000001,"Normal physical tracking deviations must not trigger the high-groove limit")
		check(outside_after.core_minimum_kph < outside_before.core_minimum_kph*.94 and outside_after.early_lift,"Moving high-line car must lift early and lose at least 6% in the entry/core, then recover for exit")
		check(outside_after.entry_kph < inside_after.entry_kph-5,"Moving high line must be slower on entry than the low line")
		check(inside_after.exit_kph > outside_after.exit_kph+5,"Moving low groove must retain an exit-speed advantage over the high groove")
		for run in [clean,normal,outside_before,outside_after,inside_after]:
			check(run.exited and run.contacts == 0 and run.edges == 0,"Fixed-line test must reach the exit without contacts or departures")
		approaches.merge({"normal_moving_max_error_kph":moving_error,"normal_minimum_kph":normal.minimum_kph,"high_before_kph":outside_before.minimum_kph,"high_after_kph":outside_after.minimum_kph,"high_core_before_kph":outside_before.core_minimum_kph,"high_core_after_kph":outside_after.core_minimum_kph,"high_early_lift":outside_after.early_lift,"contacts":outside_after.contacts,"edges":outside_after.edges})
		approaches.merge({"high_entry_kph":outside_after.entry_kph,"low_entry_kph":inside_after.entry_kph,"high_exit_kph":outside_after.exit_kph,"low_exit_kph":inside_after.exit_kph})
	check(NativeAi.failures == 0,"Native groove preview must match the independent GDScript calculation")
	print("INDY GROOVE SPEED ",JSON.stringify(approaches))
	print("GROOVE NATIVE ",JSON.stringify(NativeAi.report()))
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY GROOVE SPEED PASSED" if failures.is_empty() else "INDY GROOVE SPEED FAILED")
	quit(0 if failures.is_empty() else 1)
